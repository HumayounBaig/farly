import 'dart:async';
import 'dart:convert';

import 'package:farly/control/remote_session.dart';
import 'package:farly/models/farly_device.dart';
import 'package:farly/models/remote_action.dart';
import 'package:farly/state/remote_controller.dart';
import 'package:farly/state/room_model.dart';
import 'package:farly/storage/device_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _tv = FarlyDevice(
  id: 'roku@192.168.1.20',
  name: 'Den',
  kind: DeviceKind.screen,
  brand: DeviceBrand.roku,
  host: '192.168.1.20',
);

void main() {
  test(
    'a stored device from another version is skipped, not the list',
    () async {
      final valid = _tv.toJson();
      final future = {..._tv.toJson(), 'id': 'x', 'brand': 'futureBrand'};
      final badKind = {..._tv.toJson(), 'id': 'y', 'kind': 'hologram'};
      SharedPreferences.setMockInitialValues({
        'farly.devices': '[${_json(valid)},${_json(future)},${_json(badKind)}]',
      });
      final devices = await PreferencesDeviceStore().read();
      expect(devices.map((d) => d.id), [_tv.id]);
    },
  );

  test('the first empty scan retries once, later empty scans do not', () async {
    var calls = 0;
    final model = RoomModel(
      store: MemoryDeviceStore(),
      scanDevices: () async {
        calls += 1;
        return calls == 2 ? [_tv] : const [];
      },
      retryDelay: Duration.zero,
    );
    await model.scan();
    expect(calls, 2);
    expect(model.devices, hasLength(1));
    expect(model.notice, isNull);

    calls = 10;
    await model.scan();
    expect(calls, 11);
    expect(model.notice, contains('Local Network'));
  });

  test('a token the TV issues while connecting is kept', () async {
    final saved = <FarlyDevice>[];
    late _PairingSession session;
    final controller = RemoteController(
      device: _tv,
      onCredentials: saved.add,
      sessions: (device, sink) => session = _PairingSession(device, sink),
    );
    await controller.connect();
    expect(saved.last.token, 'tv-token');
    expect(controller.device.token, 'tv-token');
    // A reconnect rebinds the session; it must not lose the token.
    expect(session.device.token, 'tv-token');
    controller.dispose();
  });

  test('a token issued after the TV moved survives the relocate', () async {
    final saved = <FarlyDevice>[];
    final controller = RemoteController(
      device: _tv,
      onCredentials: saved.add,
      sessions: (device, sink) => _PairingSession(device, sink, dead: _tv.host),
      relocate: (device) async => _tv.copyWith(host: '192.168.1.80'),
    );
    await controller.connect();
    expect(controller.device.host, '192.168.1.80');
    expect(controller.device.token, 'tv-token');
    expect(saved.last.token, 'tv-token');
    controller.dispose();
  });

  test('a remote popped mid-send does not notify after dispose', () async {
    final controller = RemoteController(
      device: _tv,
      onCredentials: (_) {},
      sessions: (device, sink) =>
          NotedSession(phase: SessionPhase.ready, detail: 'No device'),
    );
    await controller.connect();
    await Future<void>.delayed(Duration.zero);
    final pending = controller.launch(
      AppShortcut.plain('YouTube', 'https://www.youtube.com'),
    );
    controller.dispose();
    await pending;
  });

  test('text edits run one at a time, in order', () async {
    final session = _SlowTextSession();
    final controller = RemoteController(
      device: _tv,
      onCredentials: (_) {},
      sessions: (device, sink) => session,
    );
    await controller.connect();
    await Future<void>.delayed(Duration.zero);
    final first = controller.sendText('ab');
    final second = controller.sendText('cd');
    await Future<void>.delayed(Duration.zero);
    expect(session.log, ['start ab']); // second waits for the first
    session.gates.first.complete();
    await first;
    await Future<void>.delayed(Duration.zero);
    session.gates.last.complete();
    await second;
    expect(session.log, ['start ab', 'end ab', 'start cd', 'end cd']);
    controller.dispose();
  });

  test('another key stops a timeline jump', () async {
    final session = _RecordingSession();
    final controller = RemoteController(
      device: _tv,
      onCredentials: (_) {},
      sessions: (device, sink) => session,
    );
    await controller.connect();
    await Future<void>.delayed(Duration.zero);
    final jump = controller.sendSeekPresses(RemoteAction.right, 50);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await controller.send(RemoteAction.home);
    await jump;
    expect(session.sent.last, RemoteAction.home);
    expect(session.sent.length, lessThan(6));

    session.sent.clear();
    await controller.sendSeekPresses(RemoteAction.left, 2);
    expect(session.sent, [RemoteAction.left, RemoteAction.left]);
    controller.dispose();
  });

  test('auto back closes only the TV menus left open', () async {
    Future<List<RemoteAction>> run(
      List<RemoteAction> presses, [
      Future<void> Function(RemoteController c)? then,
    ]) async {
      final session = _RecordingSession();
      final controller = RemoteController(
        device: _tv,
        onCredentials: (_) {},
        sessions: (device, sink) => session,
      );
      await controller.connect();
      await Future<void>.delayed(Duration.zero);
      for (final a in presses) {
        await controller.send(a);
      }
      await then?.call(controller);
      session.sent.clear();
      await controller.sendAutoBack();
      await controller.sendAutoBack();
      controller.dispose();
      return session.sent;
    }

    const back = RemoteAction.back;
    expect(await run([RemoteAction.menu]), [back]);
    expect(await run([RemoteAction.menu, back]), isEmpty);
    // Changing settings inside the menu keeps it open.
    expect(
      await run([RemoteAction.menu, RemoteAction.down, RemoteAction.select]),
      [back],
    );
    // Stack: two menus opened, one closed by the user, one left for us.
    expect(
      await run([RemoteAction.menu, RemoteAction.menu, back]),
      [back],
    );
    expect(await run([RemoteAction.menu, RemoteAction.menu]), [back, back]);
    expect(await run([RemoteAction.menu, RemoteAction.home]), isEmpty);
    expect(await run([back, RemoteAction.menu, back, back]), isEmpty);
    expect(await run([RemoteAction.play]), isEmpty);
    expect(await run([]), isEmpty);
    expect(
      await run([RemoteAction.menu], (c) => c.launch(
        AppShortcut.plain('YouTube', 'https://www.youtube.com'),
      )),
      isEmpty,
    );
  });

  test('updateDevice replaces a row that only shares host history', () async {
    const saved = FarlyDevice(
      id: 'androidTv@192.168.1.20',
      name: 'Android TV',
      kind: DeviceKind.screen,
      brand: DeviceBrand.androidTv,
      host: '192.168.1.20',
      token: 'cert',
      clientKey: 'key',
      hosts: ['192.168.1.20', '192.168.1.80'],
    );
    final model = RoomModel(store: MemoryDeviceStore([saved]));
    await model.load();
    await model.updateDevice(
      const FarlyDevice(
        id: 'androidTv@192.168.1.80',
        name: 'Android TV',
        kind: DeviceKind.screen,
        brand: DeviceBrand.androidTv,
        host: '192.168.1.80',
        token: 'cert',
        clientKey: 'key',
        hosts: ['192.168.1.80', '192.168.1.20'],
      ),
    );
    expect(model.devices, hasLength(1));
    expect(model.devices.single.host, '192.168.1.80');
    expect(model.devices.single.token, 'cert');
  });

  test('markConnected uses the live rebound device for auto-open', () async {
    const opened = FarlyDevice(
      id: 'roku@192.168.1.20',
      name: 'Den',
      kind: DeviceKind.screen,
      brand: DeviceBrand.roku,
      host: '192.168.1.20',
      hosts: ['192.168.1.20', '192.168.1.80'],
    );
    final live = opened.copyWith(host: '192.168.1.80');
    final store = MemoryDeviceStore([opened]);
    final model = RoomModel(store: store);
    await model.load();
    await model.updateDevice(live);
    await model.markConnected(live);
    expect(model.lastConnected?.host, '192.168.1.80');

    final again = RoomModel(store: store);
    await again.load();
    expect(again.takeAutoOpen()?.host, '192.168.1.80');
  });

  test('relocate updates a saved TV that answered on a new address', () async {
    const saved = FarlyDevice(
      id: 'roku@192.168.1.20',
      name: 'Den',
      kind: DeviceKind.screen,
      brand: DeviceBrand.roku,
      host: '192.168.1.20',
      uid: 'roku-yn00',
    );
    final model = RoomModel(
      store: MemoryDeviceStore([saved]),
      scanDevices: () async => [
        const FarlyDevice(
          id: 'roku@192.168.1.80',
          name: 'Den',
          kind: DeviceKind.screen,
          brand: DeviceBrand.roku,
          host: '192.168.1.80',
          uid: 'roku-yn00',
        ),
      ],
    );
    await model.load();
    final moved = await model.relocate(saved);
    expect(moved?.host, '192.168.1.80');
    expect(model.devices.single.host, '192.168.1.80');
    expect(
      model.devices.single.candidateHosts,
      containsAll(['192.168.1.80', '192.168.1.20']),
    );
  });

  test(
    'remote tries a remembered address when the saved one is dead',
    () async {
      final opened = <String>[];
      final device = FarlyDevice(
        id: 'roku@192.168.1.20',
        name: 'Den',
        kind: DeviceKind.screen,
        brand: DeviceBrand.roku,
        host: '192.168.1.20',
        hosts: const ['192.168.1.20', '192.168.1.80'],
      );
      final controller = RemoteController(
        device: device,
        onCredentials: (_) {},
        sessions: (device, sink) => _HostAwareSession(opened),
      );
      await controller.connect();
      expect(opened, ['192.168.1.20', '192.168.1.80']);
      expect(controller.phase, SessionPhase.ready);
      expect(controller.device.host, '192.168.1.80');
      expect(controller.device.id, 'roku@192.168.1.20');
      controller.dispose();
    },
  );

  test('a press after the TV slept reconnects to the saved host, then sends',
      () async {
    final opened = <String>[];
    var rescans = 0;
    final session = _HostAwareSession(opened)..canRetry = true;
    final controller = RemoteController(
      device: _tv.copyWith(host: '192.168.1.80'),
      onCredentials: (_) {},
      sessions: (device, sink) => session..rebind(device),
      relocate: (_) async {
        rescans++;
        return null;
      },
    );
    await controller.connect();
    session.asleep = true;
    session.emit(const SessionUpdate(SessionPhase.failed));
    await pumpEventQueue();
    expect(controller.phase, SessionPhase.failed);
    session.asleep = false;
    final rescansBefore = rescans; // the automatic drop recovery may have run
    await controller.send(RemoteAction.power);
    expect(rescans, rescansBefore);
    expect(opened.last, '192.168.1.80');
    expect(controller.phase, SessionPhase.ready);
    expect(session.sent, [RemoteAction.power]);
    controller.dispose();
  });

  test('a press while the TV is still asleep tries once and sends nothing',
      () async {
    final opened = <String>[];
    final session = _HostAwareSession(opened)..canRetry = true;
    final controller = RemoteController(
      device: _tv.copyWith(host: '192.168.1.99'),
      onCredentials: (_) {},
      sessions: (device, sink) => session..rebind(device),
    );
    await controller.connect();
    final before = opened.length;
    await controller.send(RemoteAction.power);
    expect(opened.length, before + 1);
    expect(controller.phase, SessionPhase.failed);
    expect(session.sent, isEmpty);
    controller.dispose();
  });

  test('refreshAfterBackground reopens a socket session without a connecting flash',
      () async {
    final session = _SocketSession();
    final controller = RemoteController(
      device: _tv,
      onCredentials: (_) {},
      sessions: (device, sink) => session,
    );
    await controller.connect();
    final phases = <SessionPhase>[];
    controller.addListener(() => phases.add(controller.phase));
    final refresh = controller.refreshAfterBackground();
    await controller.send(RemoteAction.up); // waits for the reopen
    await refresh;
    expect(session.retries, 1);
    expect(phases, isNot(contains(SessionPhase.connecting)));
    expect(controller.phase, SessionPhase.ready);
    expect(session.sent, [RemoteAction.up]);
    controller.dispose();
  });

  test('refreshAfterBackground leaves HTTP sessions alone', () async {
    final session = _RecordingSession();
    final controller = RemoteController(
      device: _tv,
      onCredentials: (_) {},
      sessions: (device, sink) => session,
    );
    await controller.connect();
    await controller.refreshAfterBackground();
    expect(session.sent, isEmpty);
    expect(controller.phase, SessionPhase.ready);
    controller.dispose();
  });
}

/// Like a websocket session: retry() closes the old socket and reopens.
class _SocketSession extends _RecordingSession {
  var retries = 0;

  @override
  bool get canRetry => true;

  @override
  Future<void> retry() async {
    retries++;
    _updates.add(const SessionUpdate(SessionPhase.connecting));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await open();
  }
}

class _RecordingSession extends RemoteSession {
  final sent = <RemoteAction>[];
  final _updates = SessionUpdates();

  @override
  Stream<SessionUpdate> get updates => _updates.stream;

  @override
  Future<void> open() async => _updates.add(
    const SessionUpdate(SessionPhase.ready, detail: 'Connected'),
  );

  @override
  Future<CommandResult> send(RemoteAction action) async {
    sent.add(action);
    return const CommandResult(true);
  }

  @override
  Future<void> close() => _updates.close();
}

/// Holds each text edit open until the test releases it.
class _SlowTextSession extends _RecordingSession {
  final log = <String>[];
  final gates = <Completer<void>>[];

  @override
  bool get supportsText => true;

  @override
  Future<CommandResult> sendText(String text) async {
    log.add('start $text');
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    log.add('end $text');
    return const CommandResult(true);
  }
}

class _HostAwareSession extends RemoteSession {
  _HostAwareSession(this.opened);

  final List<String> opened;
  FarlyDevice device = const FarlyDevice(
    id: 'x',
    name: 'x',
    kind: DeviceKind.screen,
    brand: DeviceBrand.roku,
  );
  final _updates = SessionUpdates();

  @override
  Stream<SessionUpdate> get updates => _updates.stream;

  @override
  void rebind(FarlyDevice next) => device = next;

  @override
  Future<void> open() async {
    final host = device.host ?? '';
    opened.add(host);
    if (host == '192.168.1.80' && !asleep) {
      _updates.add(
        const SessionUpdate(SessionPhase.ready, detail: 'Connected'),
      );
      return;
    }
    _updates.add(
      const SessionUpdate(SessionPhase.failed, detail: 'Unreachable'),
    );
  }

  final sent = <RemoteAction>[];
  var asleep = false;

  /// Socket sessions (Android TV, Samsung, LG) reconnect on a press.
  @override
  bool canRetry = false;

  void emit(SessionUpdate update) => _updates.add(update);

  @override
  Future<CommandResult> send(RemoteAction action) async {
    sent.add(action);
    return const CommandResult(true);
  }

  @override
  Future<void> close() => _updates.close();
}

/// Gets a token from the TV during open, like Samsung or LG after Allow.
class _PairingSession extends _RecordingSession {
  _PairingSession(this.device, this.sink, {this.dead});

  FarlyDevice device;
  final CredentialSink sink;
  final String? dead;

  @override
  void rebind(FarlyDevice next) => device = next;

  @override
  Future<void> open() async {
    if (device.host == dead) {
      return _updates.add(const SessionUpdate(SessionPhase.failed));
    }
    device = device.copyWith(token: 'tv-token');
    sink(device);
    await super.open();
  }
}

String _json(Map<String, dynamic> map) => jsonEncode(map);
