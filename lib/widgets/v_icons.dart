import 'package:flutter/material.dart';

/// The comment icon: a wide soft speech bubble with a sharp little tail at
/// the bottom left, drawn from the design reference.
/// [filled] = solid instead of an outline.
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
    final r = Radius.circular(s * 0.279);

    final path = Path()
      ..moveTo(Offset(s * 0.200, s * 0.849).dx, Offset(s * 0.200, s * 0.849).dy)
      ..lineTo(Offset(s * 0.200, s * 0.699).dx, Offset(s * 0.200, s * 0.699).dy)
      ..arcToPoint(Offset(s * 0.070, s * 0.463), radius: r)
      ..lineTo(Offset(s * 0.070, s * 0.430).dx, Offset(s * 0.070, s * 0.430).dy)
      ..arcToPoint(Offset(s * 0.349, s * 0.151), radius: r)
      ..lineTo(Offset(s * 0.651, s * 0.151).dx, Offset(s * 0.651, s * 0.151).dy)
      ..arcToPoint(Offset(s * 0.930, s * 0.430), radius: r)
      ..lineTo(Offset(s * 0.930, s * 0.463).dx, Offset(s * 0.930, s * 0.463).dy)
      ..arcToPoint(Offset(s * 0.651, s * 0.742), radius: r)
      ..lineTo(Offset(s * 0.419, s * 0.742).dx, Offset(s * 0.419, s * 0.742).dy)
      ..close();

    final paint = Paint()
      ..color = color
      ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = s * 0.07
      ..strokeJoin = StrokeJoin.miter
      ..strokeMiterLimit = 3
      ..isAntiAlias = true;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _BubblePainter old) =>
      old.color != color || old.filled != filled;
}

/// The Comms icon: two overlapping speech bubbles with dots (a big one with
/// three dots, a small one with two), drawn from the design reference.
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

    // Big bubble: an oval with a pointed tail at the bottom left.
    final big = Path()
      ..moveTo(Offset(s * 0.180, s * 0.586).dx, Offset(s * 0.180, s * 0.586).dy)
      ..arcToPoint(
        Offset(s * 0.332, s * 0.652),
        radius: Radius.elliptical(s * 0.367, s * 0.296),
        largeArc: true,
      )
      ..lineTo(Offset(s * 0.144, s * 0.730).dx, Offset(s * 0.144, s * 0.730).dy)
      ..close();

    // Small bubble: a smaller oval with a pointed tail at the bottom right.
    final small = Path()
      ..moveTo(Offset(s * 0.720, s * 0.880).dx, Offset(s * 0.720, s * 0.880).dy)
      ..arcToPoint(
        Offset(s * 0.814, s * 0.855),
        radius: Radius.elliptical(s * 0.257, s * 0.199),
        largeArc: true,
      )
      ..lineTo(Offset(s * 0.867, s * 0.930).dx, Offset(s * 0.867, s * 0.930).dy)
      ..close();

    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.06
      ..strokeJoin = StrokeJoin.miter
      ..strokeMiterLimit = 3
      ..isAntiAlias = true;
    final dot = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // The small bubble sits behind the big one, so its outline is hidden
    // wherever the big bubble covers it.
    final outsideBig = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTWH(-s, -s, s * 3, s * 3))
      ..addPath(big, Offset.zero);
    canvas.save();
    canvas.clipPath(outsideBig);
    canvas.drawPath(small, line);
    canvas.restore();

    canvas.drawPath(big, line);

    for (final c in [
      Offset(s * 0.270, s * 0.374),
      Offset(s * 0.427, s * 0.374),
      Offset(s * 0.579, s * 0.374),
    ]) {
      canvas.drawCircle(c, s * 0.045, dot);
    }
    for (final c in [
      Offset(s * 0.673, s * 0.678),
      Offset(s * 0.783, s * 0.678),
    ]) {
      canvas.drawCircle(c, s * 0.035, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _CommsPainter old) => old.color != color;
}
