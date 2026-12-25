import 'package:flutter/foundation.dart';

import '../discovery/network_context.dart';
import '../discovery/room_scan.dart';
import '../models/farly_device.dart';
import '../storage/device_store.dart';
import '../sync/device_sync.dart';
import 'device_merge.dart';
import 'support_prompt.dart';
import 'app_stats.dart';
import 'feedback_log.dart';

typedef NetworkReader = Future<NetworkFingerprint?> Function();

class RoomModel extends ChangeNotifier {
  RoomModel({
    required this.store,
    Future<List<FarlyDevice>> Function()? scanDevices,
    NetworkReader? readNetwork,
    this.needsLocationExplainer = locationNeedsExplainer,
    this.requestLocation = requestLocationPermission,
    this.retryDelay = const Duration(seconds: 2),
  }) : _scanDevices = scanDevices ?? scanRoom,
       _readNetwork = readNetwork ?? readNetworkFingerprint;

  final DeviceStore store;
  final Duration retryDelay;

  /// True before iOS has ever asked for location; the room page explains first.
  final Future<bool> Function() needsLocationExplainer;
  final Future<void> Function() requestLocation;
  final Future<List<FarlyDevice>> Function() _scanDevices;
  final NetworkReader _readNetwork;

  List<FarlyDevice> devices = const [];
  DateTime? lastScanAt;
  bool scanning = false;

  /// Ids first seen in the latest scan, for the "New" tag.
  Set<String> newIds = const {};
  String? notice;
  String? lastConnectedId;
  Map<String, String> lastConnectedByNetwork = const {};
  NetworkFingerprint? network;

  /// A real TV (not the preview) has reached ready this launch.
  bool connectedRealTv = false;
  SupportPrompt? supportPrompt;
  FarlyDevice? _autoOpen;
  var _scannedThisSession = false;

  /// The TV Home is narrowed to after a connect; memory only, cleared by a scan.
  String? focusedId;

  FarlyDevice? get lastConnected {
    final id = lastConnectedId;
    if (id == null) return null;
    return _deviceForId(id);
  }

  /// Devices Farly believes belong on the current Wi-Fi.
  List<FarlyDevice> get devicesOnNetwork => [
    for (final device in devices)
      if (isOnCurrentNetwork(device)) device,
  ];

  /// What Home lists: only the connected TV until the next scan, else all.
  List<FarlyDevice> get homeDevices {
    final here = devicesOnNetwork;
    final id = focusedId;
    if (id == null) return here;
    final focused = here.where((device) => device.id == id).toList();
    return focused.isEmpty ? here : focused;
  }

  /// Saved devices that belong to another network (or nowhere yet).
  List<FarlyDevice> get devicesElsewhere => [
    for (final device in devices)
      if (!isOnCurrentNetwork(device)) device,
  ];

  bool isOnCurrentNetwork(FarlyDevice device) {
    final current = network;
    if (current == null) return true;
    if (device.lastSeen != null && device.lastSeen == lastScanAt) return true;
    // Many routers share a default subnet (192.168.1.x), so when this Wi-Fi's
    // name is known only a TV saved on it, or found by the last scan, counts.
    if (current.ssidKey != null) {
      return device.networkKeys.contains(current.ssidKey);
    }
    if (current.matches(device.networkKeys)) return true;
    final hostSubnet = subnetKeyForHost(device.host);
    if (hostSubnet != null &&
        current.subnetKey != null &&
        hostSubnet == current.subnetKey) {
      return true;
    }
    return false;
  }

  Future<void> load() async {
    try {
      final saved = await store.read();
      devices = collapseDevices(saved);
      if (devices.length != saved.length) await store.write(devices);
    } catch (_) {
      devices = const [];
    }
    try {
      lastConnectedId = await store.readLastConnected();
    } catch (_) {
      lastConnectedId = null;
    }
    try {
      lastConnectedByNetwork = await store.readLastConnectedByNetwork();
    } catch (_) {
      lastConnectedByNetwork = const {};
    }
    await refreshNetwork(openLastRemote: true);
  }

  /// Re-reads Wi-Fi and optionally queues the last remote for this network.
  Future<void> refreshNetwork({bool openLastRemote = false}) async {
    final before = network?.key;
    try {
      network = await _readNetwork();
    } catch (_) {
      network = null;
    }
    if (network?.key != before) focusedId = null;
    if (openLastRemote) {
      _autoOpen = _remoteForCurrentNetwork();
    }
    notifyListeners();
  }

  /// Runs the system location prompt, then re-reads the Wi-Fi name.
  Future<void> allowLocation() async {
    await requestLocation();
    await refreshNetwork();
  }

  FarlyDevice? _remoteForCurrentNetwork() {
    final key = network?.key;
    final id = key == null
        ? lastConnectedId
        : lastConnectedByNetwork[key] ?? lastConnectedId;
    if (id == null) return null;
    final device = _deviceForId(id);
    if (device == null) return null;
    if (device.kind != DeviceKind.screen || !device.brand.commandsReady) {
      return null;
    }
    if (network != null && !isOnCurrentNetwork(device)) return null;
    return device;
  }

  FarlyDevice? _deviceForId(String id) {
    for (final device in devices) {
      if (device.id == id) return device;
    }
    final host = id.contains('@') ? id.split('@').last : null;
    if (host == null || host.isEmpty) return null;
    for (final device in devices) {
      if (device.host == host || device.hosts.contains(host)) return device;
    }
    return null;
  }

  /// The remote to reopen at launch, handed out once.
  FarlyDevice? takeAutoOpen() {
    final device = _autoOpen;
    _autoOpen = null;
    return device;
  }

  Future<void> scan() async {
    if (scanning) return;
    scanning = true;
    notice = null;
    focusedId = null;
    notifyListeners();
    try {
      if (!roomScanSupported) {
        notice = 'Scanning runs in the Farly app on iOS, Android, or Mac. The browser cannot see your Wi-Fi.';
        return;
      }
      feedbackLog.add('Scan started');
      final watch = Stopwatch()..start();
      await refreshNetwork();
      var found = await _scanDevices();
      if (found.isEmpty && !_scannedThisSession) {
        // On a fresh iOS install the Local Network prompt hides the first scan.
        await Future<void>.delayed(retryDelay);
        found = await _scanDevices();
      }
      _scannedThisSession = true;
      feedbackLog.add('Scan finished: ${found.length} found');
      appStats.time('Scan', watch.elapsed);
      appStats.count(found.isEmpty ? 'Scans, nothing found' : 'Scans, found');
      final seenAt = DateTime.now();
      final stamped = [for (final device in found) _stampNetwork(device)];
      final merged = mergeDevices(
        saved: devices,
        found: stamped,
        seenAt: seenAt,
      );
      newIds = newlyFoundIds(saved: devices, merged: merged, found: stamped);
      await _apply(merged);
      lastScanAt = seenAt;
      if (found.isEmpty) {
        notice = 'Nothing answered. Allow Local Network for Farly, stay on the TV’s Wi-Fi, or Add by address.';
      }
    } catch (_) {
      feedbackLog.add('Scan stopped early');
      appStats.count('Scans, stopped early');
      notice = 'The scan stopped early. You can add a device by address.';
    } finally {
      scanning = false;
      notifyListeners();
    }
  }

  Future<void> remember(FarlyDevice device) async {
    await _apply(
      mergeDevices(
        saved: devices,
        found: [_stampNetwork(device)],
        seenAt: DateTime.now(),
        matchByName: false,
      ),
    );
    notifyListeners();
  }

  /// Snapshot for LAN share with the Mac companion.
  DeviceSyncPayload exportSyncPayload({String source = 'farly'}) {
    return DeviceSyncPayload(
      devices: devices,
      lastConnectedId: lastConnectedId,
      lastConnectedByNetwork: lastConnectedByNetwork,
      exportedAt: DateTime.now(),
      source: source,
    );
  }

  /// Merges a phone (or Mac) dump into the local saved list.
  Future<SyncImportResult> importSyncPayload(DeviceSyncPayload payload) async {
    final before = {for (final device in devices) device.id};
    final merged = mergeImportedDevices(
      local: devices,
      imported: payload.devices,
    );
    devices = merged;
    await store.write(devices);

    lastConnectedByNetwork = mergeLastConnectedByNetwork(
      local: lastConnectedByNetwork,
      imported: payload.lastConnectedByNetwork,
    );
    await store.writeLastConnectedByNetwork(lastConnectedByNetwork);

    final importedLast = payload.lastConnectedId;
    if (importedLast != null && _deviceForId(importedLast) != null) {
      lastConnectedId = importedLast;
      await store.writeLastConnected(importedLast);
      _autoOpen = _remoteForCurrentNetwork();
    }

    var added = 0;
    var updated = 0;
    for (final device in merged) {
      if (before.contains(device.id)) {
        if (payload.devices.any((item) => sameDevice(item, device))) {
          updated++;
        }
      } else if (payload.devices.any((item) => sameDevice(item, device))) {
        added++;
      }
    }
    notice = added + updated == 0
        ? 'Nothing new to import.'
        : 'Imported $added new, updated $updated.';
    notifyListeners();
    return SyncImportResult(added: added, updated: updated);
  }

  Future<void> updateDevice(FarlyDevice device) async {
    final index = devices.indexWhere(
      (current) => current.id == device.id || sameDevice(current, device),
    );
    if (index < 0) {
      devices = [...devices, _stampNetwork(device)];
    } else {
      final previous = devices[index];
      // No Wi-Fi stamp here: a credential update is not proof the TV is on
      // this Wi-Fi (opening a TV from elsewhere would claim it). Scans and
      // markConnected stamp instead.
      final merged = device.copyWith(
        hosts: mergeHostHistory(
          primary: device.host,
          newer: device.candidateHosts,
          older: previous.candidateHosts,
        ),
        networkKeys: mergeNetworkKeys(
          newer: device.networkKeys,
          older: previous.networkKeys,
        ),
      );
      devices = [
        for (var i = 0; i < devices.length; i++)
          if (i == index) merged else devices[i],
      ];
      if (lastConnectedId == previous.id && previous.id != merged.id) {
        await _rewriteLastConnectedIds(previous.id, merged.id);
      }
    }
    await store.write(devices);
    notifyListeners();
  }

  /// Scans once and returns the saved TV if it answered on a new address.
  Future<FarlyDevice?> relocate(FarlyDevice device) async {
    if (!roomScanSupported) return null;
    try {
      feedbackLog.add('Rescan for saved TV started');
      newIds = const {};
      await refreshNetwork();
      final found = await _scanDevices();
      feedbackLog.add('Rescan finished: ${found.length} found');
      if (found.isEmpty) return null;
      final seenAt = DateTime.now();
      final stamped = [for (final item in found) _stampNetwork(item)];
      await _apply(
        mergeDevices(saved: devices, found: stamped, seenAt: seenAt),
      );
      lastScanAt = seenAt;
      notifyListeners();
      final match = findDevice(devices, device);
      if (match == null) return null;
      if (match.host == null) return null;
      if (match.host == device.host &&
          match.candidateHosts.every(device.candidateHosts.contains)) {
        return null;
      }
      return match;
    } catch (_) {
      return null;
    }
  }

  /// Remembers the device whose remote just connected, for this Wi-Fi.
  Future<void> markConnected(FarlyDevice device) async {
    if (device.brand == DeviceBrand.preview) return;
    connectedRealTv = true;
    if (network == null) {
      try {
        network = await _readNetwork();
      } catch (_) {
        network = null;
      }
    }
    final stamped = _stampNetwork(device);
    final networkKey = network?.key;
    final refocus = focusedId != stamped.id;
    focusedId = stamped.id;
    final needsStamp = stamped.networkKeys.any(
      (item) => !device.networkKeys.contains(item),
    );
    final needsLast = lastConnectedId != stamped.id;
    final needsByNet =
        networkKey != null && lastConnectedByNetwork[networkKey] != stamped.id;
    if (!needsStamp && !needsLast && !needsByNet) {
      if (refocus) notifyListeners();
      return;
    }

    if (needsStamp) {
      final index = devices.indexWhere(
        (current) => current.id == stamped.id || sameDevice(current, stamped),
      );
      if (index >= 0) {
        devices = [
          for (var i = 0; i < devices.length; i++)
            if (i == index) stamped else devices[i],
        ];
        await store.write(devices);
      }
    }
    if (needsLast) {
      lastConnectedId = stamped.id;
      await store.writeLastConnected(stamped.id);
    }
    if (networkKey != null && needsByNet) {
      final next = {...lastConnectedByNetwork, networkKey: stamped.id};
      lastConnectedByNetwork = next;
      await store.writeLastConnectedByNetwork(next);
    }
    notifyListeners();
  }

  Future<void> forget(FarlyDevice device) async {
    if (focusedId == device.id) focusedId = null;
    devices = [
      for (final current in devices)
        if (current.id != device.id) current,
    ];
    await store.write(devices);
    if (lastConnectedId == device.id) {
      lastConnectedId = null;
      await store.writeLastConnected(null);
    }
    final pruned = {
      for (final entry in lastConnectedByNetwork.entries)
        if (entry.value != device.id) entry.key: entry.value,
    };
    if (pruned.length != lastConnectedByNetwork.length) {
      lastConnectedByNetwork = pruned;
      await store.writeLastConnectedByNetwork(pruned);
    }
    notifyListeners();
  }

  FarlyDevice _stampNetwork(FarlyDevice device) {
    final current = network;
    if (current == null) {
      final hostKey = subnetKeyForHost(device.host);
      if (hostKey == null) return device;
      return device.copyWith(
        networkKeys: mergeNetworkKeys(
          newer: [hostKey],
          older: device.networkKeys,
        ),
      );
    }
    return device.copyWith(
      networkKeys: mergeNetworkKeys(
        newer: current.stampKeys,
        older: device.networkKeys,
      ),
    );
  }

  Future<void> _rewriteLastConnectedIds(String from, String to) async {
    lastConnectedId = to;
    await store.writeLastConnected(to);
    final next = {
      for (final entry in lastConnectedByNetwork.entries)
        entry.key: entry.value == from ? to : entry.value,
    };
    lastConnectedByNetwork = next;
    await store.writeLastConnectedByNetwork(next);
  }

  /// Saves a merged list, following the last connected device if the merge
  /// gave it a new id.
  Future<void> _apply(List<FarlyDevice> merged) async {
    final previous = lastConnected;
    devices = merged;
    await store.write(devices);
    if (previous == null) return;
    final moved = findDevice(devices, previous);
    if (moved != null && moved.id != previous.id) {
      await _rewriteLastConnectedIds(previous.id, moved.id);
    }
  }
}
