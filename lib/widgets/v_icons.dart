import 'dart:math' as math;

import 'package:flutter/material.dart';

double _rad(double deg) => deg * math.pi / 180;

/// UNTOUCHED comment bubble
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

/// Comms icon: Center icon (Row 2, Col 2)
/// Clean rounded-square bubble with short crisp bottom-left tail.
/// Optically scaled so size: 21 in home_screen matches Home/Search/Trade.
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
    // home_screen passes size: 21; boost optically to ~27px to match siblings
    final box = size < 25 ? size * 1.28 : size;

    final icon = SizedBox(
      width: box,
      height: box,
      child: CustomPaint(
        size: Size.square(box),
        painter: _CommsPainter(color),
      ),
    );

    if (!badge) return icon;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        Positioned(
          right: -1,
          top: 0,
          child: Container(
            width: 7.5,
            height: 7.5,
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

    // Stroke weight matching Home / Search / Trade (~0.070 * s)
    final stroke = s * 0.070;

    // Normalized 0..100 coordinates mapped to canvas
    double u(double v) => v / 100.0 * s;

    // Rounded-square bubble body + short crisp bottom-left tail (Center icon)
    final path = Path()
      // Top-left corner end -> top edge
      ..moveTo(u(27), u(12))
      ..lineTo(u(73), u(12))
      // Top-right corner
      ..quadraticBezierTo(u(88), u(12), u(88), u(27))
      // Right edge
      ..lineTo(u(88), u(54))
      // Bottom-right corner
      ..quadraticBezierTo(u(88), u(69), u(73), u(69))
      // Bottom edge to tail base
      ..lineTo(u(40), u(69))
      // Down-left to sharp tail tip
      ..lineTo(u(7), u(89))
      // Back up to left edge
      ..lineTo(u(12), u(51))
      // Left edge up
      ..lineTo(u(12), u(27))
      // Top-left corner
      ..quadraticBezierTo(u(12), u(12), u(27), u(12))
      ..close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CommsPainter old) => old.color != color;
}