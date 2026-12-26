import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../state/holidays.dart';
import '../theme/farly_colors.dart';

/// Faint snow behind [child] in December; still flakes with reduced motion.
class Snowfall extends StatefulWidget {
  const Snowfall({super.key, required this.child});

  final Widget child;

  @override
  State<Snowfall> createState() => _SnowfallState();
}

class _SnowfallState extends State<Snowfall>
    with SingleTickerProviderStateMixin {
  late final _fall = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 40),
  );

  @override
  void initState() {
    super.initState();
    holidays.christmas.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  void _sync() {
    if (holidays.christmas.value && !MediaQuery.disableAnimationsOf(context)) {
      if (!_fall.isAnimating) _fall.repeat();
    } else {
      _fall.stop();
    }
    setState(() {});
  }

  @override
  void dispose() {
    holidays.christmas.removeListener(_sync);
    _fall.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: holidays.christmas.value ? _SnowPainter(_fall) : null,
          ),
        ),
        RepaintBoundary(child: widget.child),
      ],
    );
  }
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.fall) : super(repaint: fall);

  final Animation<double> fall;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(24);
    final paint = Paint();
    for (var i = 0; i < 36; i++) {
      final x = random.nextDouble();
      final start = random.nextDouble();
      // Whole laps and sways per cycle, so the loop has no visible seam.
      final laps = 1 + random.nextInt(3);
      final y = (start + fall.value * laps) % 1;
      final sway = math.sin((fall.value * laps * 2 + start) * 2 * math.pi) * 8;
      canvas.drawCircle(
        Offset(x * size.width + sway, y * (size.height + 8) - 4),
        0.8 + laps * 0.5,
        paint
          ..color = FarlyColors.bone.withValues(
            alpha: 0.12 + random.nextDouble() * 0.2,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_SnowPainter oldDelegate) => false;
}
