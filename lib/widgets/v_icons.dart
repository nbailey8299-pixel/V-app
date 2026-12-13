import 'package:flutter/material.dart';

/// Empty round speech bubble with a short integrated lower-right tail.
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

// Round body with a compact pointed tail at the lower right.  
final path = Path()  
  ..moveTo(s * 0.755, s * 0.665)  
  ..cubicTo(  
    s * 0.835, s * 0.555,  
    s * 0.855, s * 0.405,  
    s * 0.795, s * 0.275,  
  )  
  ..cubicTo(  
    s * 0.715, s * 0.105,  
    s * 0.545, s * 0.045,  
    s * 0.375, s * 0.085,  
  )  
  ..cubicTo(  
    s * 0.185, s * 0.125,  
    s * 0.075, s * 0.285,  
    s * 0.085, s * 0.485,  
  )  
  ..cubicTo(  
    s * 0.095, s * 0.705,  
    s * 0.255, s * 0.865,  
    s * 0.465, s * 0.865,  
  )  
  ..cubicTo(  
    s * 0.555, s * 0.865,  
    s * 0.635, s * 0.835,  
    s * 0.695, s * 0.775,  
  )  
  ..lineTo(s * 0.875, s * 0.885)  
  ..lineTo(s * 0.815, s * 0.665)  
  ..quadraticBezierTo(s * 0.785, s * 0.675, s * 0.755, s * 0.665)  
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

/// Original overlapping Comms bubble outlines, with interior dots removed.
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

final big = Path()  
  ..moveTo(s * 0.180, s * 0.586)  
  ..arcToPoint(  
    Offset(s * 0.332, s * 0.652),  
    radius: Radius.elliptical(s * 0.367, s * 0.296),  
    largeArc: true,  
  )  
  ..lineTo(s * 0.144, s * 0.730)  
  ..close();  

final small = Path()  
  ..moveTo(s * 0.720, s * 0.880)  
  ..arcToPoint(  
    Offset(s * 0.814, s * 0.855),  
    radius: Radius.elliptical(s * 0.257, s * 0.199),  
    largeArc: true,  
  )  
  ..lineTo(s * 0.867, s * 0.930)  
  ..close();  

final line = Paint()  
  ..color = color  
  ..style = PaintingStyle.stroke  
  ..strokeWidth = s * 0.06  
  ..strokeJoin = StrokeJoin.miter  
  ..strokeMiterLimit = 3  
  ..isAntiAlias = true;  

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