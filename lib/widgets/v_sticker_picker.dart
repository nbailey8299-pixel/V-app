import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../v_media_fast.dart';

class VStickerResult {
  const VStickerResult({
    required this.localPath,
    required this.mime,
    required this.name,
    required this.isVideo,
  });

  final String localPath;
  final String mime;
  final String name;
  final bool isVideo;
}

enum _StickerShape { rounded, circle, cutout }

Future<VStickerResult?> showStickerPicker(BuildContext context) {
  return showModalBottomSheet<VStickerResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF14171F),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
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
        maxWidth: 1024,
        imageQuality: 88,
      );
      if (x == null) return;

      final shape = await _pickShape();
      if (shape == null) return;

      final bytes = await x.readAsBytes();
      final png = await _renderSticker(bytes, shape);
      if (png == null) return;

      final local = await VMediaCache.saveBytes(png, ext: 'png');
      final result = VStickerResult(
        localPath: local,
        mime: 'image/png',
        name: 'sticker.png',
        isVideo: false,
      );
      await _saveRecent(result);
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      _toast('Could not make sticker: $e');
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
        maxDuration: const Duration(seconds: 5),
      );
      if (x == null) return;

      final f = File(x.path);
      if (!f.existsSync()) return;

      VideoPlayerController? vc;
      try {
        vc = VideoPlayerController.file(f);
        await vc.initialize();
        final dur = vc.value.duration;
        if (dur.inMilliseconds > 6500) {
          _toast('Video sticker must be 3–5 seconds max.');
          return;
        }
      } finally {
        await vc?.dispose();
      }

      final local = await VMediaCache.saveFile(f, ext: 'mp4');
      final result = VStickerResult(
        localPath: local,
        mime: 'video/mp4',
        name: 'sticker.mp4',
        isVideo: true,
      );
      await _saveRecent(result);
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      _toast('Could not make video sticker: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<_StickerShape?> _pickShape() async {
    return showModalBottomSheet<_StickerShape>(
      context: context,
      backgroundColor: const Color(0xFF171A22),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 14),
            const Text(
              'Sticker shape',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            ListTile(
              leading: const Icon(Icons.crop_square_rounded, color: Colors.white),
              title: const Text('Rounded square',
                  style: TextStyle(color: Colors.white)),
              onTap: () => Navigator.pop(sheet, _StickerShape.rounded),
            ),
            ListTile(
              leading: const Icon(Icons.circle_outlined, color: Colors.white),
              title: const Text('Circle', style: TextStyle(color: Colors.white)),
              onTap: () => Navigator.pop(sheet, _StickerShape.circle),
            ),
            ListTile(
              leading: const Icon(Icons.auto_awesome_outlined, color: Colors.white),
              title: const Text('Cutout shape',
                  style: TextStyle(color: Colors.white)),
              subtitle: const Text(
                'Transparent wavy cutout',
                style: TextStyle(color: Color(0xFF8A8A8A), fontSize: 12),
              ),
              onTap: () => Navigator.pop(sheet, _StickerShape.cutout),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Future<Uint8List?> _renderSticker(
      Uint8List bytes, _StickerShape shape) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final img = frame.image;

    const size = 512.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    final src = ui.Rect.fromLTWH(
      0,
      0,
      img.width.toDouble(),
      img.height.toDouble(),
    );
    final scale = size / (img.width > img.height ? img.width : img.height);
    final w = img.width * scale;
    final h = img.height * scale;
    final drawRect = ui.Rect.fromLTWH((size - w) / 2, (size - h) / 2, w, h);

    final clip = ui.Path();
    if (shape == _StickerShape.circle) {
      clip.addOval(ui.Rect.fromCircle(
          center: const ui.Offset(size / 2, size / 2), radius: size / 2));
    } else if (shape == _StickerShape.rounded) {
      clip.addRRect(
        ui.RRect.fromRectAndRadius(
          const ui.Rect.fromLTWH(28, 28, size - 56, size - 56),
          const ui.Radius.circular(110),
        ),
      );
    } else {
      clip.moveTo(96, 42);
      clip.cubicTo(220, 10, 330, 70, 430, 74);
      clip.cubicTo(494, 190, 448, 300, 462, 436);
      clip.cubicTo(350, 470, 250, 418, 92, 462);
      clip.cubicTo(40, 340, 72, 230, 42, 122);
      clip.close();
    }

    canvas.clipPath(clip);
    canvas.drawImageRect(
      img,
      src,
      drawRect,
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );

    final picture = recorder.endRecording();
    final out = await picture.toImage(512, 512);
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    out.dispose();
    img.dispose();
    codec.dispose();
    return data?.buffer.asUint8List();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ));
  }

  Widget _recentCard(String raw) {
    final parts = raw.split('|');
    final path = parts.first;
    final isVideo = parts.length > 1 && parts[1] == '1';
    if (!File(path).existsSync()) return const SizedBox.shrink();

    return GestureDetector(
      onTap: () {
        Navigator.of(context).pop(VStickerResult(
          localPath: path,
          mime: isVideo ? 'video/mp4' : 'image/png',
          name: isVideo ? 'sticker.mp4' : 'sticker.png',
          isVideo: isVideo,
        ));
      },
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1B1F29),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF2A2F3D)),
        ),
        child: Center(
          child: VStickerView(url: path, video: isVideo, size: 68),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height * 0.6;
    return SafeArea(
      child: SizedBox(
        height: h,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFF3A3F4B),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Stickers',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Expanded(
                    child: _actionBtn(
                      icon: Icons.image_outlined,
                      label: 'Photo sticker',
                      onTap: _busy ? null : _photoSticker,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _actionBtn(
                      icon: Icons.videocam_outlined,
                      label: 'Video sticker',
                      onTap: _busy ? null : _videoSticker,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'RECENT',
                  style: TextStyle(
                    color: const Color(0xFF8A8A8A),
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
                        'No stickers yet.\nMake one from a photo or 3–5s video.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF8A8A8A),
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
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

  Widget _actionBtn({
    required IconData icon,
    required String label,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          color: const Color(0xFF1B1F29),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF2A2F3D)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 19),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
    final cached = VMediaCache.localPath(url);
    final isRemote = url.startsWith('http://') || url.startsWith('https://');
    final localPath = (cached != null && cached.isNotEmpty)
        ? cached
        : (isRemote ? null : url);

    if (video) {
      return SizedBox(
        width: size,
        height: size,
        child: _StickerVideo(url: url, localPath: localPath, size: size),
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
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      color: const Color(0xFF171A22),
      child: const Icon(Icons.emoji_emotions_outlined,
          color: Color(0xFF8A8A8A), size: 34),
    );
  }
}

class _StickerVideo extends StatefulWidget {
  const _StickerVideo({
    required this.url,
    required this.localPath,
    required this.size,
  });

  final String url;
  final String? localPath;
  final double size;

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
      await c.setLooping(true);
      await c.setVolume(0);
      await c.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _ready = false);
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _ctrl;
    if (!_ready || c == null) {
      return Container(
        width: widget.size,
        height: widget.size,
        alignment: Alignment.center,
        color: const Color(0xFF171A22),
        child: const Icon(Icons.movie_outlined,
            color: Color(0xFF8A8A8A), size: 30),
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
        fit: BoxFit.contain,
        child: SizedBox(
          width: vw,
          height: vh,
          child: VideoPlayer(c),
        ),
      ),
    );
  }
}