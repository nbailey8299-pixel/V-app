import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:video_player/video_player.dart';

import 'v_media_fast.dart';

const _kBlack = Color(0xFF000000);
const _kPanel = Color(0xFF121215);
const _kBorder = Color(0xFF26262B);
const _kGrey = Color(0xFF8A8A8A);

/// Returns width / height of the image bytes.
Future<double> vImageRatio(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final ratio = frame.image.width / frame.image.height;
  frame.image.dispose();
  codec.dispose();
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
  codec.dispose();
  return data!.buffer.asUint8List();
}

class VEditedMedia {
  const VEditedMedia({
    required this.path,
    required this.isVideo,
    this.bytes,
    this.text = '',
    this.trimStartMs = 0,
    this.trimEndMs = 0,
  });

  final String path;
  final bool isVideo;
  final Uint8List? bytes;
  final String text;
  final int trimStartMs;
  final int trimEndMs;
}

/// Opens the monochrome pre-send editor (photo crop/draw/text or video trim/text).
Future<VEditedMedia?> openVMediaEditor(
  BuildContext context, {
  required File file,
  required bool isVideo,
  bool stickerMode = false,
}) {
  return Navigator.of(context).push<VEditedMedia>(
    MaterialPageRoute(
      builder: (_) => VMediaEditorScreen(
        file: file,
        isVideo: isVideo,
        stickerMode: stickerMode,
      ),
    ),
  );
}

class VMediaEditorScreen extends StatefulWidget {
  const VMediaEditorScreen({
    super.key,
    required this.file,
    required this.isVideo,
    this.stickerMode = false,
  });

  final File file;
  final bool isVideo;
  final bool stickerMode;

  @override
  State<VMediaEditorScreen> createState() => _VMediaEditorScreenState();
}

class _VMediaEditorScreenState extends State<VMediaEditorScreen> {
  final _previewKey = GlobalKey();
  final _transform = TransformationController();
  final _textCtrl = TextEditingController();

  String _tool = 'view'; // view | draw | text
  final List<List<Offset>> _strokes = [];
  List<Offset> _current = [];
  Alignment _textAlign = Alignment.bottomCenter;
  bool _saving = false;

  VideoPlayerController? _video;
  bool _videoReady = false;
  bool _playing = false;
  bool _soundOn = false;
  double _totalMs = 1000;
  double _trimStart = 0;
  double _trimEnd = 1000;
  double _posMs = 0;

  @override
  void initState() {
    super.initState();
    if (widget.isVideo) _initVideo();
  }

  Future<void> _initVideo() async {
    try {
      final c = VideoPlayerController.file(widget.file);
      _video = c;
      await c.initialize();
      final ms = c.value.duration.inMilliseconds.toDouble();
      _totalMs = ms < 1000 ? 1000 : ms;
      _trimEnd = _totalMs;
      await c.setVolume(_soundOn ? 1.0 : 0.0);
      await c.setLooping(false);
      c.addListener(_onVideoTick);
      await c.play();
      if (mounted) {
        setState(() {
          _videoReady = true;
          _playing = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _videoReady = false);
    }
  }

  void _onVideoTick() {
    if (!mounted) return;
    final c = _video;
    if (c == null) return;
    final ms = c.value.position.inMilliseconds.toDouble();
    setState(() => _posMs = ms);
    if (_trimEnd > _trimStart && ms >= _trimEnd) {
      c.seekTo(Duration(milliseconds: _trimStart.round()));
      if (!c.value.isPlaying) c.play();
    } else if (ms < _trimStart - 120) {
      c.seekTo(Duration(milliseconds: _trimStart.round()));
    }
  }

  @override
  void dispose() {
    _video?.removeListener(_onVideoTick);
    _video?.dispose();
    _transform.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    final c = _video;
    if (c == null || !_videoReady) return;
    if (c.value.isPlaying) {
      await c.pause();
      if (mounted) setState(() => _playing = false);
    } else {
      await c.seekTo(Duration(milliseconds: _trimStart.round()));
      await c.play();
      if (mounted) setState(() => _playing = true);
    }
  }

  Future<void> _toggleSound() async {
    setState(() => _soundOn = !_soundOn);
    try {
      await _video?.setVolume(_soundOn ? 1.0 : 0.0);
    } catch (_) {}
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final text = _textCtrl.text.trim();
      if (widget.isVideo) {
        if (mounted) {
          Navigator.of(context).pop(VEditedMedia(
            path: widget.file.path,
            isVideo: true,
            text: text,
            trimStartMs: _trimStart.round(),
            trimEndMs: _trimEnd.round(),
          ));
        }
        return;
      }

      // Render photo with crop/zoom + draw + text
      await Future.delayed(const Duration(milliseconds: 30));
      final boundary = _previewKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        setState(() => _saving = false);
        return;
      }
      final image = await boundary.toImage(pixelRatio: 2.4);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      var bytes = data?.buffer.asUint8List();
      if (bytes == null || bytes.isEmpty) {
        setState(() => _saving = false);
        return;
      }
      if (bytes.length > 900 * 1024) {
        bytes = await VMediaCache.resizeImageBytes(bytes, maxDim: 1080);
      }
      final saved = await VMediaCache.saveBytes(bytes, ext: 'png');
      if (mounted) {
        Navigator.of(context).pop(VEditedMedia(
          path: saved,
          isVideo: false,
          bytes: bytes,
          text: text,
        ));
      }
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _fmt(double ms) {
    final totalSec = (ms / 1000).floor();
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Widget _toolBar() {
    Widget btn(String id, IconData icon, String label) {
      final on = _tool == id;
      return GestureDetector(
        onTap: () => setState(() {
          _tool = id;
          if (id == 'text') FocusScope.of(context).requestFocus();
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: on ? Colors.white : _kPanel,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? Colors.white : _kBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: on ? Colors.black : Colors.white70),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: on ? Colors.black : Colors.white70,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.isVideo) ...[
          btn('view', Icons.tune_rounded, 'Trim'),
          const SizedBox(width: 8),
        ] else ...[
          btn('view', Icons.crop_rounded, 'Crop'),
          const SizedBox(width: 8),
          btn('draw', Icons.brush_outlined, 'Draw'),
          const SizedBox(width: 8),
        ],
        btn('text', Icons.text_fields_rounded, 'Text'),
      ],
    );
  }

  Widget _photoPreview() {
    final size = MediaQuery.of(context).size.width - 28;
    final h = size * 1.15;

    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.stickerMode ? 28 : 16),
        child: Container(
          width: size,
          height: h,
          color: _kBlack,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                key: _previewKey,
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      InteractiveViewer(
                        transformationController: _transform,
                        panEnabled: _tool != 'draw',
                        scaleEnabled: _tool != 'draw',
                        minScale: 0.7,
                        maxScale: 5.0,
                        boundaryMargin: const EdgeInsets.all(120),
                        clipBehavior: Clip.none,
                        child: Image.file(
                          widget.file,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                      if (_tool == 'draw')
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: (d) {
                            setState(() {
                              _current = [d.localPosition];
                              _strokes.add(_current);
                            });
                          },
                          onPanUpdate: (d) {
                            setState(() {
                              _current.add(d.localPosition);
                            });
                          },
                          onPanEnd: (_) {},
                          child: CustomPaint(
                            painter: _StrokePainter(
                              strokes: _strokes,
                              current: _current,
                            ),
                          ),
                        ),
                      if (_textCtrl.text.trim().isNotEmpty)
                        Align(
                          alignment: _textAlign,
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Text(
                              _textCtrl.text.trim(),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                shadows: [
                                  Shadow(blurRadius: 8, color: Colors.black),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _videoPreview() {
    final size = MediaQuery.of(context).size.width - 28;
    final c = _video;
    final selectedSec =
        ((_trimEnd - _trimStart) / 1000).toStringAsFixed(1);

    return Column(
      children: [
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: size,
              height: size * 0.95,
              color: _kBlack,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_videoReady && c != null)
                    FittedBox(
                      fit: BoxFit.cover,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox(
                        width: c.value.size.width,
                        height: c.value.size.height,
                        child: VideoPlayer(c),
                      ),
                    )
                  else
                    const Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white70,
                      ),
                    ),
                  if (_textCtrl.text.trim().isNotEmpty)
                    Align(
                      alignment: _textAlign,
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Text(
                          _textCtrl.text.trim(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            shadows: [
                              Shadow(blurRadius: 8, color: Colors.black),
                            ],
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: GestureDetector(
                      onTap: _togglePlay,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: Color(0x99000000),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 21,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xAA000000),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${_fmt(_posMs)} / ${_fmt(_trimEnd)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            children: [
              Text(
                'Trim selected: ${selectedSec}s',
                style: const TextStyle(color: _kGrey, fontSize: 12),
              ),
              SliderTheme(
                data: SliderThemeData(
                  rangeThumbShape: const RoundRangeSliderThumbShape(
                    enabledThumbRadius: 10,
                  ),
                  trackHeight: 4,
                  activeTrackColor: Colors.white,
                  inactiveTrackColor: _kBorder,
                  thumbColor: Colors.white,
                  overlayColor: const Color(0x22FFFFFF),
                ),
                child: RangeSlider(
                  values: RangeValues(
                    _trimStart.clamp(0, _totalMs),
                    _trimEnd.clamp(0, _totalMs),
                  ),
                  min: 0,
                  max: _totalMs,
                  divisions: (_totalMs / 200).round().clamp(10, 500),
                  labels: RangeLabels(_fmt(_trimStart), _fmt(_trimEnd)),
                  onChanged: _videoReady
                      ? (v) {
                          setState(() {
                            _trimStart = v.start;
                            _trimEnd = v.end;
                          });
                          c?.seekTo(Duration(milliseconds: v.start.round()));
                        }
                      : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _textPanel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: const BoxDecoration(
        color: _kPanel,
        border: Border(top: BorderSide(color: _kBorder)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _textCtrl,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(color: Colors.white, fontSize: 14.5),
                  decoration: const InputDecoration(
                    hintText: 'Add text...',
                    hintStyle: TextStyle(color: _kGrey),
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
              IconButton(
                onPressed: () {
                  setState(() {
                    _textAlign = _textAlign == Alignment.topCenter
                        ? Alignment.center
                        : (_textAlign == Alignment.center
                            ? Alignment.bottomCenter
                            : Alignment.topCenter);
                  });
                },
                icon: const Icon(Icons.format_align_center_rounded,
                    color: Colors.white70, size: 19),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBlack,
      appBar: AppBar(
        backgroundColor: _kBlack,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          widget.isVideo ? 'Edit video' : 'Edit photo',
          style: const TextStyle(color: Colors.white, fontSize: 16.5),
        ),
        actions: [
          if (widget.isVideo)
            IconButton(
              onPressed: _toggleSound,
              icon: Icon(
                _soundOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                color: Colors.white70,
                size: 21,
              ),
            ),
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Next',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 8),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(
                children: [
                  const SizedBox(height: 6),
                  Text(
                    widget.isVideo
                        ? 'Drag handles to trim · Add text below'
                        : (_tool == 'draw'
                            ? 'Draw on the photo with your finger'
                            : 'Pinch to zoom · Drag to crop'),
                    style: const TextStyle(color: _kGrey, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  widget.isVideo ? _videoPreview() : _photoPreview(),
                  const SizedBox(height: 14),
                  _toolBar(),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
          if (_textCtrl.text.isNotEmpty || _tool == 'text') _textPanel(),
        ],
      ),
    );
  }
}

class _StrokePainter extends CustomPainter {
  _StrokePainter({required this.strokes, required this.current});
  final List<List<Offset>> strokes;
  final List<Offset> current;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final s in strokes) {
      if (s.length < 2) continue;
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (var i = 1; i < s.length; i++) {
        path.lineTo(s[i].dx, s[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StrokePainter old) => true;
}