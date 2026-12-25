import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../v_media_fast.dart';

const _kBlack = Color(0xFF000000);
const _kPanel = Color(0xFF121215);
const _kBorder = Color(0xFF26262B);
const _kGrey = Color(0xFF8A8A8A);

class VStickerResult {
  const VStickerResult({
    required this.localPath,
    required this.mime,
    required this.name,
    required this.isVideo,
    this.trimStartMs = 0,
    this.trimEndMs = 0,
    this.shape = 'rounded',
  });

  final String localPath;
  final String mime;
  final String name;
  final bool isVideo;
  final int trimStartMs;
  final int trimEndMs;
  final String shape;
}

enum _StickerShape { rounded, circle, cutout }

String _shapeName(_StickerShape s) {
  switch (s) {
    case _StickerShape.rounded:
      return 'rounded';
    case _StickerShape.circle:
      return 'circle';
    case _StickerShape.cutout:
      return 'cutout';
  }
}

Path _stickerClipPath(String shape, Size size) {
  final w = size.width;
  final h = size.height;
  final p = Path();
  if (shape == 'circle') {
    p.addOval(Rect.fromCircle(
      center: Offset(w / 2, h / 2),
      radius: (w < h ? w : h) / 2,
    ));
  } else if (shape == 'rounded') {
    p.addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.04, h * 0.04, w * 0.92, h * 0.92),
        Radius.circular(w * 0.22),
      ),
    );
  } else {
    final m = w * 0.04;
    p.moveTo(w * 0.18, m);
    p.cubicTo(w * 0.42, 0, w * 0.64, h * 0.06, w * 0.86, h * 0.08);
    p.cubicTo(w * 0.98, h * 0.32, w * 0.90, h * 0.62, w * 0.92, h * 0.88);
    p.cubicTo(w * 0.68, h * 0.98, w * 0.48, h * 0.86, w * 0.16, h * 0.94);
    p.cubicTo(w * 0.06, h * 0.68, w * 0.14, h * 0.42, m, h * 0.20);
    p.close();
  }
  return p;
}

Future<String> _saveStickerBytes(Uint8List bytes, {String ext = 'png'}) async {
  final dir = VMediaCache.stickersDir();
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final file = File('${dir.path}/vsticker_${stamp}_${bytes.length}.$ext');
  await file.writeAsBytes(bytes, flush: false);
  return file.path;
}

Future<String> _saveStickerFile(File src, {String name = ''}) async {
  final dir = VMediaCache.stickersDir();
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final safe = name.isNotEmpty
      ? name
      : 'vsticker_${stamp}_${src.lengthSync()}.mp4';
  final dest = File('${dir.path}/$safe');
  if (src.path == dest.path) return dest.path;
  try {
    await src.copy(dest.path);
    return dest.path;
  } catch (_) {
    return src.path;
  }
}

Future<VStickerResult?> showStickerPicker(BuildContext context) {
  return showModalBottomSheet<VStickerResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: _kPanel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _StickerSheet(),
  );
}

class _StickerSheet extends StatefulWidget {
  const _StickerSheet();

  @override
  State<_StickerSheet> createState() => _StickerSheetState();
}

class _StickerSheetState extends State<_StickerSheet> {
  List<String> _recent = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() => _recent = prefs.getStringList('v_recent_stickers') ?? []);
    }
  }

  Future<void> _saveRecent(VStickerResult r) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('v_recent_stickers') ?? [];
    final entry = '${r.localPath}|${r.isVideo ? '1' : '0'}';
    list.removeWhere((x) => x.split('|').first == r.localPath);
    list.insert(0, entry);
    await prefs.setStringList('v_recent_stickers', list.take(24).toList());
    await _loadRecent();
  }

  Future<void> _photoSticker() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 92,
      );
      if (x == null) return;

      final bytes = await x.readAsBytes();
      if (!mounted) return;

      final editedBytes = await Navigator.of(context).push<Uint8List>(
        MaterialPageRoute(
          builder: (_) => _StickerPhotoEditorScreen(bytes: bytes),
        ),
      );
      if (editedBytes == null) return;

      final local = await _saveStickerBytes(editedBytes, ext: 'png');
      final result = VStickerResult(
        localPath: local,
        mime: 'image/png',
        name: 'sticker.png',
        isVideo: false,
      );
      await _saveRecent(result);
      if (mounted) Navigator.of(context).pop(result);
    } catch (_) {
      _toast('Could not make sticker.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _videoSticker() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final x = await ImagePicker().pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(seconds: 60),
      );
      if (x == null) return;

      final f = File(x.path);
      if (!f.existsSync()) return;

      if (await f.length() > 30 * 1024 * 1024) {
        _toast('Video is too large. Pick a clip under 30 MB.');
        return;
      }

      VideoPlayerController? vc;
      double durMs = 0;
      try {
        vc = VideoPlayerController.file(f);
        await vc.initialize();
        durMs = vc.value.duration.inMilliseconds.toDouble();
      } finally {
        await vc?.dispose();
      }

      if (durMs < 600) {
        _toast('Video is too short.');
        return;
      }

      if (!mounted) return;
      final res = await Navigator.of(context).push<VStickerResult>(
        MaterialPageRoute(
          builder: (_) => _StickerVideoEditorScreen(
            path: f.path,
            totalMs: durMs,
          ),
        ),
      );
      if (res == null) return;

      await _saveRecent(res);
      if (mounted) Navigator.of(context).pop(res);
    } catch (_) {
      _toast('Could not make video sticker.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: _kPanel,
        duration: const Duration(seconds: 2),
      ));
  }

  Widget _recentCard(String raw) {
    final parts = raw.split('|');
    final path = parts.first;
    final isVideo = parts.length > 1 && parts[1] == '1';
    if (!File(path).existsSync()) return const SizedBox.shrink();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Navigator.of(context).pop(VStickerResult(
          localPath: path,
          mime: isVideo ? 'video/mp4' : 'image/png',
          name: isVideo ? 'sticker.mp4' : 'sticker.png',
          isVideo: isVideo,
        ));
      },
      child: Center(
        child: VStickerView(url: path, video: isVideo, size: 92),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height * 0.66;
    return SafeArea(
      child: SizedBox(
        height: h,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _kBorder,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Stickers',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Only you see your sticker pack · sent stickers can be saved by receiver',
              textAlign: TextAlign.center,
              style: TextStyle(color: _kGrey, fontSize: 11),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Expanded(
                    child: _createCard(
                      icon: Icons.add_photo_alternate_outlined,
                      title: 'Photo sticker',
                      subtitle: 'Crop · Draw · Text',
                      onTap: _busy ? null : _photoSticker,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _createCard(
                      icon: Icons.videocam_outlined,
                      title: 'Video sticker',
                      subtitle: 'Trim 1–5s · Muted',
                      onTap: _busy ? null : _videoSticker,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'MY STICKERS',
                  style: TextStyle(
                    color: _kGrey,
                    fontSize: 11.5,
                    letterSpacing: 0.9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _recent.isEmpty
                  ? const Center(
                      child: Text(
                        'No stickers yet.\nCreate one from a photo or video clip.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _kGrey,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                      ),
                      itemCount: _recent.length,
                      itemBuilder: (context, i) => _recentCard(_recent[i]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _createCard({
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF17171B),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF222227),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: const TextStyle(
                color: _kGrey,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// PHOTO STICKER EDITOR (Monochrome · Crop/Zoom · Draw · Text · Shape)
// =========================================================================

class _StickerPhotoEditorScreen extends StatefulWidget {
  const _StickerPhotoEditorScreen({required this.bytes});
  final Uint8List bytes;

  @override
  State<_StickerPhotoEditorScreen> createState() =>
      _StickerPhotoEditorScreenState();
}

class _StickerPhotoEditorScreenState
    extends State<_StickerPhotoEditorScreen> {
  final _previewKey = GlobalKey();
  final _transform = TransformationController();
  final _textCtrl = TextEditingController();

  _StickerShape _shape = _StickerShape.rounded;
  String _tool = 'crop'; // crop | draw | text
  final List<List<Offset>> _strokes = [];
  List<Offset> _current = [];
  Alignment _textAlign = Alignment.bottomCenter;
  bool _saving = false;

  @override
  void dispose() {
    _transform.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await Future.delayed(const Duration(milliseconds: 30));
      final boundary = _previewKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        setState(() => _saving = false);
        return;
      }
      final image = await boundary.toImage(pixelRatio: 2.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final bytes = data?.buffer.asUint8List();
      if (bytes == null || bytes.isEmpty) {
        setState(() => _saving = false);
        return;
      }
      if (mounted) Navigator.of(context).pop(bytes);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not render sticker: $e')),
        );
      }
    }
  }

  Widget _toolChip(String id, IconData icon, String label) {
    final on = _tool == id;
    return GestureDetector(
      onTap: () => setState(() {
        _tool = id;
        if (id == 'text') FocusScope.of(context).requestFocus();
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: on ? Colors.white : _kPanel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? Colors.white : _kBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: on ? Colors.black : Colors.white70),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: on ? Colors.black : Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size.width - 44;
    final shapeStr = _shapeName(_shape);

    return Scaffold(
      backgroundColor: _kBlack,
      appBar: AppBar(
        backgroundColor: _kBlack,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Make sticker',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
        actions: [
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
                    'Make',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 8),
          Text(
            _tool == 'draw'
                ? 'Draw on the sticker with your finger'
                : (_tool == 'text'
                    ? 'Type text below'
                    : 'Pinch to zoom · Drag to position'),
            style: const TextStyle(color: _kGrey, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: Container(
                width: size,
                height: size,
                color: const Color(0xFF10131A),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(painter: _CheckerPainter()),
                    RepaintBoundary(
                      key: _previewKey,
                      child: ClipPath(
                        clipper: _StickerShapeClipper(shapeStr),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            InteractiveViewer(
                              transformationController: _transform,
                              panEnabled: _tool != 'draw',
                              scaleEnabled: _tool != 'draw',
                              minScale: 0.6,
                              maxScale: 6.0,
                              boundaryMargin: const EdgeInsets.all(120),
                              clipBehavior: Clip.none,
                              child: SizedBox.expand(
                                child: Image.memory(
                                  widget.bytes,
                                  fit: BoxFit.cover,
                                  filterQuality: FilterQuality.high,
                                ),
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
                                child: CustomPaint(
                                  painter: _StrokePainter(strokes: _strokes),
                                ),
                              ),
                            if (_textCtrl.text.trim().isNotEmpty)
                              Align(
                                alignment: _textAlign,
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Text(
                                    _textCtrl.text.trim(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      shadows: [
                                        Shadow(
                                            blurRadius: 8,
                                            color: Colors.black),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _StickerOutlinePainter(shapeStr),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _toolChip('crop', Icons.crop_rounded, 'Crop'),
              const SizedBox(width: 8),
              _toolChip('draw', Icons.brush_outlined, 'Draw'),
              const SizedBox(width: 8),
              _toolChip('text', Icons.text_fields_rounded, 'Text'),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'SHAPE',
            style: TextStyle(
              color: _kGrey,
              fontSize: 11.5,
              letterSpacing: 0.9,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _shapeChip(
                _StickerShape.rounded,
                'Rounded',
                Icons.crop_square_rounded,
              ),
              const SizedBox(width: 10),
              _shapeChip(
                _StickerShape.circle,
                'Circle',
                Icons.circle_outlined,
              ),
              const SizedBox(width: 10),
              _shapeChip(
                _StickerShape.cutout,
                'Cutout',
                Icons.auto_awesome_outlined,
              ),
            ],
          ),
          if (_tool == 'text' || _textCtrl.text.isNotEmpty)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              decoration: const BoxDecoration(
                color: _kPanel,
                border: Border(top: BorderSide(color: _kBorder)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textCtrl,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(
                          color: Colors.white, fontSize: 14.5),
                      decoration: const InputDecoration(
                        hintText: 'Type sticker text...',
                        hintStyle: TextStyle(color: _kGrey),
                        border: InputBorder.none,
                        isDense: true,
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
            ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _saving ? null : _save,
                child: const Text(
                  'Save sticker',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _shapeChip(_StickerShape s, String label, IconData icon) {
    final on = _shape == s;
    return GestureDetector(
      onTap: () => setState(() => _shape = s),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: on ? const Color(0xFF222227) : _kPanel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: on ? Colors.white : _kBorder,
            width: on ? 1.2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: on ? Colors.white : _kGrey,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: on ? Colors.white : _kGrey,
                fontSize: 12.5,
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// VIDEO STICKER EDITOR (Monochrome · Manual Trim 1–5s · Muted when sent)
// =========================================================================

class _StickerVideoEditorScreen extends StatefulWidget {
  const _StickerVideoEditorScreen({
    required this.path,
    required this.totalMs,
  });

  final String path;
  final double totalMs;

  @override
  State<_StickerVideoEditorScreen> createState() =>
      _StickerVideoEditorScreenState();
}

class _StickerVideoEditorScreenState
    extends State<_StickerVideoEditorScreen> {
  VideoPlayerController? _ctrl;

  bool _ready = false;
  bool _playing = false;
  bool _soundOn = true;
  double _trimStartMs = 0;
  double _trimEndMs = 5000;
  double _posMs = 0;
  _StickerShape _shape = _StickerShape.rounded;
  bool _saving = false;

  double get _totalMs => widget.totalMs < 1000 ? 1000 : widget.totalMs;

  @override
  void initState() {
    super.initState();
    _trimEndMs = _totalMs < 5000 ? _totalMs : 5000;
    _init();
  }

  Future<void> _init() async {
    try {
      final c = VideoPlayerController.file(File(widget.path));
      _ctrl = c;
      await c.initialize();
      await c.setVolume(_soundOn ? 1.0 : 0.0);
      await c.setLooping(false);
      await c.seekTo(Duration.zero);
      c.addListener(_onTick);
      await c.play();
      if (mounted) {
        setState(() {
          _ready = true;
          _playing = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _ready = false);
    }
  }

  void _onTick() {
    if (!mounted) return;
    final c = _ctrl;
    if (c == null) return;
    final ms = c.value.position.inMilliseconds.toDouble();
    setState(() => _posMs = ms);
    if (_trimEndMs > _trimStartMs && ms >= _trimEndMs) {
      c.seekTo(Duration(milliseconds: _trimStartMs.round()));
      if (!c.value.isPlaying) c.play();
    } else if (ms < _trimStartMs - 120) {
      c.seekTo(Duration(milliseconds: _trimStartMs.round()));
    }
  }

  @override
  void dispose() {
    _ctrl?.removeListener(_onTick);
    _ctrl?.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    final c = _ctrl;
    if (c == null || !_ready) return;
    if (c.value.isPlaying) {
      await c.pause();
      if (mounted) setState(() => _playing = false);
    } else {
      if (_posMs >= _trimEndMs || _posMs < _trimStartMs) {
        await c.seekTo(Duration(milliseconds: _trimStartMs.round()));
      }
      await c.play();
      if (mounted) setState(() => _playing = true);
    }
  }

  Future<void> _toggleSound() async {
    setState(() => _soundOn = !_soundOn);
    try {
      await _ctrl?.setVolume(_soundOn ? 1.0 : 0.0);
    } catch (_) {}
  }

  void _onRangeChanged(RangeValues vals) {
    const maxSpan = 5000.0;
    const minSpan = 1000.0;
    var s = vals.start;
    var e = vals.end;

    if (e - s > maxSpan) {
      if ((s - _trimStartMs).abs() > (e - _trimEndMs).abs()) {
        s = e - maxSpan;
      } else {
        e = s + maxSpan;
      }
    }
    if (e - s < minSpan) {
      if ((s - _trimStartMs).abs() > (e - _trimEndMs).abs()) {
        s = e - minSpan;
      } else {
        e = s + minSpan;
      }
    }

    s = s.clamp(0.0, _totalMs);
    e = e.clamp(s + minSpan, _totalMs);
    if (e - s > maxSpan) e = s + maxSpan;

    setState(() {
      _trimStartMs = s;
      _trimEndMs = e;
    });

    final c = _ctrl;
    if (c != null) {
      c.seekTo(Duration(milliseconds: s.round()));
      if (!c.value.isPlaying) {
        c.play();
        setState(() => _playing = true);
      }
    }
  }

  Future<void> _confirm() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final startMs = _trimStartMs.round();
      final endMs = _trimEndMs.round();
      final shapeStr = _shapeName(_shape);
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final base = 'vsticker_t${startMs}_e${endMs}_${shapeStr}_$stamp.mp4';
      final dest = await _saveStickerFile(File(widget.path), name: base);

      final res = VStickerResult(
        localPath: dest,
        mime: 'video/mp4',
        name: base,
        isVideo: true,
        trimStartMs: startMs,
        trimEndMs: endMs,
        shape: shapeStr,
      );
      if (mounted) Navigator.of(context).pop(res);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save video sticker.')),
        );
      }
    }
  }

  String _fmt(double ms) {
    final totalSec = (ms / 1000).floor();
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final c = _ctrl;
    final size = MediaQuery.of(context).size.width - 48;
    final shapeStr = _shapeName(_shape);
    final selectedMs = (_trimEndMs - _trimStartMs).round();
    final selectedSec = (selectedMs / 1000).toStringAsFixed(1);

    return Scaffold(
      backgroundColor: _kBlack,
      appBar: AppBar(
        backgroundColor: _kBlack,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Video sticker',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
        actions: [
          IconButton(
            onPressed: _toggleSound,
            icon: Icon(
              _soundOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              color: Colors.white70,
              size: 22,
            ),
          ),
          TextButton(
            onPressed: _saving ? null : _confirm,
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
                    'Use',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 10),
          Text(
            'Selected: ${selectedSec}s of 5s max · sticker will be muted when sent',
            style: const TextStyle(color: _kGrey, fontSize: 12),
          ),
          const SizedBox(height: 14),
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: Container(
                width: size,
                height: size,
                color: const Color(0xFF10131A),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(painter: _CheckerPainter()),
                    ClipPath(
                      clipper: _StickerShapeClipper(shapeStr),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (_ready && c != null)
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
                                '${_fmt(_posMs)} / ${_fmt(_trimEndMs)}',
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
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _StickerOutlinePainter(shapeStr),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                const Text(
                  'Drag LEFT handle = start · RIGHT handle = end',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Slide the window anywhere in the video',
                  style: TextStyle(
                    color: _kGrey,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 6),
                SliderTheme(
                  data: SliderThemeData(
                    rangeThumbShape: const RoundRangeSliderThumbShape(
                      enabledThumbRadius: 11,
                    ),
                    trackHeight: 4,
                    activeTrackColor: Colors.white,
                    inactiveTrackColor: _kBorder,
                    thumbColor: Colors.white,
                    overlayColor: const Color(0x22FFFFFF),
                  ),
                  child: RangeSlider(
                    values: RangeValues(
                      _trimStartMs.clamp(0.0, _totalMs),
                      _trimEndMs.clamp(0.0, _totalMs),
                    ),
                    min: 0,
                    max: _totalMs,
                    divisions: (_totalMs / 100).round().clamp(10, 600),
                    labels: RangeLabels(
                      _fmt(_trimStartMs),
                      _fmt(_trimEndMs),
                    ),
                    onChanged: _ready ? _onRangeChanged : null,
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _fmt(_trimStartMs),
                      style: const TextStyle(color: _kGrey, fontSize: 11.5),
                    ),
                    Text(
                      'Selected ${selectedSec}s',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      _fmt(_trimEndMs),
                      style: const TextStyle(color: _kGrey, fontSize: 11.5),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'SHAPE',
            style: TextStyle(
              color: _kGrey,
              fontSize: 11.5,
              letterSpacing: 0.9,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _shapeChip(
                _StickerShape.rounded,
                'Rounded',
                Icons.crop_square_rounded,
              ),
              const SizedBox(width: 10),
              _shapeChip(
                _StickerShape.circle,
                'Circle',
                Icons.circle_outlined,
              ),
              const SizedBox(width: 10),
              _shapeChip(
                _StickerShape.cutout,
                'Cutout',
                Icons.auto_awesome_outlined,
              ),
            ],
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _saving ? null : _confirm,
                child: const Text(
                  'Save video sticker',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _shapeChip(_StickerShape s, String label, IconData icon) {
    final on = _shape == s;
    return GestureDetector(
      onTap: () => setState(() => _shape = s),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: on ? const Color(0xFF222227) : _kPanel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: on ? Colors.white : _kBorder,
            width: on ? 1.2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: on ? Colors.white : _kGrey,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: on ? Colors.white : _kGrey,
                fontSize: 12.5,
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// CLIPPERS / PAINTERS
// =========================================================================

class _StickerShapeClipper extends CustomClipper<Path> {
  _StickerShapeClipper(this.shape);
  final String shape;

  @override
  Path getClip(Size size) => _stickerClipPath(shape, size);

  @override
  bool shouldReclip(covariant _StickerShapeClipper oldClipper) =>
      oldClipper.shape != shape;
}

class _StickerOutlinePainter extends CustomPainter {
  _StickerOutlinePainter(this.shape);
  final String shape;

  @override
  void paint(Canvas canvas, Size size) {
    final clip = _stickerClipPath(shape, size);
    final paint = Paint()
      ..color = Colors.white.withAlpha(110)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawPath(clip, paint);
  }

  @override
  bool shouldRepaint(covariant _StickerOutlinePainter old) =>
      old.shape != shape;
}

class _CheckerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const cell = 16.0;
    final dark = Paint()..color = const Color(0xFF161A22);
    final light = Paint()..color = const Color(0xFF1D222D);
    for (double y = 0; y < size.height; y += cell) {
      for (double x = 0; x < size.width; x += cell) {
        final even = ((x / cell).floor() + (y / cell).floor()) % 2 == 0;
        canvas.drawRect(
          Rect.fromLTWH(x, y, cell, cell),
          even ? dark : light,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StrokePainter extends CustomPainter {
  _StrokePainter({required this.strokes});
  final List<List<Offset>> strokes;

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

// =========================================================================
// STICKER VIEW (Bezelless · Always muted · Parses trim/shape from URL)
// =========================================================================

class VStickerView extends StatelessWidget {
  const VStickerView({
    super.key,
    required this.url,
    required this.video,
    this.size = 132,
  });

  final String url;
  final bool video;
  final double size;

  @override
  Widget build(BuildContext context) {
    final match = RegExp(
      r'vsticker_t(\d+)_e(\d+)_(rounded|circle|cutout)',
    ).firstMatch(url);
    final startMs = int.tryParse(match?.group(1) ?? '') ?? 0;
    final endMs = int.tryParse(match?.group(2) ?? '') ?? 0;
    final shape = match?.group(3) ?? 'rounded';

    final cached = VMediaCache.localPath(url);
    final isRemote = url.startsWith('http://') || url.startsWith('https://');
    final localPath = (cached != null && cached.isNotEmpty)
        ? cached
        : (isRemote ? null : url);

    if (video) {
      return SizedBox(
        width: size,
        height: size,
        child: ClipPath(
          clipper: _StickerShapeClipper(shape),
          child: _StickerVideo(
            url: url,
            localPath: localPath,
            size: size,
            startMs: startMs,
            endMs: endMs,
          ),
        ),
      );
    }

    if (localPath != null && File(localPath).existsSync()) {
      return Image.file(
        File(localPath),
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => _placeholder(),
      );
    }

    if (isRemote) {
      return Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => _placeholder(),
      );
    }

    return _placeholder();
  }

  Widget _placeholder() {
    return SizedBox(
      width: size,
      height: size,
      child: const Icon(
        Icons.emoji_emotions_outlined,
        color: _kGrey,
        size: 34,
      ),
    );
  }
}

class _StickerVideo extends StatefulWidget {
  const _StickerVideo({
    required this.url,
    required this.localPath,
    required this.size,
    required this.startMs,
    required this.endMs,
  });

  final String url;
  final String? localPath;
  final double size;
  final int startMs;
  final int endMs;

  @override
  State<_StickerVideo> createState() => _StickerVideoState();
}

class _StickerVideoState extends State<_StickerVideo> {
  VideoPlayerController? _ctrl;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      VideoPlayerController c;
      if (widget.localPath != null && File(widget.localPath!).existsSync()) {
        c = VideoPlayerController.file(File(widget.localPath!));
      } else {
        c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      }
      _ctrl = c;
      await c.initialize();
      await c.setVolume(0);

      if (widget.endMs > widget.startMs) {
        await c.setLooping(false);
        await c.seekTo(Duration(milliseconds: widget.startMs));
        c.addListener(_onTick);
      } else {
        await c.setLooping(true);
      }

      await c.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _ready = false);
    }
  }

  void _onTick() {
    if (!mounted) return;
    final c = _ctrl;
    if (c == null) return;
    if (widget.endMs <= widget.startMs) return;
    final ms = c.value.position.inMilliseconds;
    if (ms >= widget.endMs) {
      c.seekTo(Duration(milliseconds: widget.startMs));
    } else if (ms < widget.startMs - 100) {
      c.seekTo(Duration(milliseconds: widget.startMs));
    }
  }

  @override
  void dispose() {
    _ctrl?.removeListener(_onTick);
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _ctrl;
    if (!_ready || c == null) {
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white70,
            ),
          ),
        ),
      );
    }
    final vw = c.value.size.width;
    final vh = c.value.size.height;
    if (vw <= 0 || vh <= 0) {
      return SizedBox(width: widget.size, height: widget.size);
    }
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: vw,
          height: vh,
          child: VideoPlayer(c),
        ),
      ),
    );
  }
}