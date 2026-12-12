import 'package:flutter/material.dart';

/// Builds one speech bubble: a wide, soft rounded body plus a small pointed
/// tail. The tail is merged into the body so only one clean outline is drawn.
Path _bubblePath(Rect body, double radius, Offset a, Offset tip, Offset c) {
  final b = Path()
    ..addRRect(RRect.fromRectAndRadius(body, Radius.circular(radius)));
  final t = Path()
    ..moveTo(a.dx, a.dy)
    ..lineTo(tip.dx, tip.dy)
    ..lineTo(c.dx, c.dy)
    ..close();
  return Path.combine(PathOperation.union, b, t);
}

/// The comment icon: a wide round speech bubble with a small tail at the
/// bottom left, like the design reference.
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
    final path = _bubblePath(
      Rect.fromLTRB(s * 0.10, s * 0.16, s * 0.90, s * 0.70),
      s * 0.27,
      Offset(s * 0.20, s * 0.60),
      Offset(s * 0.14, s * 0.88),
      Offset(s * 0.42, s * 0.64),
    );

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

/// The Comms icon: two overlapping speech bubbles with dots, a big one with
/// three dots and a small one with two, like the design reference.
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

    final big = _bubblePath(
      Rect.fromLTRB(s * 0.06, s * 0.08, s * 0.70, s * 0.56),
      s * 0.24,
      Offset(s * 0.14, s * 0.46),
      Offset(s * 0.09, s * 0.76),
      Offset(s * 0.36, s * 0.52),
    );
    final small = _bubblePath(
      Rect.fromLTRB(s * 0.46, s * 0.42, s * 0.94, s * 0.78),
      s * 0.18,
      Offset(s * 0.84, s * 0.70),
      Offset(s * 0.88, s * 0.92),
      Offset(s * 0.64, s * 0.72),
    );

    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.075
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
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

    final r = s * 0.04;
    for (final x in [0.25, 0.38, 0.51]) {
      canvas.drawCircle(Offset(s * x, s * 0.32), r, dot);
    }
    for (final x in [0.64, 0.77]) {
      canvas.drawCircle(Offset(s * x, s * 0.60), r, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _CommsPainter old) => old.color != color;
}
