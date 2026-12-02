import 'package:farly/app.dart';
import 'package:farly/control/remote_session.dart';
import 'package:farly/discovery/network_context.dart';
import 'package:farly/models/farly_device.dart';
import 'package:farly/screens/support_page.dart';
import 'package:farly/state/support_prompt.dart';
import 'package:farly/storage/device_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<NetworkFingerprint?> _network() async => const NetworkFingerprint(
  key: 'ssid:Test',
  label: 'Test',
  ssidKey: 'ssid:Test',
  subnetKey: 'subnet:192.168.1',
);

const _tv = FarlyDevice(
  id: 'roku@192.168.1.20',
  name: 'Living room',
  kind: DeviceKind.screen,
  brand: DeviceBrand.roku,
  host: '192.168.1.20',
  networkKeys: ['ssid:Test'],
  port: 8060,
);

Widget _app({
  required bool withTv,
  SupportPrompt? prompt,
}) => FarlyApp(
  readNetwork: _network,
  store: MemoryDeviceStore([if (withTv) _tv]),
  scanDevices: () async => const [],
  supportPrompt: prompt,
  sessions: (device, onCredentials) =>
      NotedSession(phase: SessionPhase.ready, detail: 'Connected'),
);

void main() {
  testWidgets('sidebar has Support Farly and it opens the page', (tester) async {
    await tester.pumpWidget(_app(withTv: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('All saved devices').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Support Farly'));
    await tester.pumpAndSettle();
    expect(find.byType(SupportPage), findsOneWidget);
    expect(find.text('Star on GitHub'), findsOneWidget);
    expect(find.text('Tell a friend'), findsOneWidget);
    expect(find.text('Buy me a coffee'), findsNothing); // not a US storefront
  });

  testWidgets('coffee link shows only when the storefront allows it', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SupportPage(coffee: () async => true)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Buy me a coffee'), findsOneWidget);
  });

  group('check-in', () {
    var shown = false;
    late SupportPrompt prompt;

    setUp(() {
      shown = false;
      prompt = SupportPrompt(
        shown: () async => shown,
        markShown: () async => shown = true,
        delay: Duration.zero,
      );
    });

    Future<void> openAndGoBack(WidgetTester tester, Finder open) async {
      await tester.tap(open);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Back to devices'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows once after the first real session', (tester) async {
      await tester.pumpWidget(_app(withTv: true, prompt: prompt));
      await tester.pumpAndSettle();

      await openAndGoBack(tester, find.text('Living room'));
      expect(find.text('Enjoying Farly?'), findsOneWidget);
      expect(shown, isTrue);

      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      await openAndGoBack(tester, find.text('Living room'));
      expect(find.text('Enjoying Farly?'), findsNothing);
    });

    testWidgets('Support Farly in the sheet opens the page', (tester) async {
      await tester.pumpWidget(_app(withTv: true, prompt: prompt));
      await tester.pumpAndSettle();
      await openAndGoBack(tester, find.text('Living room'));

      await tester.tap(find.text('Support Farly'));
      await tester.pumpAndSettle();
      expect(find.byType(SupportPage), findsOneWidget);
    });

    testWidgets('not after the preview pad', (tester) async {
      await tester.pumpWidget(_app(withTv: false, prompt: prompt));
      await tester.pumpAndSettle();

      await openAndGoBack(tester, find.text('Preview the pad'));
      expect(find.text('Enjoying Farly?'), findsNothing);
      expect(shown, isFalse);
    });
  });
}
