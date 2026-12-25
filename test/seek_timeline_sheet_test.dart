import 'package:farly/models/remote_action.dart';
import 'package:farly/widgets/seek_timeline_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(
    WidgetTester tester,
    Future<({Duration position, Duration duration})?> Function() playback,
    Future<void> Function(RemoteAction, int) onSeek,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSeekTimelineSheet(
              context: context,
              playback: playback,
              onSeek: onSeek,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('known position: slider to target then Jump seeks right', (
    tester,
  ) async {
    RemoteAction? dir;
    int? count;
    await open(
      tester,
      () async => (
        position: const Duration(seconds: 100),
        duration: const Duration(seconds: 1000),
      ),
      (d, c) async {
        dir = d;
        count = c;
      },
    );
    // Slider spans 0..1000; drag the thumb from 100 to the far end (1000).
    await tester.drag(find.byType(Slider), const Offset(2000, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jump'));
    await tester.pumpAndSettle();
    expect(dir, RemoteAction.right);
    expect(count, 90); // 900s / 10s
  });

  testWidgets('unknown position shows the relative note', (tester) async {
    await open(tester, () async => null, (_, _) async {});
    expect(find.textContaining('doesn’t report'), findsOneWidget);
    expect(find.text('+0:00'), findsOneWidget);
  });
}
