import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../state/holidays.dart';
import '../theme/farly_colors.dart';
import 'farly_press.dart';

/// Covers every page with a New Year greeting while one is due.
class NewYearSparkles extends StatelessWidget {
  const NewYearSparkles({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int?>(
      valueListenable: holidays.newYear,
      child: child,
      builder: (context, year, child) => Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(excluding: year != null, child: child),
          if (year != null) _Greeting(year: year),
        ],
      ),
    );
  }
}

class _Greeting extends StatefulWidget {
  const _Greeting({required this.year});

  final int year;

  @override
  State<_Greeting> createState() => _GreetingState();
}

class _GreetingState extends State<_Greeting>
    with SingleTickerProviderStateMixin {
  late final _twinkle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _twinkle.stop();
    } else if (!_twinkle.isAnimating) {
      _twinkle.repeat();
    }
  }

  @override
  void dispose() {
    _twinkle.dispose();
    super.dispose();
  }

  void _close() => holidays.newYear.value = null;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: FarlyColors.night.withValues(alpha: 0.94),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true, // the button says it
        onTap: _close,
        child: CustomPaint(
          painter: _SparklePainter(_twinkle),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Happy New Year',
                      textAlign: TextAlign.center,
                      style: text.displaySmall,
                    ),
                    Text(
                      '${widget.year}',
                      style: text.displaySmall?.copyWith(
                        fontSize: 72,
                        color: FarlyColors.horizon,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'May your remote never hide between the cushions.',
                      textAlign: TextAlign.center,
                      style: text.bodyMedium,
                    ),
                    const SizedBox(height: 28),
                    FarlyPress(
                      label: 'Press play',
                      filled: true,
                      onPressed: _close,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.twinkle) : super(repaint: twinkle);

  final Animation<double> twinkle;

  static const _colors = [
    FarlyColors.sunrise,
    FarlyColors.horizon,
    FarlyColors.bone,
    FarlyColors.leaf,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(31);
    final paint = Paint();
    for (var i = 0; i < 70; i++) {
      final at = Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      );
      final phase = random.nextDouble();
      final speed = 1 + random.nextInt(3);
      final glow =
          0.5 + 0.5 * math.sin((twinkle.value * speed + phase) * 2 * math.pi);
      final r = (3 + random.nextDouble() * 8) * (0.4 + 0.6 * glow);
      // Four-point star: the sides curve in to the centre.
      final star = Path()
        ..moveTo(at.dx, at.dy - r)
        ..quadraticBezierTo(at.dx, at.dy, at.dx + r, at.dy)
        ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy + r)
        ..quadraticBezierTo(at.dx, at.dy, at.dx - r, at.dy)
        ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy - r);
      canvas.drawPath(
        star,
        paint
          ..color = _colors[i % _colors.length].withValues(
            alpha: 0.15 + 0.75 * glow,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_SparklePainter oldDelegate) => false;
}
