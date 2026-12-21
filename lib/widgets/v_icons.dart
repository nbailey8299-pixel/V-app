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

/// Comms icon: exact top-right 3rd icon — two overlapping rounded-square bubbles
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

  Path _bubble({
    required Rect rect,
    required double radius,
    required bool tailLeft,
  }) {
    final w = rect.width;
    final h = rect.height;
    final body = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));

    final tail = Path();
    if (tailLeft) {
      // Bottom-left sharp-ish tail
      final p1 = Offset(rect.left + w * 0.06, rect.bottom - h * 0.08);
      final p2 = Offset(rect.left + w * 0.28, rect.bottom - h * 0.02);
      final tip = Offset(rect.left - w * 0.02, rect.bottom + h * 0.20);
      tail
        ..moveTo(p1.dx, p1.dy)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close();
    } else {
      // Bottom-right sharp-ish tail
      final p1 = Offset(rect.right - w * 0.06, rect.bottom - h * 0.08);
      final p2 = Offset(rect.right - w * 0.28, rect.bottom - h * 0.02);
      final tip = Offset(rect.right + w * 0.02, rect.bottom + h * 0.20);
      tail
        ..moveTo(p1.dx, p1.dy)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close();
    }
    return Path.combine(PathOperation.union, body, tail);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.078;

    final frontRect = Rect.fromLTRB(
      s * 0.07,
      s * 0.36,
      s * 0.57,
      s * 0.76,
    );
    final backRect = Rect.fromLTRB(
      s * 0.43,
      s * 0.15,
      s * 0.93,
      s * 0.55,
    );

    final front = _bubble(
      rect: frontRect,
      radius: s * 0.095,
      tailLeft: true,
    );

    final back = _bubble(
      rect: backRect,
      radius: s * 0.095,
      tailLeft: false,
    );

    // Inflated front cutout for clean gap between bubbles
    final gap = stroke * 1.35;
    final frontCut = _bubble(
      rect: Rect.fromLTRB(
        frontRect.left - gap,
        frontRect.top - gap,
        frontRect.right + gap,
        frontRect.bottom + gap,
      ),
      radius: s * 0.095 + gap,
      tailLeft: true,
    );

    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // Back bubble minus front cutout
    canvas.save();
    final all = Path()..addRect(Rect.fromLTWH(-s, -s, s * 3, s * 3));
    canvas.clipPath(Path.combine(PathOperation.difference, all, frontCut));
    canvas.drawPath(back, line);
    canvas.restore();

    // Front bubble on top
    canvas.drawPath(front, line);
  }

  @override
  bool shouldRepaint(covariant _CommsPainter old) => old.color != color;
}