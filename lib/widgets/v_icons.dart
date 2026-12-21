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

/// Comms icon: crisp overlapping rounded-rect bubbles matching reference sketch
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

  Path _bubblePath({
    required Rect rect,
    required double radius,
    required bool tailLeft,
  }) {
    final w = rect.width;
    final h = rect.height;
    final r = Radius.circular(radius);

    final p = Path();
    if (tailLeft) {
      final tailBaseLeft = rect.left + w * 0.16;
      final tailTip = Offset(rect.left + w * 0.11, rect.bottom + h * 0.24);
      final tailBaseRight = rect.left + w * 0.37;

      p
        ..moveTo(rect.left + radius, rect.top)
        ..lineTo(rect.right - radius, rect.top)
        ..quadraticBezierTo(rect.right, rect.top, rect.right, rect.top + radius)
        ..lineTo(rect.right, rect.bottom - radius)
        ..quadraticBezierTo(
            rect.right, rect.bottom, rect.right - radius, rect.bottom)
        ..lineTo(tailBaseRight, rect.bottom)
        ..lineTo(tailTip.dx, tailTip.dy)
        ..lineTo(tailBaseLeft, rect.bottom)
        ..lineTo(rect.left + radius, rect.bottom)
        ..quadraticBezierTo(
            rect.left, rect.bottom, rect.left, rect.bottom - radius)
        ..lineTo(rect.left, rect.top + radius)
        ..quadraticBezierTo(rect.left, rect.top, rect.left + radius, rect.top)
        ..close();
    } else {
      final tailBaseLeft = rect.right - w * 0.37;
      final tailTip = Offset(rect.right - w * 0.11, rect.bottom + h * 0.24);
      final tailBaseRight = rect.right - w * 0.16;

      p
        ..moveTo(rect.left + radius, rect.top)
        ..lineTo(rect.right - radius, rect.top)
        ..quadraticBezierTo(rect.right, rect.top, rect.right, rect.top + radius)
        ..lineTo(rect.right, rect.bottom - radius)
        ..quadraticBezierTo(
            rect.right, rect.bottom, rect.right - radius, rect.bottom)
        ..lineTo(tailBaseRight, rect.bottom)
        ..lineTo(tailTip.dx, tailTip.dy)
        ..lineTo(tailBaseLeft, rect.bottom)
        ..lineTo(rect.left + radius, rect.bottom)
        ..quadraticBezierTo(
            rect.left, rect.bottom, rect.left, rect.bottom - radius)
        ..lineTo(rect.left, rect.top + radius)
        ..quadraticBezierTo(rect.left, rect.top, rect.left + radius, rect.top)
        ..close();
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.088;

    final backRect = Rect.fromLTRB(s * 0.33, s * 0.14, s * 0.93, s * 0.58);
    final frontRect = Rect.fromLTRB(s * 0.07, s * 0.33, s * 0.62, s * 0.76);
    final radius = s * 0.13;

    final backPath = _bubblePath(rect: backRect, radius: radius, tailLeft: false);
    final frontPath = _bubblePath(rect: frontRect, radius: radius, tailLeft: true);

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // Punch a clean halo around the front bubble so back strokes never collide
    final haloPaint = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 2.25
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final fillClearPaint = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawPath(backPath, strokePaint);
    canvas.drawPath(frontPath, haloPaint);
    canvas.drawPath(frontPath, fillClearPaint);
    canvas.drawPath(frontPath, strokePaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CommsPainter old) => old.color != color;
}
