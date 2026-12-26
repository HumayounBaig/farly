import 'dart:async';
import 'dart:convert';

import 'package:farly/control/remote_session.dart';
import 'package:farly/models/farly_device.dart';
import 'package:farly/models/remote_action.dart';
import 'package:farly/state/app_stats.dart';
import 'package:farly/state/remote_controller.dart';
import 'package:farly/widgets/horizon_pad.dart';
import 'package:farly/app.dart';
import 'package:farly/storage/device_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _tv = FarlyDevice(
  id: 'roku@192.168.1.20',
  name: 'Den',
  kind: DeviceKind.screen,
  brand: DeviceBrand.roku,
  host: '192.168.1.20',
);

class _Session extends RemoteSession {
  _Session(this.phases);

  final List<SessionPhase> phases;
  final _updates = SessionUpdates();

  @override
  Stream<SessionUpdate> get updates => _updates.stream;
  var _opened = false;

  /// Reopening only repeats the last phase, so a dropped TV stays down.
  @override
  Future<void> open() async {
    for (final phase in _opened ? [phases.last] : phases) {
      _updates.add(SessionUpdate(phase));
    }
    _opened = true;
  }

  @override
  Future<CommandResult> send(RemoteAction action) async =>
      const CommandResult(true);
  @override
  Future<void> close() => _updates.close();
}

const _saved = '{"lastSent":null,"counts":{},"timings":{}}';

typedef _Report = Map<String, dynamic>;

AppStats _stats(List<_Report> sent, {int status = 204}) => AppStats(
  endpoint: 'https://stats.test/v1/report',
  client: MockClient((request) async {
    sent.add(jsonDecode(request.body) as _Report);
    return http.Response('', status);
  }),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({
    'farly.stats': _saved,
    'farly.statsOff': false,
  }));

  test('sends once a day, with only what changed', () async {
    final sent = <_Report>[];
    final stats = _stats(sent)..count('Keys sent', 2);
    await stats.load();
    stats.time('Scan', const Duration(milliseconds: 100));
    await stats.send();
    expect(sent.single['counts'], {'Keys sent': 2});
    expect(sent.single['timings'], {'Scan': [100]});
    expect(sent.single['first'], isTrue);
    expect(sent.single.keys, {'platform', 'version', 'first', 'counts', 'timings'});

    stats.count('Keys sent');
    await stats.send();
    await stats.save();
    final restarted = _stats(sent);
    await restarted.load();
    await restarted.send();
    expect(sent, hasLength(1));
  });

  test('a failed send keeps the totals for the next try', () async {
    final failed = <_Report>[];
    final stats = _stats(failed, status: 500);
    await stats.load();
    stats
      ..count('Keys sent', 2)
      ..time('Scan', const Duration(milliseconds: 100));
    await stats.send();
    stats.count('Keys sent');
    await stats.save();

    final sent = <_Report>[];
    final restarted = _stats(sent);
    await restarted.load();
    await restarted.send();
    expect(sent.single['counts'], {'Keys sent': 3});
    expect(sent.single['timings'], {'Scan': [100]});
  });

  test('on by default; an opt-out sticks and drops what was waiting', () async {
    SharedPreferences.setMockInitialValues({});
    final sent = <_Report>[];
    final stats = _stats(sent)..count('App starts');
    await stats.load();
    expect(stats.sharing, isTrue);
    expect(stats.needsNotice, isTrue);
    await stats.send(); // not before the notice is answered
    expect(sent, isEmpty);
    await stats.setSharing(false);
    expect(stats.needsNotice, isFalse);
    stats.count('Keys sent');
    await stats.send();
    expect(sent, isEmpty);

    // Damaged totals must not turn it back on.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('farly.stats', '{broken');
    final restarted = _stats(sent)..count('App starts');
    await restarted.load();
    await restarted.send();
    expect(restarted.sharing, isFalse);
    expect(sent, isEmpty);

    await restarted.setSharing(true);
    expect(sent.single['counts'], isEmpty);
  });

  test('opting out and in during a failed send still deletes totals', () async {
    final answer = Completer<http.Response>();
    final stats = AppStats(
      endpoint: 'https://stats.test/v1/report',
      client: MockClient((_) => answer.future),
    );
    await stats.load();
    stats.count('Keys sent', 7);
    final sending = stats.send();
    await stats.setSharing(false);
    await stats.setSharing(true);
    answer.complete(http.Response('', 500));
    await sending;
    final prefs = await SharedPreferences.getInstance();
    final saved = jsonDecode(prefs.getString('farly.stats')!) as _Report;
    expect(saved['counts'], isEmpty);
  });

  test('without an endpoint nothing is sent', () async {
    final stats = AppStats(
      endpoint: '',
      client: MockClient((_) async => fail('must not send')),
    );
    await stats.load();
    await stats.send();
    expect(stats.available, isFalse);
  });

  test('sessions record connections, but not pairing time or the preview', () async {
    Future<Map<String, dynamic>> saved(
      List<SessionPhase> phases, {
      FarlyDevice tv = _tv,
      bool answers = true,
    }) async {
      SharedPreferences.setMockInitialValues({
    'farly.stats': _saved,
    'farly.statsOff': false,
  });
      await appStats.load();
      await appStats.setSharing(false); // clears the previous run
      await appStats.setSharing(true);
      final controller = RemoteController(
        device: tv,
        onCredentials: (_) {},
        sessions: (_, _) => _Session(phases),
        answers: (_, _) async => answers,
      );
      await controller.connect();
      await Future<void>.delayed(Duration.zero);
      await controller.send(RemoteAction.up);
      controller.dispose();
      await appStats.save();
      final prefs = await SharedPreferences.getInstance();
      return jsonDecode(prefs.getString('farly.stats')!)
          as Map<String, dynamic>;
    }

    final ready = await saved([SessionPhase.ready]);
    expect(ready['counts'], {'Connected, Roku': 1, 'Keys sent': 1});
    expect((ready['timings'] as Map).keys, {'Connect, Roku', 'Key press'});

    final paired = await saved([SessionPhase.pairing, SessionPhase.ready]);
    expect((paired['timings'] as Map).keys, {'Key press'});

    final failed = await saved([SessionPhase.failed]);
    expect(failed['counts'], {'Connect failed, Roku': 1});

    final off = await saved([SessionPhase.failed], answers: false);
    expect(off['counts'], {'TV off or away': 1});

    final dropped = await saved([SessionPhase.ready, SessionPhase.failed]);
    expect(dropped['counts'], containsPair('Connection dropped', 1));

    final switchedOff = await saved([
      SessionPhase.ready,
      SessionPhase.failed,
    ], answers: false);
    expect(switchedOff['counts'], containsPair('TV off or away', 1));
    expect(switchedOff['counts'], isNot(contains('Connection dropped')));

    final preview = await saved([
      SessionPhase.ready,
    ], tv: FarlyDevice.preview);
    expect(preview['counts'], isEmpty);
    await appStats.setSharing(false);
  });

  for (final share in [true, false]) {
    testWidgets('first open shows the notice; answer $share sticks', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await appStats.load();
      // Never reached: test bindings answer every request with a 400.
      appStats.endpoint = 'https://stats.test/v1/report';
      addTearDown(() => appStats.endpoint = '');
      Future<void> open() async {
        await tester.pumpWidget(
          FarlyApp(
            key: UniqueKey(),
            readNetwork: () async => null,
            store: MemoryDeviceStore([_tv]),
            scanDevices: () async => const [],
          ),
        );
        await tester.pumpAndSettle();
      }

      await open();
      expect(find.text('Farly shares anonymous stats'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10)); // tapping outside is no answer
      await tester.pumpAndSettle();
      await tester.tap(find.text(share ? 'OK' : 'Turn off'));
      await tester.pumpAndSettle();
      expect(appStats.sharing, share);

      await appStats.load();
      await open();
      expect(find.text('Farly shares anonymous stats'), findsNothing);
      expect(appStats.sharing, share);
    });
  }

  testWidgets('the notice waits until the remote is closed', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await appStats.load();
    appStats.endpoint = 'https://stats.test/v1/report';
    addTearDown(() => appStats.endpoint = '');
    await tester.pumpWidget(
      FarlyApp(
        readNetwork: () async => null,
        store: MemoryDeviceStore([_tv], _tv.id),
        scanDevices: () async => const [],
        sessions: (_, _) => _Session([SessionPhase.ready]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HorizonPad), findsOneWidget);
    expect(find.text('Farly shares anonymous stats'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Back to devices'));
    await tester.pumpAndSettle();
    expect(find.text('Farly shares anonymous stats'), findsOneWidget);
    await tester.tap(find.text('Turn off'));
    await tester.pumpAndSettle();
  });

  testWidgets('the settings switch asks before turning sharing off', (tester) async {
    SharedPreferences.setMockInitialValues({
    'farly.stats': _saved,
    'farly.statsOff': false,
  });
    await appStats.setSharing(true);
    appStats.endpoint = 'https://stats.test/v1/report';
    addTearDown(() => appStats.endpoint = '');
    tester.view.physicalSize = const Size(375, 667); // iPhone SE
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FarlyApp(
        readNetwork: () async => null,
        store: MemoryDeviceStore([_tv]),
        scanDevices: () async => const [],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('All saved devices').first);
    await tester.pumpAndSettle();
    // The saved TV still fits above the actions on a small phone.
    expect(find.text('Den').hitTestable(), findsWidgets);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share anonymous stats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stay tuned'));
    await tester.pumpAndSettle();
    expect(appStats.sharing, isTrue);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turn off'));
    await tester.pumpAndSettle();
    expect(appStats.sharing, isFalse);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('moving a finger on the pad does not repaint the page', (
    tester,
  ) async {
    final page = _CountingPainter();
    await tester.pumpWidget(
      MaterialApp(
        home: CustomPaint(
          painter: page,
          child: Center(child: HorizonPad(onAction: (_) {})),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(HorizonPad)),
    );
    await gesture.moveBy(const Offset(30, 0));
    await tester.pumpAndSettle();
    final before = page.paints;
    for (var i = 0; i < 5; i++) {
      await gesture.moveBy(const Offset(3, 0));
      await tester.pump();
    }
    expect(page.paints, before);
    await gesture.up();
    await tester.pumpAndSettle();
  });
}

class _CountingPainter extends CustomPainter {
  var paints = 0;
  @override
  void paint(Canvas canvas, Size size) => paints++;
  @override
  bool shouldRepaint(_CountingPainter oldDelegate) => false;
}
