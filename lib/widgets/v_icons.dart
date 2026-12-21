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

/// Comms icon: matches the top-left reference icon
/// (single smooth bubble with curved bottom-left tail).
/// Optically scaled to align with Home (27), Search (27), Trade (25) in nav bar.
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
    final visual = size < 25 ? size * 1.28 : size;

    final icon = SizedBox(
      width: visual,
      height: visual,
      child: CustomPaint(
        size: Size.square(visual),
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

    // Uniform stroke weight matching home/search/store painters (~0.068–0.075)
    final stroke = s * 0.072;

    // Single smooth bubble with curved bottom-left tail
    final path = Path()
      // Start top center
      ..moveTo(s * 0.50, s * 0.12)
      // Top-right to right side
      ..cubicTo(
        s * 0.78,
        s * 0.12,
        s * 0.93,
        s * 0.26,
        s * 0.93,
        s * 0.44,
      )
      // Right side to bottom-right/bottom
      ..cubicTo(
        s * 0.93,
        s * 0.61,
        s * 0.77,
        s * 0.72,
        s * 0.54,
        s * 0.72,
      )
      // Bottom curve to tail tip (down-left)
      ..cubicTo(
        s * 0.44,
        s * 0.72,
        s * 0.33,
        s * 0.77,
        s * 0.23,
        s * 0.87,
      )
      // Tail tip curve back up to bubble bottom-left
      ..cubicTo(
        s * 0.25,
        s * 0.80,
        s * 0.21,
        s * 0.76,
        s * 0.16,
        s * 0.71,
      )
      // Bottom-left to left side
      ..cubicTo(
        s * 0.10,
        s * 0.64,
        s * 0.07,
        s * 0.55,
        s * 0.07,
        s * 0.44,
      )
      // Left side to top center
      ..cubicTo(
        s * 0.07,
        s * 0.26,
        s * 0.23,
        s * 0.12,
        s * 0.50,
        s * 0.12,
      )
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