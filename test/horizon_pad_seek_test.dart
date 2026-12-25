import 'package:farly/widgets/horizon_pad.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('seek starts slow and speeds up every second', () {
    final first = seekStep(0);
    expect(first.intervalMs, closeTo(455, 1));
    expect(first.burst, 1);
    double rate(int s) {
      final step = seekStep(s * 1000);
      return step.burst * 1000 / step.intervalMs;
    }

    for (var s = 1; s <= 8; s++) {
      expect(rate(s), greaterThan(rate(s - 1)), reason: 'second $s');
    }
  });

  test('seek burst is capped', () {
    for (var s = 0; s < 60; s++) {
      expect(seekStep(s * 1000).burst, lessThanOrEqualTo(12));
    }
  });
}
