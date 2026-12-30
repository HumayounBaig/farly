// The real app with seeded TVs and a pretend connection, for store captures.
// Build it from a copy of the repo, never in place: flutter build remembers -t.
import 'package:farly/app.dart';
import 'package:farly/control/remote_session.dart';
import 'package:farly/control/roku_session.dart' show rokuKey;
import 'package:farly/discovery/network_context.dart';
import 'package:farly/models/farly_device.dart';
import 'package:farly/models/remote_action.dart';
import 'package:farly/models/stream_app.dart';
import 'package:farly/storage/device_store.dart';
import 'package:farly/storage/layout_store.dart';
import 'package:farly/storage/shortcut_store.dart';
import 'package:flutter/widgets.dart';

FarlyDevice _tv(
  String name,
  DeviceBrand brand,
  String icon, [
  String wifi = 'Home',
]) => FarlyDevice(
  id: name,
  uid: name,
  name: name,
  nameLocked: true,
  kind: DeviceKind.screen,
  brand: brand,
  icon: 'emoji:$icon',
  networkKeys: ['ssid:$wifi'],
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    FarlyApp(
      store: MemoryDeviceStore([
        _tv('Beach house', DeviceBrand.lg, 'sun', 'Beach house'),
      ]),
      readNetwork: () async => const NetworkFingerprint(
        key: 'ssid:Home',
        label: 'Home',
        ssidKey: 'ssid:Home',
      ),
      scanDevices: () async {
        await Future<void>.delayed(const Duration(milliseconds: 2500));
        return [
          _tv('Living room', DeviceBrand.roku, 'sofa'),
          _tv('Bedroom', DeviceBrand.samsung, 'bed'),
          _tv('Game room', DeviceBrand.lg, 'game'),
          _tv('Kitchen', DeviceBrand.androidTv, 'tv'),
        ];
      },
      sessions: (device, onCredentials) => _DemoSession(),
      shortcuts: MemoryShortcutStore(const [
        ShortcutSlot(appId: ShortcutSlot.customId, customLabel: 'Movies'),
        ShortcutSlot(appId: ShortcutSlot.customId, customLabel: 'Sports'),
      ]),
      layout: MemoryLayoutStore(),
      isTestFlight: () async => false,
      needsLocationExplainer: () async => false,
      requestLocation: () async {},
    ),
  );
}

/// Offers what [RokuSession] offers on a Roku TV, nothing more.
class _DemoSession extends RemoteSession {
  final _updates = SessionUpdates();

  @override
  Stream<SessionUpdate> get updates => _updates.stream;

  @override
  Future<void> open() async =>
      _updates.add(const SessionUpdate(SessionPhase.ready));

  @override
  Future<CommandResult> send(RemoteAction action) async =>
      const CommandResult(true);

  @override
  bool supports(RemoteAction action) => rokuKey(action) != null;

  @override
  bool get supportsText => true;

  @override
  Future<CommandResult> sendText(String text) async =>
      const CommandResult(true);

  @override
  PictureOffSupport get pictureOffSupport => PictureOffSupport.menu;

  @override
  bool get supportsMenuProbes => true;

  @override
  Future<({Duration position, Duration duration})?> playback() async => (
    position: const Duration(minutes: 24, seconds: 10),
    duration: const Duration(hours: 1, minutes: 48),
  );

  @override
  List<AppShortcut> get shortcuts => [
    for (final app in StreamApp.defaults) app.shortcutFor(DeviceBrand.roku),
  ];

  @override
  Future<CommandResult> launch(AppShortcut shortcut) async =>
      const CommandResult(true);

  @override
  Future<void> close() => _updates.close();
}
