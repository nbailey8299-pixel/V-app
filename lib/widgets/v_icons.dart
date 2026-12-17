import 'dart:math' as math;

import 'package:flutter/material.dart';

double _rad(double deg) => deg * math.pi / 180;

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

/// Polished overlapping Comms bubbles + optional tiny unread badge.
class VCommsIcon extends StatelessWidget {
  const VCommsIcon({
    super.key,
    this.size = 24,
    this.color = Colors.white,
    this.badge = false,
  });

  final double size;
  final Color color;
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final icon = CustomPaint(
      size: Size.square(size),
      painter: _CommsPainter(color),
    );

    if (!badge) return icon;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        Positioned(
          right: -2,
          top: -1,
          child: Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: const Color(0xFFFF3B4F),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.black, width: 1.2),
            ),
          ),
        ),
      ],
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
      ..moveTo(s * 0.18, s * 0.58)
      ..arcToPoint(
        Offset(s * 0.33, s * 0.65),
        radius: Radius.elliptical(s * 0.36, s * 0.29),
        largeArc: true,
      )
      ..lineTo(s * 0.14, s * 0.72)
      ..close();

    final small = Path()
      ..moveTo(s * 0.72, s * 0.88)
      ..arcToPoint(
        Offset(s * 0.81, s * 0.85),
        radius: Radius.elliptical(s * 0.25, s * 0.20),
        largeArc: true,
      )
      ..lineTo(s * 0.87, s * 0.93)
      ..close();

    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.062
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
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