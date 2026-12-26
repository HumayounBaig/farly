import 'package:farly/app.dart';
import 'package:farly/state/app_stats.dart';
import 'package:farly/state/holidays.dart';
import 'package:farly/storage/device_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final calls = <(String, Object?)>[];
  var refuse = false;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    calls.clear();
    refuse = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('app.getfarly.farly/store'),
          (call) async {
            if (refuse) throw PlatformException(code: 'icon_failed');
            calls.add((call.method, call.arguments));
            return null;
          },
        );
  });

  tearDown(() {
    holidays
      ..clock = DateTime.now
      ..christmas.value = false
      ..newYear.value = null;
  });

  test('Christmas lasts through December, the greeting shows once', () async {
    final h = Holidays();
    Future<(bool, int?)> on(DateTime day) async {
      h
        ..clock = (() => day)
        ..newYear.value = null;
      await h.refresh();
      return (h.christmas.value, h.newYear.value);
    }

    expect(await on(DateTime(2026, 11, 30, 23)), (false, null));
    expect(await on(DateTime(2026, 12)), (true, null));
    expect(await on(DateTime(2027)), (false, 2027));
    expect(await on(DateTime(2027, 1, 1, 9)), (false, null));
    expect(await on(DateTime(2027, 1, 2)), (false, null));
    expect(await on(DateTime(2028)), (false, 2028));
  });

  testWidgets('the greeting arrives at midnight in an open app', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 31, 23, 59);
    final h = Holidays()..clock = () => now;
    await h.refresh();
    now = DateTime(2027);
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect((h.christmas.value, h.newYear.value), (false, 2027));
  });

  test('the icon goes back in January, retrying if refused', () async {
    final h = Holidays()..clock = () => DateTime(2026, 12, 26);
    await h.refresh();
    expect(await h.claimOffer(), isTrue);
    expect(await h.claimOffer(), isFalse);
    await h.setFestive(true);
    expect(calls, [('wishNewYear', 2027), ('setChristmasIcon', true)]);

    calls.clear();
    h.clock = () => DateTime(2027, 1, 5);
    refuse = true;
    await h.refresh();
    expect(await h.festive(), isTrue);
    refuse = false;
    await h.refresh();
    expect(calls, [('setChristmasIcon', false)]);
    expect(await h.festive(), isFalse);
  });

  Future<void> open(WidgetTester tester) => tester.pumpWidget(
    FarlyApp(
      readNetwork: () async => null,
      store: MemoryDeviceStore([]),
      scanDevices: () async => const [],
    ),
  );

  testWidgets('December offers the hat; Settings can undo it', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    holidays.clock = () => DateTime(2026, 12, 26);
    await holidays.refresh();
    await appStats.load(); // the offer waits for the stats choice
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ho ho yes'));
    await tester.pumpAndSettle();
    expect(calls.last, ('setChristmasIcon', true));

    await tester.tap(find.byTooltip('All saved devices'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await tester.tap(find.text('Holiday cheer'));
    await tester.pumpAndSettle();
    expect(calls.last, ('setChristmasIcon', false));
    expect(calls, contains(('wishNewYear', null)));
  });

  testWidgets('sparkles cover the app until dismissed', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    holidays.newYear.value = 2027;
    await tester.pump();
    expect(find.text('2027'), findsOneWidget);
    await tester.tap(find.text('Press play'));
    await tester.pumpAndSettle();
    expect(find.text('Happy New Year'), findsNothing);
  });
}
