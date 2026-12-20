import 'dart:typed_data';
import 'dart:ui' as ui;

/// Returns width / height of the image bytes.
Future<double> vImageRatio(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final ratio = frame.image.width / frame.image.height;
  frame.image.dispose();
  return ratio;
}

/// Center-crops the image bytes to [targetRatio] and returns PNG bytes.
Future<Uint8List> vCropCenter(Uint8List bytes, double targetRatio) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final img = frame.image;
  final w = img.width.toDouble();
  final h = img.height.toDouble();
  final srcRatio = w / h;

  double cw, ch;
  if (srcRatio > targetRatio) {
    ch = h;
    cw = h * targetRatio;
  } else {
    cw = w;
    ch = w / targetRatio;
  }

  final src = ui.Rect.fromLTWH((w - cw) / 2, (h - ch) / 2, cw, ch);
  final dst = ui.Rect.fromLTWH(0, 0, cw, ch);

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawImageRect(img, src, dst, ui.Paint()..isAntiAlias = true);

  final pic = recorder.endRecording();
  final out = await pic.toImage(cw.round(), ch.round());
  final data = await out.toByteData(format: ui.ImageByteFormat.png);

  img.dispose();
  out.dispose();
  pic.dispose();
  return data!.buffer.asUint8List();
}