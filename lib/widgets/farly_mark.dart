import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../state/holidays.dart';
import '../theme/farly_colors.dart';

/// Sun on the horizon with two signal arcs: something far away, answering.
class FarlyMark extends StatelessWidget {
  const FarlyMark({super.key, this.size = 40, this.background = true});

  final double size;
  final bool background;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: ValueListenableBuilder(
        valueListenable: holidays.christmas,
        builder: (context, christmas, _) => CustomPaint(
          painter: FarlyMarkPainter(background: background, hat: christmas),
        ),
      ),
    );
  }
}

class FarlyMarkPainter extends CustomPainter {
  const FarlyMarkPainter({
    this.background = true,
    this.glyph = true,
    this.rounded = true,
    this.inset = 0,
    this.template = false,
    this.hat = false,
  });

  final bool background;
  final bool glyph;
  final bool rounded;

  /// Fraction of the side kept empty around the glyph.
  final double inset;

  /// Black-on-clear glyph for macOS menu-bar template images.
  final bool template;

  /// Santa hat on the sun.
  final bool hat;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final side = size.shortestSide;
    if (background) {
      canvas.save();
      if (rounded) {
        canvas.clipRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(side * 0.225)),
        );
      }
      canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF22504A), Color(0xFF0B110F)],
          ).createShader(rect),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, 0.14),
            radius: 0.5,
            colors: [
              FarlyColors.horizon.withValues(alpha: 0.34),
              FarlyColors.horizon.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
      canvas.restore();
    }
    if (glyph) _paintGlyph(canvas, rect.deflate(side * inset));
  }

  void _paintGlyph(Canvas canvas, Rect area) {
    Offset at(double x, double y) =>
        Offset(area.left + area.width * x, area.top + area.height * y);
    final unit = area.shortestSide;
    const horizonY = 0.58;
    final sunCenter = at(0.5, horizonY);
    final sunRadius = unit * 0.16;
    final ink = template ? const Color(0xFF000000) : null;

    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        area.left - unit,
        area.top - unit,
        area.right + unit,
        sunCenter.dy,
      ),
    );
    canvas.drawCircle(
      sunCenter,
      sunRadius,
      Paint()
        ..color = ink ?? FarlyColors.sunrise
        ..shader = ink != null
            ? null
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [FarlyColors.sunrise, FarlyColors.ember],
              ).createShader(
                Rect.fromCircle(center: sunCenter, radius: sunRadius),
              ),
    );
    canvas.restore();

    for (final (radius, alpha) in [(0.27, 0.92), (0.38, 0.5)]) {
      canvas.drawArc(
        Rect.fromCircle(center: sunCenter, radius: unit * radius),
        math.pi + 0.42,
        math.pi - 0.84,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = unit * 0.045
          ..strokeCap = StrokeCap.round
          ..color = (ink ?? FarlyColors.bone).withValues(alpha: alpha),
      );
    }

    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = unit * 0.036;
    canvas.drawLine(
      at(0.17, horizonY),
      at(0.83, horizonY),
      line..color = ink ?? FarlyColors.bone,
    );
    for (final (y, half, alpha) in [
      (0.67, 0.13, 0.75),
      (0.75, 0.08, 0.5),
      (0.82, 0.035, 0.3),
    ]) {
      canvas.drawLine(
        at(0.5 - half, y),
        at(0.5 + half, y),
        line
          ..color = (ink ?? FarlyColors.horizon).withValues(alpha: alpha),
      );
    }
    if (hat) _paintHat(canvas, at, unit);
  }

  void _paintHat(Canvas canvas, Offset Function(double, double) at, double unit) {
    void curve(Path path, double cx, double cy, double x, double y) {
      final c = at(cx, cy), p = at(x, y);
      path.quadraticBezierTo(c.dx, c.dy, p.dx, p.dy);
    }

    final start = at(0.36, 0.45);
    final cone = Path()..moveTo(start.dx, start.dy);
    curve(cone, 0.4, 0.2, 0.56, 0.2);
    curve(cone, 0.7, 0.2, 0.74, 0.36);
    curve(cone, 0.66, 0.3, 0.61, 0.32);
    curve(cone, 0.63, 0.38, 0.64, 0.45);
    cone.close();
    canvas.drawPath(cone, Paint()..color = const Color(0xFFD5392F));
    final fur = Paint()..color = FarlyColors.bone;
    canvas.drawCircle(at(0.74, 0.37), unit * 0.045, fur);
    canvas.drawLine(
      at(0.35, 0.455),
      at(0.65, 0.455),
      fur
        ..strokeCap = StrokeCap.round
        ..strokeWidth = unit * 0.075,
    );
  }

  @override
  bool shouldRepaint(FarlyMarkPainter oldDelegate) {
    return oldDelegate.background != background ||
        oldDelegate.glyph != glyph ||
        oldDelegate.rounded != rounded ||
        oldDelegate.inset != inset ||
        oldDelegate.template != template ||
        oldDelegate.hat != hat;
  }
}
