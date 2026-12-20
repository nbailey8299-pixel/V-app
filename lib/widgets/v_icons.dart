import 'dart:math' as math;

import 'package:flutter/material.dart';

double _rad(double deg) => deg * math.pi / 180;

/// UNTOUCHED comment bubble (#1)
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

/// Comms icon (#3): two clean overlapping rounded bubbles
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
    final stroke = s * 0.072;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    // Back bubble (top-right)
    final back = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.34, s * 0.14, s * 0.50, s * 0.40),
      Radius.circular(s * 0.13),
    );
    canvas.drawRRect(back, paint);

    // Front bubble (bottom-left) - clip back bubble behind it
    final front = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.14, s * 0.34, s * 0.54, s * 0.42),
      Radius.circular(s * 0.14),
    );

    // Fill front with background to hide overlap line behind
    canvas.drawRRect(
      front,
      Paint()..color = const Color(0xFF0F1014),
    );
    canvas.drawRRect(front, paint);

    // Small tail on front bubble (bottom-left)
    final tail = Path()
      ..moveTo(s * 0.22, s * 0.72)
      ..lineTo(s * 0.16, s * 0.84)
      ..lineTo(s * 0.32, s * 0.75);
    canvas.drawPath(tail, paint);

    // Small tail on back bubble (bottom-right)
    final tail2 = Path()
      ..moveTo(s * 0.76, s * 0.51)
      ..lineTo(s * 0.85, s * 0.60)
      ..lineTo(s * 0.72, s * 0.56);
    canvas.drawPath(tail2, paint);
  }

  @override
  bool shouldRepaint(covariant _CommsPainter old) => old.color != color;
}