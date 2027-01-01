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

/// Comms icon: two overlapping chat bubbles, drawn to match the reference
/// picture. The bubble in front (lower left) has its tail at the bottom left.
/// The bubble behind it (upper right) has its tail at the bottom right and
/// slips behind the front one. One thin line, no fill, so it takes the grey
/// and the blue to purple colouring of the bottom bar like the other icons.
/// Optically scaled so size: 21 in home_screen matches Home/Search/Trade.
class VCommsIcon extends StatelessWidget {
  const VCommsIcon({
    super.key,
    this.size = 24,
    this.color = Colors.white,
    this.badge = false,
    this.filled = false,
  });

  final double size;
  final Color color;
  final bool badge;

  /// Colour fills the inside of both bubbles (used when the tab is open).
  final bool filled;

  @override
  Widget build(BuildContext context) {
    // home_screen passes size: 21; boost optically to ~27px to match siblings
    final box = size < 25 ? size * 1.28 : size;

    final icon = SizedBox(
      width: box,
      height: box,
      child: CustomPaint(
        size: Size.square(box),
        painter: _CommsPainter(color, filled),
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
  _CommsPainter(this.color, [this.filled = false]);
  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;

    // The drawing is laid out on a 0..100 grid, then shrunk a little around
    // the centre so it has the same optical size as Home / Search / Trade.
    // Change k to make the whole icon bigger or smaller.
    const k = 1.0;
    double u(double v) => (50 + (v - 50) * k) / 100 * s;
    final corner = Radius.circular(12 * k / 100 * s);

    // Bubble in front: lower left, pointed tail at the bottom left.
    final front = Path()
      ..moveTo(u(16), u(30))
      ..lineTo(u(47), u(30))
      ..arcToPoint(Offset(u(59), u(42)), radius: corner, clockwise: true)
      ..lineTo(u(59), u(56))
      ..arcToPoint(Offset(u(47), u(68)), radius: corner, clockwise: true)
      ..lineTo(u(34), u(68))
      ..lineTo(u(18), u(79))
      ..lineTo(u(21), u(68))
      ..lineTo(u(16), u(68))
      ..arcToPoint(Offset(u(4), u(56)), radius: corner, clockwise: true)
      ..lineTo(u(4), u(42))
      ..arcToPoint(Offset(u(16), u(30)), radius: corner, clockwise: true)
      ..close();

    // Bubble behind: upper right, pointed tail at the bottom right.
    final back = Path()
      ..moveTo(u(53), u(16))
      ..lineTo(u(84), u(16))
      ..arcToPoint(Offset(u(96), u(28)), radius: corner, clockwise: true)
      ..lineTo(u(96), u(42))
      ..arcToPoint(Offset(u(84), u(54)), radius: corner, clockwise: true)
      ..lineTo(u(81), u(54))
      ..lineTo(u(83), u(65))
      ..lineTo(u(66), u(54))
      ..lineTo(u(53), u(54))
      ..arcToPoint(Offset(u(41), u(42)), radius: corner, clockwise: true)
      ..lineTo(u(41), u(28))
      ..arcToPoint(Offset(u(53), u(16)), radius: corner, clockwise: true)
      ..close();

    // Same line weight as the Search and Trade icons.
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.065
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // The back bubble is cut away wherever the front bubble covers it. No
    // fill is used, so the colour of the bar shows through cleanly.
    final outsideFront = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTWH(-s, -s, s * 3, s * 3))
      ..addPath(front, Offset.zero);

    if (filled) {
      final fill = Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      final gap = Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.13
        ..strokeJoin = StrokeJoin.round;
      canvas.saveLayer(Offset.zero & size, Paint());
      canvas.drawPath(back, fill);
      canvas.drawPath(back, line);
      canvas.drawPath(front, gap);
      canvas.drawPath(front, fill);
      canvas.drawPath(front, line);
      canvas.restore();
      return;
    }

    canvas.save();
    canvas.clipPath(outsideFront);
    canvas.drawPath(back, line);
    canvas.restore();

    canvas.drawPath(front, line);
  }

  @override
  bool shouldRepaint(covariant _CommsPainter old) =>
      old.color != color || old.filled != filled;
}
