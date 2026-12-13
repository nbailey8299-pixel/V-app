import 'package:flutter/material.dart';

/// Comments icon: an empty, round speech bubble with a thick outline and
/// a short pointed tail at the lower right.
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

// The contour follows the supplied right-hand reference: a near-circle  
// with the tail formed as part of the lower-right outline.  
final path = Path()  
  ..moveTo(s * 0.785, s * 0.690)  
  ..quadraticBezierTo(s * 0.755, s * 0.790, s * 0.665, s * 0.835)  
  ..lineTo(s * 0.875, s * 0.925)  
  ..lineTo(s * 0.825, s * 0.735)  
  ..cubicTo(  
    s * 0.900,  
    s * 0.620,  
    s * 0.915,  
    s * 0.470,  
    s * 0.855,  
    s * 0.340,  
  )  
  ..cubicTo(  
    s * 0.775,  
    s * 0.165,  
    s * 0.610,  
    s * 0.085,  
    s * 0.430,  
    s * 0.105,  
  )  
  ..cubicTo(  
    s * 0.205,  
    s * 0.125,  
    s * 0.075,  
    s * 0.305,  
    s * 0.085,  
    s * 0.515,  
  )  
  ..cubicTo(  
    s * 0.095,  
    s * 0.735,  
    s * 0.270,  
    s * 0.900,  
    s * 0.485,  
    s * 0.895,  
  )  
  ..quadraticBezierTo(s * 0.600, s * 0.895, s * 0.665, s * 0.835)  
  ..close();  

final paint = Paint()  
  ..color = color  
  ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke  
  ..strokeWidth = s * 0.105  
  ..strokeCap = StrokeCap.round  
  ..strokeJoin = StrokeJoin.round  
  ..isAntiAlias = true;  

canvas.drawPath(path, paint);

}

@override
bool shouldRepaint(covariant _BubblePainter old) =>
old.color != color || old.filled != filled;
}

/// Comms icon: the original overlapping bubble outlines, with all interior
/// dots removed. The bubble geometry is intentionally unchanged.
class VCommsIcon extends StatelessWidget {
const VCommsIcon({
super.key,
this.size = 24,
this.color = Colors.white,
});

final double size;
final Color color;

@override
Widget build(BuildContext context) {
return CustomPaint(
size: Size.square(size),
painter: _CommsPainter(color),
);
}
}

class _CommsPainter extends CustomPainter {
_CommsPainter(this.color);

final Color color;

@override
void paint(Canvas canvas, Size size) {
final s = size.width;

// Original big bubble outline.  
final big = Path()  
  ..moveTo(Offset(s * 0.180, s * 0.586).dx, Offset(s * 0.180, s * 0.586).dy)  
  ..arcToPoint(  
    Offset(s * 0.332, s * 0.652),  
    radius: Radius.elliptical(s * 0.367, s * 0.296),  
    largeArc: true,  
  )  
  ..lineTo(Offset(s * 0.144, s * 0.730).dx, Offset(s * 0.144, s * 0.730).dy)  
  ..close();  

// Original small bubble outline.  
final small = Path()  
  ..moveTo(Offset(s * 0.720, s * 0.880).dx, Offset(s * 0.720, s * 0.880).dy)  
  ..arcToPoint(  
    Offset(s * 0.814, s * 0.855),  
    radius: Radius.elliptical(s * 0.257, s * 0.199),  
    largeArc: true,  
  )  
  ..lineTo(Offset(s * 0.867, s * 0.930).dx, Offset(s * 0.867, s * 0.930).dy)  
  ..close();  

final line = Paint()  
  ..color = color  
  ..style = PaintingStyle.stroke  
  ..strokeWidth = s * 0.06  
  ..strokeJoin = StrokeJoin.miter  
  ..strokeMiterLimit = 3  
  ..isAntiAlias = true;  

// Keep the original overlap/clipping behaviour.  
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
