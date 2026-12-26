import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../models/farly_device.dart';
import '../state/app_stats.dart';
import '../state/remote_controller.dart';
import '../state/room_model.dart';
import '../storage/layout_store.dart';
import '../storage/shortcut_store.dart';
import '../theme/farly_colors.dart';
import '../theme/farly_surfaces.dart';
import '../widgets/adaptive_dialog.dart';
import '../widgets/site_links.dart';
import '../widgets/bottom_aligned.dart';
import '../widgets/device_glyph.dart';
import '../widgets/farly_backdrop.dart';
import '../widgets/farly_mark.dart';
import '../widgets/festive_sheet.dart';
import '../widgets/snowfall.dart';
import '../widgets/farly_pill.dart';
import '../widgets/farly_press.dart';
import '../widgets/keys.dart';
import '../widgets/location_explainer_sheet.dart';
import '../widgets/scan_orb.dart';
import '../widgets/edit_device_sheet.dart';
import '../widgets/farly_list.dart';
import '../widgets/share_devices_sheet.dart';
import '../widgets/stats_notice.dart';
import 'feedback_page.dart';
import 'settings_page.dart';
import 'support_page.dart';
import 'open_device.dart';

class RoomPage extends StatefulWidget {
  const RoomPage({
    super.key,
    required this.room,
    this.sessions,
    this.shortcuts,
    this.layout,
  });

  final RoomModel room;
  final SessionBuilder? sessions;
  final ShortcutStore? shortcuts;
  final LayoutStore? layout;

  @override
  State<RoomPage> createState() => _RoomPageState();
}

class _RoomPageState extends State<RoomPage> with WidgetsBindingObserver {
  RoomModel get room => widget.room;
  SessionBuilder? get sessions => widget.sessions;
  ShortcutStore? get shortcuts => widget.shortcuts;
  LayoutStore? get layout => widget.layout;
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    room.addListener(_reopenLastRemote);
    _reopenLastRemote();
    WidgetsBinding.instance.addPostFrameCallback((_) => _firstOpen());
  }

  Future<void> _firstOpen() async {
    await _explainLocation();
    await appStats.ready;
    if (!mounted || await maybeShowStatsNotice(context)) return;
    if (mounted) await maybeShowFestiveSheet(context);
  }

  Future<void> _explainLocation() async {
    if (!await room.needsLocationExplainer() || !mounted) return;
    if (await showLocationExplainer(context)) await room.allowLocation();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    room.removeListener(_reopenLastRemote);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(room.refreshNetwork());
    }
  }

  void _reopenLastRemote() {
    final device = room.takeAutoOpen();
    if (device == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      openDevice(
        context,
        device,
        room: room,
        sessions: sessions,
        shortcuts: shortcuts,
        layout: layout,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      drawer: _SavedDevicesDrawer(
        room: room,
        onOpen: (device) {
          Navigator.pop(context);
          openDevice(
            context,
            device,
            room: room,
            sessions: sessions,
            shortcuts: shortcuts,
            layout: layout,
          );
        },
        onEdit: (device) async {
          Navigator.pop(context);
          await _editDevice(context, device);
        },
        onForget: (device) async {
          Navigator.pop(context);
          await _forget(context, device);
        },
        onShareWithMac: () {
          Navigator.pop(context);
          unawaited(showShareDevicesSheet(context, room));
        },
        onSupport: () {
          Navigator.pop(context);
          unawaited(
            Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const SupportPage()),
            ),
          );
        },
        onFeedback: () {
          Navigator.pop(context);
          unawaited(
            Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const FeedbackPage()),
            ),
          );
        },
        onSettings: () {
          Navigator.pop(context);
          unawaited(
            Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const SettingsPage()),
            ),
          );
        },
      ),
      body: FarlyBackdrop(
        child: Snowfall(
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListenableBuilder(
                  listenable: room,
                  builder: (context, _) {
                    final onNetwork = room.homeDevices;
                    return Column(
                      children: [
                        _Header(
                          count: onNetwork.length,
                          networkLabel: room.network == null
                              ? null
                              : (room.network!.ssidKey == null
                                    ? 'This Wi‑Fi'
                                    : room.network!.label),
                          onOpenSaved: () =>
                              _scaffoldKey.currentState?.openDrawer(),
                        ),
                        Expanded(
                          child: BottomAligned(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                            children: [
                              // Subtle progress line while a scan runs; the orb's rings alone are easy to miss.
                              if (room.scanning &&
                                  !MediaQuery.disableAnimationsOf(context))
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(2),
                                    child: const LinearProgressIndicator(
                                      key: Key('scan-progress'),
                                      minHeight: 2,
                                      color: FarlyColors.horizon,
                                      backgroundColor: Colors.transparent,
                                    ),
                                  ),
                                ),
                              if (onNetwork.isEmpty)
                                room.devices.isEmpty
                                    ? const _EmptyHorizon()
                                    : _EmptyOnNetwork(
                                        savedCount: room.devices.length,
                                      )
                              else
                                ..._deviceSection(context, onNetwork),
                              if (room.notice != null) ...[
                                const SizedBox(height: 14),
                                _Notice(text: room.notice!),
                              ],
                            ],
                          ),
                        ),
                        _Dock(
                          scanning: room.scanning,
                          onScan: room.scan,
                          onAdd: () => _addByAddress(context),
                          onPreview: () => openDevice(
                            context,
                            FarlyDevice.preview,
                            room: room,
                            sessions: sessions,
                            shortcuts: shortcuts,
                            layout: layout,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _deviceSection(BuildContext context, List<FarlyDevice> devices) {
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          'On this Wi‑Fi',
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ),
      FarlyListGroup(
        children: [
          for (final device in _sorted(devices))
            _DeviceCard(
              device: device,
              lastUsed: device.id == room.lastConnectedId,
              isNew: room.newIds.contains(device.id),
              onOpen: () => openDevice(
                context,
                device,
                room: room,
                sessions: sessions,
                shortcuts: shortcuts,
                layout: layout,
              ),
              onLongPress: () => _deviceActions(context, device),
            ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(left: 4, top: 8),
        child: Text(
          'Tap the three dots or hold a device to rename it, change its icon, or delete it.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      if (room.focusedId != null &&
          devices.length < room.devicesOnNetwork.length)
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 4),
          child: Text(
            'Scan to see other TVs',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
    ];
  }

  /// Last used first, then paired TVs, then by brand. Wi-Fi cannot tell which
  /// TV is physically nearest, so nothing here pretends to.
  List<FarlyDevice> _sorted(List<FarlyDevice> devices) {
    int weight(FarlyDevice d) => d.id == room.lastConnectedId
        ? 0
        : (d.token != null || d.clientKey != null ? 1 : 2);
    return [...devices]..sort((a, b) {
      final byWeight = weight(a).compareTo(weight(b));
      return byWeight != 0 ? byWeight : a.brand.rank.compareTo(b.brand.rank);
    });
  }

  Future<void> _editDevice(BuildContext context, FarlyDevice device) async {
    final edited = await showEditDeviceSheet(context, device);
    if (edited != null) await room.updateDevice(edited);
  }

  Future<void> _deviceActions(BuildContext context, FarlyDevice device) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => _DeviceActionsSheet(name: device.name),
    );
    if (!context.mounted) return;
    if (action == 'edit') {
      await _editDevice(context, device);
    } else if (action == 'forget') {
      await _forget(context, device);
    }
  }

  Future<void> _addByAddress(BuildContext context) async {
    final device = await showModalBottomSheet<FarlyDevice>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const _AddressSheet(),
    );
    if (device == null) return;
    await room.remember(device);
  }

  Future<void> _forget(BuildContext context, FarlyDevice device) async {
    final forget = await showAdaptiveDialog<bool>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: Text('Delete ${device.name}?'),
        content: const Text(
          'Removes this TV from Farly on your phone. You can add it again later.',
        ),
        actions: [
          adaptiveDialogAction(
            context,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          adaptiveDialogAction(
            context,
            destructive: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (forget == true) await room.forget(device);
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.count,
    required this.onOpenSaved,
    this.networkLabel,
  });

  final int count;
  final String? networkLabel;
  final VoidCallback onOpenSaved;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 20, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'All saved devices',
            onPressed: onOpenSaved,
            icon: const Icon(Icons.menu_rounded),
          ),
          const FarlyMark(size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Farly', style: Theme.of(context).textTheme.titleLarge),
                if (networkLabel != null)
                  Text(
                    networkLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          if (count > 0)
            FarlyPill(
              label: count == 1 ? '1 device' : '$count devices',
              color: FarlyColors.horizon,
              dot: true,
            ),
        ],
      ),
    );
  }
}

class _EmptyOnNetwork extends StatelessWidget {
  const _EmptyOnNetwork({required this.savedCount});

  final int savedCount;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Nothing on this Wi‑Fi yet.',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          savedCount == 1
              ? '1 saved device is on another network. Open the sidebar to delete or open it anyway.'
              : '$savedCount saved devices are on another network. Open the sidebar to delete or open them anyway.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}

/// Hidden until the Mac companion is released; there is nothing to share with yet.
const _showShareWithMac = false;

class _SavedDevicesDrawer extends StatelessWidget {
  const _SavedDevicesDrawer({
    required this.room,
    required this.onOpen,
    required this.onEdit,
    required this.onForget,
    required this.onShareWithMac,
    required this.onSupport,
    required this.onFeedback,
    required this.onSettings,
  });

  final RoomModel room;
  final ValueChanged<FarlyDevice> onOpen;
  final ValueChanged<FarlyDevice> onEdit;
  final ValueChanged<FarlyDevice> onForget;
  final VoidCallback onShareWithMac;
  final VoidCallback onSupport;
  final VoidCallback onFeedback;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: FarlyColors.night,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: room,
          builder: (context, _) {
            final here = room.devicesOnNetwork;
            final elsewhere = room.devicesElsewhere;
            final total = room.devices.length;
            final network = room.network;
            // A bare subnet ("192.168.0.x") means no Wi-Fi name is known.
            final wifi = network == null
                ? null
                : (network.ssidKey == null ? 'This Wi‑Fi' : network.label);
            Widget group(List<FarlyDevice> devices, bool onNetwork) {
              return FarlyListGroup(
                children: [
                  for (final device in devices)
                    _DrawerDeviceTile(
                      device: device,
                      onNetwork: onNetwork,
                      onOpen: () => onOpen(device),
                      onEdit: () => onEdit(device),
                      onForget: () => onForget(device),
                    ),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                  child: Text(
                    'Saved TVs',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Text(
                    total == 0
                        ? 'Nothing saved yet'
                        : [?wifi, '${here.length} here'].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                Expanded(
                  child: total == 0
                      ? Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            'Scan or add a TV to keep it here across Wi‑Fi networks.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          children: [
                            if (here.isNotEmpty) ...[
                              _DrawerSectionLabel('On this Wi‑Fi'),
                              group(here, true),
                            ],
                            if (elsewhere.isNotEmpty) ...[
                              _DrawerSectionLabel('Other Wi‑Fi'),
                              group(elsewhere, false),
                            ],
                          ],
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: FarlyListGroup(
                    children: [
                      if (_showShareWithMac &&
                          !kIsWeb &&
                          (defaultTargetPlatform == TargetPlatform.iOS ||
                              defaultTargetPlatform == TargetPlatform.android))
                        FarlyListRow(
                          leading: const Icon(
                            Icons.laptop_mac_rounded,
                            color: FarlyColors.mist,
                          ),
                          title: 'Share with Mac',
                          muted: total == 0,
                          onTap: total == 0 ? null : onShareWithMac,
                        ),
                      FarlyListRow(
                        leading: const Icon(
                          Icons.favorite_border_rounded,
                          color: FarlyColors.mist,
                        ),
                        title: 'Support Farly',
                        onTap: onSupport,
                      ),
                      FarlyListRow(
                        leading: const Icon(
                          Icons.feedback_outlined,
                          color: FarlyColors.mist,
                        ),
                        title: 'Send feedback',
                        onTap: onFeedback,
                      ),
                      if (SettingsPage.hasSettings)
                        FarlyListRow(
                          leading: const Icon(
                            Icons.settings_outlined,
                            color: FarlyColors.mist,
                          ),
                          title: 'Settings',
                          onTap: onSettings,
                        ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: SiteLinks(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DrawerSectionLabel extends StatelessWidget {
  const _DrawerSectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium),
    );
  }
}

String _elsewhereSubtitle(FarlyDevice device) {
  for (final key in device.networkKeys) {
    if (key.startsWith('ssid:') && key.length > 5) {
      return 'Saved on ${key.substring(5)}';
    }
  }
  return 'Not on this Wi‑Fi';
}

class _DrawerDeviceTile extends StatelessWidget {
  const _DrawerDeviceTile({
    required this.device,
    required this.onNetwork,
    required this.onOpen,
    required this.onEdit,
    required this.onForget,
  });

  final FarlyDevice device;
  final bool onNetwork;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onForget;

  Future<void> _actions(BuildContext context) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => _DeviceActionsSheet(name: device.name),
    );
    if (action == 'edit') onEdit();
    if (action == 'forget') onForget();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Edit'): onEdit,
        const CustomSemanticsAction(label: 'Delete'): onForget,
      },
      child: Dismissible(
        key: ValueKey(device.id),
        direction: DismissDirection.endToStart,
        // Never actually dismissed: the swipe hands off to the delete confirm.
        confirmDismiss: (_) async {
          onForget();
          return false;
        },
        background: Container(
          color: FarlyColors.clay.withValues(alpha: 0.25),
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          child: const Icon(
            Icons.delete_outline_rounded,
            color: FarlyColors.bone,
          ),
        ),
        child: FarlyListRow(
          leading: Opacity(
            opacity: onNetwork ? 1 : 0.55,
            child: DeviceGlyph(device: device, size: 36),
          ),
          title: device.name,
          detail: onNetwork ? device.brand.label : _elsewhereSubtitle(device),
          trailing: const Icon(
            Icons.chevron_right_rounded,
            color: FarlyColors.mist,
          ),
          onTap: onOpen,
          onLongPress: () => _actions(context),
        ),
      ),
    );
  }
}

class _EmptyHorizon extends StatelessWidget {
  const _EmptyHorizon();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 220,
            height: 220,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  FarlyColors.horizon.withValues(alpha: 0.18),
                  FarlyColors.horizon.withValues(alpha: 0),
                ],
              ),
            ),
            alignment: Alignment.center,
            child: const FarlyMark(size: 168, background: false),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Find what’s\nacross the room.',
          style: Theme.of(context).textTheme.displaySmall,
        ),
        const SizedBox(height: 10),
        Text(
          'One tap looks for smart TVs on this Wi-Fi.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.info_outline_rounded,
          size: 18,
          color: FarlyColors.horizon,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}

class _DeviceActionsSheet extends StatelessWidget {
  const _DeviceActionsSheet({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF243731), FarlyColors.night],
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: FarlyColors.edge)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: FarlyColors.mist.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(name, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 14),
            FarlyListGroup(
              inset: 52,
              children: [
                FarlyListRow(
                  leading: const Icon(
                    Icons.edit_rounded,
                    color: FarlyColors.mist,
                  ),
                  title: 'Rename or change icon',
                  onTap: () => Navigator.pop(context, 'edit'),
                ),
                FarlyListRow(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: FarlyColors.mist,
                  ),
                  title: 'Delete',
                  onTap: () => Navigator.pop(context, 'forget'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.device,
    required this.lastUsed,
    this.isNew = false,
    required this.onOpen,
    required this.onLongPress,
  });

  final FarlyDevice device;
  final bool lastUsed;
  final bool isNew;
  final VoidCallback onOpen;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return FarlyListRow(
      leading: DeviceGlyph(device: device, size: 36),
      title: device.name,
      detail: deviceDetailLine(device, [
        if (isNew) 'New',
        if (lastUsed) 'Last used',
        if (device.token != null || device.clientKey != null) 'Paired before',
        if (kDebugMode && device.host != null) device.host!,
      ]),
      padding: const EdgeInsets.only(left: 16, right: 8),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Own semantics node, so screen readers reach it apart from the row.
          Semantics(
            container: true,
            child: Pressable(
              onPressed: onLongPress,
              label: 'More options for ${device.name}',
              child: const SizedBox(
                width: 44,
                height: 44,
                child: Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: FarlyColors.mist,
                ),
              ),
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: FarlyColors.mist),
        ],
      ),
      onTap: onOpen,
      onLongPress: onLongPress,
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock({
    required this.scanning,
    required this.onScan,
    required this.onAdd,
    required this.onPreview,
  });

  final bool scanning;
  final VoidCallback onScan;
  final VoidCallback onAdd;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      decoration: FarlySurfaces.glass(radius: 36),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: _DockAction(
              icon: Icons.add_rounded,
              label: 'Add by address',
              onPressed: onAdd,
            ),
          ),
          ScanOrb(scanning: scanning, onPressed: onScan),
          Expanded(
            child: _DockAction(
              icon: Icons.touch_app_rounded,
              label: 'Preview the pad',
              onPressed: onPreview,
            ),
          ),
        ],
      ),
    );
  }
}

class _DockAction extends StatelessWidget {
  const _DockAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onPressed: onPressed,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KeyFace(icon: icon, size: 52, tint: FarlyColors.horizon),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(
              color: FarlyColors.mist,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

class _AddressSheet extends StatefulWidget {
  const _AddressSheet();

  @override
  State<_AddressSheet> createState() => _AddressSheetState();
}

class _AddressSheetState extends State<_AddressSheet> {
  final _address = TextEditingController();
  final _name = TextEditingController();
  DeviceBrand _brand = DeviceBrand.roku;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF243731), FarlyColors.night],
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        border: Border(top: BorderSide(color: FarlyColors.edge)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: FarlyColors.mist.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Add by address',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Find the IP address in the TV’s network settings.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            _Field(
              controller: _address,
              hint: '192.168.1.20',
              icon: Icons.lan_outlined,
              keyboard: TextInputType.visiblePassword,
            ),
            const SizedBox(height: 10),
            _Field(
              controller: _name,
              hint: 'Name, optional',
              icon: Icons.edit_outlined,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final brand in _manualBrands)
                  _BrandChoice(
                    label: brand.label,
                    selected: _brand == brand,
                    onPressed: () => setState(() => _brand = brand),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: FarlyColors.clayText),
              ),
            ],
            const SizedBox(height: 18),
            FarlyPress(
              label: 'Save',
              icon: Icons.check_rounded,
              filled: true,
              expand: true,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }

  void _save() {
    final host = _address.text.trim();
    if (!isIpv4Address(host)) {
      setState(() => _error = 'Enter an IPv4 address.');
      return;
    }
    final name = _name.text.trim();
    Navigator.pop(
      context,
      FarlyDevice(
        id: FarlyDevice.idFor(_brand, host),
        name: name.isEmpty ? _brand.label : name,
        kind: _brand.kind,
        brand: _brand,
        host: host,
        port: _brand.defaultPort,
        source: 'manual',
      ),
    );
  }
}

const _manualBrands = [
  DeviceBrand.roku,
  DeviceBrand.samsung,
  DeviceBrand.lg,
  DeviceBrand.androidTv,
  DeviceBrand.appleTv,
  DeviceBrand.broadlink,
];

class _BrandChoice extends StatelessWidget {
  const _BrandChoice({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onPressed: onPressed,
      selected: selected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: selected
            ? FarlySurfaces.sunPill(radius: 999)
            : BoxDecoration(
                color: const Color(0x0FFFFFFF),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: FarlyColors.edge),
              ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: TextStyle(
                color: selected ? FarlyColors.night : FarlyColors.bone,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    required this.icon,
    this.keyboard,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? keyboard;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboard,
      autocorrect: keyboard == null,
      style: const TextStyle(color: FarlyColors.bone),
      cursorColor: FarlyColors.horizon,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: FarlyColors.mist),
        prefixIcon: Icon(icon, color: FarlyColors.mist, size: 20),
        filled: true,
        fillColor: const Color(0x14FFFFFF),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: FarlyColors.edge),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: FarlyColors.horizon),
        ),
      ),
    );
  }
}
