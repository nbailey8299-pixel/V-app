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
/// Clean rounded-square bubble with short bottom-left tail.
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

    // Stroke weight matching Home / Search / Trade (~0.072 * s)
    final stroke = s * 0.072;

    // Normalized 0..100 coordinates mapped to canvas
    double u(double v) => v / 100.0 * s;

    // Rounded-square bubble body
    final bodyRect = Rect.fromLTRB(u(10), u(16), u(90), u(74));
    final body = Path()
      ..addRRect(
        RRect.fromRectAndRadius(bodyRect, Radius.circular(u(17))),
      );

    // Short crisp bottom-left tail (matches center icon)
    final tail = Path()
      ..moveTo(u(10), u(58))
      ..lineTo(u(7), u(92))
      ..lineTo(u(38), u(74))
      ..close();

    // Union so there is no internal seam line when stroked
    final bubble = Path.combine(PathOperation.union, body, tail);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    canvas.drawPath(bubble, paint);
  }

  @override
  bool shouldRepaint(covariant _CommsPainter old) => old.color != color;
}