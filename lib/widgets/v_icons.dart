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

/// Comms icon (#3): two overlapping round bubbles, smooth curves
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
    final stroke = s * 0.062;

    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // Back bubble (top-right)
    final backRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.36, s * 0.14, s * 0.48, s * 0.38),
      Radius.circular(s * 0.16),
    );
    final back = Path()..addRRect(backRect);
    // smooth tail bottom-right of back bubble
    final backTail = Path()
      ..moveTo(s * 0.75, s * 0.50)
      ..quadraticBezierTo(s * 0.80, s * 0.56, s * 0.86, s * 0.62)
      ..quadraticBezierTo(s * 0.76, s * 0.58, s * 0.70, s * 0.52)
      ..close();
    back.addPath(backTail, Offset.zero);

    // Front bubble (bottom-left)
    final frontRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.14, s * 0.36, s * 0.52, s * 0.42),
      Radius.circular(s * 0.17),
    );
    final front = Path()..addRRect(frontRect);
    // smooth tail bottom-left of front bubble
    final frontTail = Path()
      ..moveTo(s * 0.26, s * 0.76)
      ..quadraticBezierTo(s * 0.20, s * 0.82, s * 0.13, s * 0.90)
      ..quadraticBezierTo(s * 0.24, s * 0.85, s * 0.34, s * 0.78)
      ..close();
    front.addPath(frontTail, Offset.zero);

    // Expand front slightly to cut a gap into back bubble so they look separate
    final frontCut = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            s * 0.14 - stroke * 0.8,
            s * 0.36 - stroke * 0.8,
            s * 0.52 + stroke * 1.6,
            s * 0.42 + stroke * 1.6,
          ),
          Radius.circular(s * 0.17 + stroke * 0.8),
        ),
      );

    final backVisible = Path.combine(
      PathOperation.difference,
      back,
      frontCut,
    );

    canvas.drawPath(backVisible, line);
    canvas.drawPath(front, line);
  }

  @override
  bool shouldRepaint(covariant _CommsPainter old) => old.color != color;
}