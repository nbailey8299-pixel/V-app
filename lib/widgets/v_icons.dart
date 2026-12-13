import 'dart:math' as math;

import 'package:flutter/material.dart';

double _rad(double deg) => deg * math.pi / 180;

/// Comment icon: a thin round speech bubble (a circle) with a small pointed
/// tail at the lower right. Copied from the design reference: one thin
/// line, no thick ink.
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
    final c = Offset(0.5 * s, 0.47 * s);
    final r = 0.40 * s;
    final rect = Rect.fromCircle(center: c, radius: r);

    // The numbers below were fitted to the reference picture, pixel by
    // pixel. The circle is open between about 37 and 63 degrees (lower
    // right). The tail goes out from the 37 degree end to a point, then back
    // to the 63 degree end.
    const gapStart = 62.74;
    const sweep = 334.03;
    final start = Offset(
      c.dx + r * math.cos(_rad(gapStart)),
      c.dy + r * math.sin(_rad(gapStart)),
    );
    final tip = Offset(c.dx + 0.8875 * r, c.dy + 1.0052 * r);

    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..arcTo(rect, _rad(gapStart), _rad(sweep), false)
      ..lineTo(tip.dx, tip.dy)
      ..close();

    final paint = Paint()
      ..color = color
      ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = s * 0.0545
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _BubblePainter old) =>
      old.color != color || old.filled != filled;
}

/// Original overlapping Comms bubble outlines, with interior dots removed.
class VCommsIcon extends StatelessWidget {
  const VCommsIcon({
    super.key,
    this.size = 24,
    this.color = Colors.white,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _CommsPainter(color),
    );
  }
}

class _CommsPainter extends CustomPainter {
  _CommsPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;

    final big = Path()
      ..moveTo(s * 0.180, s * 0.586)
      ..arcToPoint(
        Offset(s * 0.332, s * 0.652),
        radius: Radius.elliptical(s * 0.367, s * 0.296),
        largeArc: true,
      )
      ..lineTo(s * 0.144, s * 0.730)
      ..close();

    final small = Path()
      ..moveTo(s * 0.720, s * 0.880)
      ..arcToPoint(
        Offset(s * 0.814, s * 0.855),
        radius: Radius.elliptical(s * 0.257, s * 0.199),
        largeArc: true,
      )
      ..lineTo(s * 0.867, s * 0.930)
      ..close();

    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.06
      ..strokeJoin = StrokeJoin.miter
      ..strokeMiterLimit = 3
      ..isAntiAlias = true;

    final outsideBig = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTWH(-s, -s, s * 3, s * 3))
      ..addPath(big, Offset.zero);

    canvas.save();
    canvas.clipPath(outsideBig);
    canvas.drawPath(small, line);
    canvas.restore();

    canvas.drawPath(big, line);
  }

  @override
  bool shouldRepaint(covariant _CommsPainter old) => old.color != color;
}
