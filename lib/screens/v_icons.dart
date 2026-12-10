import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A round speech bubble with a small tail at the bottom left, like the
/// comment icon in the design reference. Drawn by hand because the built-in
/// Material bubbles are boxy.
/// [filled] = solid (used for the selected Comms tab).
class VBubbleIcon extends StatelessWidget {
  const VBubbleIcon({
    super.key,
    this.size = 27,
    this.color = Colors.white,
    this.filled = false,
  });

  final double size;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BubblePainter(color, filled),
    );
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter(this.color, this.filled);

  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final r = s * 0.39;
    final c = Offset(s / 2, s / 2);
    final rect = Rect.fromCircle(center: c, radius: r);

    double rad(double deg) => deg * math.pi / 180;

    // where the tail joins the circle (left side, a little below the middle)
    final start = Offset(
      c.dx + r * math.cos(rad(172)),
      c.dy + r * math.sin(rad(172)),
    );
    final tip = Offset(s * 0.1, s * 0.9);

    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..arcTo(rect, rad(172), rad(308), false)
      ..lineTo(tip.dx, tip.dy)
      ..close();

    final paint = Paint()
      ..color = color
      ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = s * 0.085
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _BubblePainter old) =>
      old.color != color || old.filled != filled;
}
