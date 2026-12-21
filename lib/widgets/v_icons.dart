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

/// Comms icon (#3): two overlapping rounded bubbles with tails
/// Matches the top-right 3rd icon, sized to match Home/Search/Trade in nav bar.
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
    // Optical boost so size:21 from home_screen still looks ~26px like siblings
    final box = size * 1.24;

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
              border: Border.all(color: Colors.black, width: 1.3),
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
    double inflate = 0,
  }) {
    final g = inflate;
    final r = Rect.fromLTRB(
      rect.left - g,
      rect.top - g,
      rect.right + g,
      rect.bottom + g,
    );
    final rr = Radius.circular(radius + g);
    final body = Path()..addRRect(RRect.fromRectAndRadius(r, rr));

    final w = r.width;
    final h = r.height;
    final tail = Path();

    if (tailLeft) {
      // Bottom-left tail
      final pEdge = Offset(r.left + w * 0.06, r.top + h * 0.58);
      final pBottom = Offset(r.left + w * 0.38, r.bottom - h * 0.03);
      final tip = Offset(
        r.left + w * 0.01 - g * 0.6,
        r.bottom + h * 0.24 + g * 0.6,
      );

      tail
        ..moveTo(pEdge.dx, pEdge.dy)
        ..quadraticBezierTo(
          pEdge.dx - w * 0.03,
          pEdge.dy + (tip.dy - pEdge.dy) * 0.55,
          tip.dx,
          tip.dy,
        )
        ..quadraticBezierTo(
          pBottom.dx - w * 0.12,
          pBottom.dy + h * 0.04,
          pBottom.dx,
          pBottom.dy,
        )
        ..close();
    } else {
      // Bottom-right tail
      final pEdge = Offset(r.right - w * 0.06, r.top + h * 0.58);
      final pBottom = Offset(r.right - w * 0.38, r.bottom - h * 0.03);
      final tip = Offset(
        r.right - w * 0.01 + g * 0.6,
        r.bottom + h * 0.24 + g * 0.6,
      );

      tail
        ..moveTo(pEdge.dx, pEdge.dy)
        ..quadraticBezierTo(
          pEdge.dx + w * 0.03,
          pEdge.dy + (tip.dy - pEdge.dy) * 0.55,
          tip.dx,
          tip.dy,
        )
        ..quadraticBezierTo(
          pBottom.dx + w * 0.12,
          pBottom.dy + h * 0.04,
          pBottom.dx,
          pBottom.dy,
        )
        ..close();
    }

    return Path.combine(PathOperation.union, body, tail);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.088;
    final gapInflate = stroke * 1.35;

    // Back bubble: upper-right
    final backRect = Rect.fromLTRB(
      s * 0.41,
      s * 0.06,
      s * 0.95,
      s * 0.55,
    );

    // Front bubble: lower-left
    final frontRect = Rect.fromLTRB(
      s * 0.05,
      s * 0.37,
      s * 0.59,
      s * 0.86,
    );

    final front = _bubblePath(
      rect: frontRect,
      radius: s * 0.135,
      tailLeft: true,
    );

    final back = _bubblePath(
      rect: backRect,
      radius: s * 0.135,
      tailLeft: false,
    );

    final frontCut = _bubblePath(
      rect: frontRect,
      radius: s * 0.135,
      tailLeft: true,
      inflate: gapInflate,
    );

    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // Draw back bubble with clean cutout around front bubble
    canvas.save();
    final screenRect = Path()
      ..addRect(Rect.fromLTWH(-s, -s, s * 3, s * 3));
    final clip = Path.combine(PathOperation.difference, screenRect, frontCut);
    canvas.clipPath(clip);
    canvas.drawPath(back, line);
    canvas.restore();

    // Draw front bubble on top
    canvas.drawPath(front, line);
  }

  @override
  bool shouldRepaint(covariant _CommsPainter old) => old.color != color;
}