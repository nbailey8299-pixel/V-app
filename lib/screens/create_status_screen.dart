import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../v_media_fast.dart';
import '../widgets/v_sticker_picker.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);
const _panel = Color(0xFF141416);
const _line = Color(0xFF262626);
const _maxVideoSeconds = 30;
const _maxBytes = 25 * 1024 * 1024;

class CreateStatusScreen extends StatefulWidget {
  const CreateStatusScreen({super.key});

  @override
  State<CreateStatusScreen> createState() => _CreateStatusScreenState();
}

class _CreateStatusScreenState extends State<CreateStatusScreen> {
  final _sb = Supabase.instance.client;
  final _picker = ImagePicker();
  final _caption = TextEditingController();
  final _previewKey = GlobalKey();

  XFile? _file;
  Uint8List? _origBytes;
  Uint8List? _bytes;
  double? _origRatio;
  double? _ratio;

  bool _isVideo = false;
  File? _videoFile;
  VideoPlayerController? _video;
  double _videoDurMs = 1000;
  double _trimStartMs = 0;
  double _trimEndMs = 1000;

  bool _editMode = false;
  bool _posting = false;

  double _zoom = 1.0;
  double _blurSigma = 0;

  String _overlayText = '';
  Offset _textPos = const Offset(0.5, 0.72);

  String? _stickerPath;
  bool _stickerIsVideo = false;
  Offset _stickerPos = const Offset(0.5, 0.5);
  double _stickerScale = 0.28;

  @override
  void initState() {
    super.initState();
    _caption.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _caption.dispose();
    _video?.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ));
  }

  void _dropOld(VideoPlayerController? old) {
    if (old == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  String _fmtMs(double ms) {
    final totalSec = (ms / 1000).floor();
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<double> _ratioOf(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final r = frame.image.width / frame.image.height;
    frame.image.dispose();
    codec.dispose();
    return r;
  }

  void _clearEdits({bool keepMedia = false}) {
    _editMode = false;
    _zoom = 1.0;
    _blurSigma = 0;
    _overlayText = '';
    _textPos = const Offset(0.5, 0.72);
    _stickerPath = null;
    _stickerIsVideo = false;
    _stickerPos = const Offset(0.5, 0.5);
    _stickerScale = 0.28;
    if (!keepMedia) {
      _file = null;
      _origBytes = null;
      _bytes = null;
      _origRatio = null;
      _ratio = null;
      _isVideo = false;
      _videoFile = null;
    }
  }

  Future<void> _pickPhoto() async {
    if (_posting) return;
    try {
      final f = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 88,
      );
      if (f == null) return;
      final orig = await f.readAsBytes();
      if (orig.length > _maxBytes) {
        _snack('That photo is too big.');
        return;
      }
      final ratio = await _ratioOf(orig);
      final old = _video;
      if (!mounted) return;
      setState(() {
        _video = null;
        _videoFile = null;
        _clearEdits();
        _file = f;
        _origBytes = orig;
        _bytes = orig;
        _origRatio = ratio;
        _ratio = ratio;
        _isVideo = false;
      });
      _dropOld(old);
    } catch (_) {
      _snack('Could not open that photo.');
    }
  }

  Future<void> _pickVideo() async {
    if (_posting) return;
    try {
      final f = await _picker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(seconds: _maxVideoSeconds),
      );
      if (f == null) return;
      final file = File(f.path);
      if (await file.length() > _maxBytes) {
        _snack('That video is too big. Keep it under 25 MB.');
        return;
      }
      final c = VideoPlayerController.file(file);
      try {
        await c.initialize();
      } catch (_) {
        await c.dispose();
        _snack('Could not open that video.');
        return;
      }
      final ms = c.value.duration.inMilliseconds.toDouble();
      if (ms > _maxVideoSeconds * 1000) {
        await c.dispose();
        _snack('Videos can be up to $_maxVideoSeconds seconds.');
        return;
      }
      await c.setVolume(1.0);
      await c.setLooping(true);
      final old = _video;
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() {
        _clearEdits();
        _file = f;
        _videoFile = file;
        _isVideo = true;
        _video = c;
        _videoDurMs = ms < 500 ? 500 : ms;
        _trimStartMs = 0;
        _trimEndMs = _videoDurMs;
        _ratio = c.value.aspectRatio;
      });
      _dropOld(old);
    } catch (_) {
      _snack('Could not open that video.');
    }
  }

  void _resetEdits() {
    setState(() {
      _zoom = 1.0;
      _blurSigma = 0;
      _overlayText = '';
      _textPos = const Offset(0.5, 0.72);
      _stickerPath = null;
      _stickerIsVideo = false;
      _stickerPos = const Offset(0.5, 0.5);
      _stickerScale = 0.28;
      if (_isVideo) {
        _trimStartMs = 0;
        _trimEndMs = _videoDurMs;
        try {
          _video?.seekTo(Duration.zero);
        } catch (_) {}
      } else if (_origBytes != null && _origRatio != null) {
        _bytes = _origBytes;
        _ratio = _origRatio;
      }
    });
  }

  Future<void> _editText() async {
    final ctrl = TextEditingController(text: _overlayText);
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            16, 14, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFF3A3A3A),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    autofocus: true,
                    maxLength: 120,
                    cursorColor: Colors.white,
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                    decoration: InputDecoration(
                      hintText: 'Add text...',
                      hintStyle: const TextStyle(color: _grey),
                      counterText: '',
                      filled: true,
                      fillColor: const Color(0xFF1C1C1C),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 11),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: _line),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: _line),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Colors.white54),
                      ),
                    ),
                    onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
                  icon: const Icon(Icons.check_rounded, color: Colors.white),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (result == null) return;
    setState(() {
      _overlayText = result;
      if (result.isNotEmpty) {
        _textPos = const Offset(0.5, 0.72);
      }
    });
  }

  Future<void> _pickSticker() async {
    final res = await showStickerPicker(context);
    if (res == null) return;
    setState(() {
      _stickerPath = res.localPath;
      _stickerIsVideo = res.isVideo;
      _stickerPos = const Offset(0.5, 0.5);
      _stickerScale = 0.28;
    });
  }

  Future<void> _openBlurSheet() async {
    double temp = _blurSigma;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A3A3A),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Background blur',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600)),
                    Text(
                      temp <= 0 ? 'Off' : temp.round().toString(),
                      style: const TextStyle(color: _grey, fontSize: 13),
                    ),
                  ],
                ),
                SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 4,
                    activeTrackColor: Colors.white,
                    inactiveTrackColor: _line,
                    thumbColor: Colors.white,
                    overlayColor: const Color(0x22FFFFFF),
                  ),
                  child: Slider(
                    value: temp.clamp(0, 25),
                    min: 0,
                    max: 25,
                    divisions: 25,
                    onChanged: (v) {
                      setSheet(() => temp = v);
                      setState(() => _blurSigma = v);
                    },
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Done',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openCrop() async {
    final bytes = _bytes;
    if (bytes == null || _isVideo) return;
    final res = await Navigator.of(context).push<_CropResult>(
      MaterialPageRoute(builder: (_) => _StatusCropScreen(bytes: bytes)),
    );
    if (res == null || !mounted) return;
    setState(() {
      _bytes = res.bytes;
      _ratio = res.ratio;
    });
  }

  Future<void> _openTrim() async {
    if (!_isVideo) return;
    double s = _trimStartMs;
    double e = _trimEndMs;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final total = _videoDurMs;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFF3A3A3A),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Trim video • ${((e - s) / 1000).toStringAsFixed(1)}s',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  SliderTheme(
                    data: SliderThemeData(
                      rangeThumbShape:
                          const RoundRangeSliderThumbShape(enabledThumbRadius: 10),
                      trackHeight: 4,
                      activeTrackColor: Colors.white,
                      inactiveTrackColor: _line,
                      thumbColor: Colors.white,
                      overlayColor: const Color(0x22FFFFFF),
                    ),
                    child: RangeSlider(
                      values: RangeValues(
                        s.clamp(0, total),
                        e.clamp(0, total),
                      ),
                      min: 0,
                      max: total,
                      divisions: (total / 200).round().clamp(10, 500),
                      labels: RangeLabels(_fmtMs(s), _fmtMs(e)),
                      onChanged: (v) {
                        var ns = v.start;
                        var ne = v.end;
                        if (ne - ns < 1000) {
                          if (ns != s) {
                            ns = ne - 1000;
                          } else {
                            ne = ns + 1000;
                          }
                        }
                        ns = ns.clamp(0, total - 1000);
                        ne = ne.clamp(ns + 1000, total);
                        setSheet(() {
                          s = ns;
                          e = ne;
                        });
                        setState(() {
                          _trimStartMs = ns;
                          _trimEndMs = ne;
                        });
                        try {
                          _video?.seekTo(Duration(milliseconds: ns.round()));
                        } catch (_) {}
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmtMs(s),
                          style: const TextStyle(color: _grey, fontSize: 12)),
                      Text(_fmtMs(e),
                          style: const TextStyle(color: _grey, fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Done',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<Uint8List?> _bakePhotoIfNeeded() async {
    final needsBake = _overlayText.trim().isNotEmpty ||
        _stickerPath != null ||
        _blurSigma > 0 ||
        (_zoom - 1.0).abs() > 0.01;
    if (!needsBake) return _bytes;
    try {
      await Future.delayed(const Duration(milliseconds: 40));
      final boundary = _previewKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return _bytes;
      final img = await boundary.toImage(pixelRatio: 2.2);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      var out = data?.buffer.asUint8List();
      if (out == null || out.isEmpty) return _bytes;
      if (out.length > 1200 * 1024) {
        out = await VMediaCache.resizeImageBytes(out, maxDim: 1440);
      }
      return out;
    } catch (_) {
      return _bytes;
    }
  }

  Future<String?> _uploadStickerIfNeeded(String me) async {
    if (_stickerPath == null) return null;
    final f = File(_stickerPath!);
    if (!f.existsSync()) return null;
    var ext = _stickerIsVideo ? 'mp4' : 'png';
    final mime = _stickerIsVideo ? 'video/mp4' : 'image/png';
    final path = '$me/sticker_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _sb.storage.from('status-media').upload(
          path,
          f,
          fileOptions: FileOptions(contentType: mime),
        );
    return _sb.storage.from('status-media').getPublicUrl(path);
  }

  Future<void> _post() async {
    final f = _file;
    if (f == null || _posting) return;
    setState(() => _posting = true);
    try {
      final me = _sb.auth.currentUser!.id;
      final cap = _caption.text.trim();
      final stamp = DateTime.now().millisecondsSinceEpoch;

      if (_isVideo) {
        final vf = _videoFile;
        if (vf == null || !vf.existsSync()) {
          _snack('Video file missing.');
          return;
        }
        final ext = VMediaCache.extFromName(vf.path);
        final mime = VMediaCache.mimeFromName(vf.path);
        final path = '$me/status_$stamp.${ext == 'bin' ? 'mp4' : ext}';
        await _sb.storage.from('status-media').upload(
              path,
              vf,
              fileOptions: FileOptions(contentType: mime),
            );
        final url = _sb.storage.from('status-media').getPublicUrl(path);

        String? stickerUrl;
        if (_stickerPath != null) {
          stickerUrl = await _uploadStickerIfNeeded(me);
        }

        final overlay = <String, dynamic>{};
        if (_blurSigma > 0) overlay['blur'] = _blurSigma;
        if (_overlayText.trim().isNotEmpty) {
          overlay['text'] = _overlayText.trim();
          overlay['text_pos'] = [_textPos.dx, _textPos.dy];
        }
        if (stickerUrl != null) {
          overlay['sticker_url'] = stickerUrl;
          overlay['sticker_video'] = _stickerIsVideo;
          overlay['sticker_pos'] = [_stickerPos.dx, _stickerPos.dy];
          overlay['sticker_scale'] = _stickerScale;
        }

        await _sb.from('statuses').insert({
          'author_id': me,
          'media_url': url,
          'media_type': 'video',
          'caption': cap.isEmpty ? null : cap,
          'media_ratio': _ratio,
          'video_trim_start_ms': _trimStartMs.round(),
          'video_trim_end_ms': _trimEndMs.round(),
          'overlay_json': overlay.isEmpty ? null : overlay,
        });
      } else {
        final baked = await _bakePhotoIfNeeded();
        final bytes = baked ?? _bytes!;
        if (bytes.length > _maxBytes) {
          _snack('That file is too big.');
          return;
        }
        final path = '$me/status_$stamp.png';
        await _sb.storage.from('status-media').uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(contentType: 'image/png'),
            );
        final url = _sb.storage.from('status-media').getPublicUrl(path);
        final ratio = await _ratioOf(bytes);
        await _sb.from('statuses').insert({
          'author_id': me,
          'media_url': url,
          'media_type': 'image',
          'caption': cap.isEmpty ? null : cap,
          'media_ratio': ratio,
        });
      }

      if (mounted) Navigator.of(context).pop(true);
    } on StorageException catch (e) {
      _snack(e.message);
    } on PostgrestException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Could not post your status. Try again.');
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  Widget _pickCard(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 132,
          decoration: BoxDecoration(
            color: _dark,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _line),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 34),
              const SizedBox(height: 10),
              Text(label,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _textOverlay(double w, double h) {
    if (_overlayText.trim().isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment(_textPos.dx * 2 - 1, _textPos.dy * 2 - 1),
      child: GestureDetector(
        onPanUpdate: (d) {
          if (!_editMode) return;
          setState(() {
            _textPos = Offset(
              (_textPos.dx + d.delta.dx / w).clamp(0.08, 0.92),
              (_textPos.dy + d.delta.dy / h).clamp(0.08, 0.92),
            );
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          color: Colors.transparent,
          child: Text(
            _overlayText.trim(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              shadows: [Shadow(blurRadius: 8, color: Colors.black)],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stickerOverlay(double w, double h) {
    if (_stickerPath == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment(_stickerPos.dx * 2 - 1, _stickerPos.dy * 2 - 1),
      child: GestureDetector(
        onPanUpdate: (d) {
          if (!_editMode) return;
          setState(() {
            _stickerPos = Offset(
              (_stickerPos.dx + d.delta.dx / w).clamp(0.08, 0.92),
              (_stickerPos.dy + d.delta.dy / h).clamp(0.08, 0.92),
            );
          });
        },
        child: VStickerView(
          url: _stickerPath!,
          video: _stickerIsVideo,
          size: w * _stickerScale,
        ),
      ),
    );
  }

  Widget _mediaPreview() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        return RepaintBoundary(
          key: _previewKey,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Container(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_blurSigma > 0)
                    Positioned.fill(
                      child: ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                            sigmaX: _blurSigma, sigmaY: _blurSigma),
                        child: _isVideo && _video != null
                            ? FittedBox(
                                fit: BoxFit.cover,
                                clipBehavior: Clip.hardEdge,
                                child: SizedBox(
                                  width: _video!.value.size.width,
                                  height: _video!.value.size.height,
                                  child: VideoPlayer(_video!),
                                ),
                              )
                            : Image.memory(_bytes!, fit: BoxFit.cover),
                      ),
                    ),
                  if (_isVideo && _video != null)
                    Center(
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: SizedBox(
                          width: _video!.value.size.width,
                          height: _video!.value.size.height,
                          child: VideoPlayer(_video!),
                        ),
                      ),
                    )
                  else if (_bytes != null)
                    Center(
                      child: Transform.scale(
                        scale: _zoom,
                        child: Image.memory(
                          _bytes!,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                    ),
                  _textOverlay(w, h),
                  _stickerOverlay(w, h),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _editToolbar() {
    Widget item(IconData icon, String label, VoidCallback onTap) {
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 21),
              const SizedBox(height: 4),
              Text(label,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.62),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.14)),
      ),
      child: Row(
        children: [
          item(Icons.text_fields_rounded, 'Text', _editText),
          item(Icons.emoji_emotions_outlined, 'Sticker', _pickSticker),
          item(Icons.blur_on_rounded, 'Blur', _openBlurSheet),
          if (_isVideo)
            item(Icons.content_cut_rounded, 'Trim', _openTrim)
          else
            item(Icons.crop_rounded, 'Crop', _openCrop),
          item(Icons.restart_alt_rounded, 'Reset', _resetEdits),
        ],
      ),
    );
  }

  Widget _pill(String label, IconData icon, bool active, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: _posting ? null : onTap,
        child: Container(
          height: 42,
          decoration: BoxDecoration(
            color: active ? Colors.white : const Color(0xFF141414),
            borderRadius: BorderRadius.circular(21),
            border: Border.all(
                color: active ? Colors.white : const Color(0xFF2C2C2C)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 17, color: active ? Colors.black : Colors.white),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      color: active ? Colors.black : Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasFile = _file != null;
    final canPost = hasFile && !_posting && !_editMode;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 14, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _posting
                        ? null
                        : () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close, color: Colors.white, size: 26),
                  ),
                  const Expanded(
                    child: Center(
                      child: Text(
                        'New Status',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: canPost ? _post : null,
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: canPost
                            ? Colors.white
                            : const Color(0xFF1E1E1E),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: _posting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.black),
                            )
                          : Text(
                              'Post',
                              style: TextStyle(
                                color: canPost
                                    ? Colors.black
                                    : const Color(0xFF777777),
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: hasFile
                    ? Stack(
                        children: [
                          Positioned.fill(child: _mediaPreview()),
                          if (_isVideo)
                            Positioned(
                              right: 12,
                              top: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  _fmtMs(_trimEndMs - _trimStartMs),
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          if (!_isVideo && !_editMode)
                            Positioned(
                              right: 12,
                              top: 80,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 6, horizontal: 5),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    GestureDetector(
                                      onTap: () => setState(() => _zoom =
                                          (_zoom + 0.2).clamp(0.8, 2.5)),
                                      child: const Padding(
                                        padding: EdgeInsets.all(4),
                                        child: Icon(Icons.add,
                                            color: Colors.white, size: 18),
                                      ),
                                    ),
                                    Text(
                                      '${_zoom.toStringAsFixed(1)}x',
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600),
                                    ),
                                    GestureDetector(
                                      onTap: () => setState(() => _zoom =
                                          (_zoom - 0.2).clamp(0.8, 2.5)),
                                      child: const Padding(
                                        padding: EdgeInsets.all(4),
                                        child: Icon(Icons.remove,
                                            color: Colors.white, size: 18),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (!_isVideo && _editMode)
                            Positioned(
                              right: 12,
                              top: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  '${_zoom.toStringAsFixed(1)}x',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          if (_isVideo)
                            Center(
                              child: GestureDetector(
                                onTap: () {
                                  final v = _video;
                                  if (v == null) return;
                                  setState(() {
                                    if (v.value.isPlaying) {
                                      v.pause();
                                    } else {
                                      v.seekTo(Duration(
                                          milliseconds:
                                              _trimStartMs.round()));
                                      v.play();
                                    }
                                  });
                                },
                                child: Container(
                                  width: 58,
                                  height: 58,
                                  decoration: const BoxDecoration(
                                    color: Color(0x88000000),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    (_video?.value.isPlaying ?? false)
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 34,
                                  ),
                                ),
                              ),
                            ),
                          if (_editMode)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: _editToolbar(),
                            ),
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              _pickCard(Icons.photo_outlined, 'Photo',
                                  _pickPhoto),
                              const SizedBox(width: 14),
                              _pickCard(Icons.videocam_outlined, 'Video',
                                  _pickVideo),
                            ],
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            'Your status disappears after 24 hours.\nVideos can be up to 30 seconds.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: _grey, fontSize: 13, height: 1.45),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  _pill(
                    'Photo',
                    Icons.photo_outlined,
                    hasFile && !_isVideo,
                    _pickPhoto,
                  ),
                  const SizedBox(width: 8),
                  _pill(
                    'Video',
                    Icons.videocam_outlined,
                    hasFile && _isVideo,
                    _pickVideo,
                  ),
                  const SizedBox(width: 8),
                  _pill(
                    'Edit / Crop',
                    Icons.crop_rounded,
                    _editMode,
                    () {
                      if (!hasFile) return;
                      setState(() => _editMode = !_editMode);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                decoration: BoxDecoration(
                  color: _dark,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    TextField(
                      controller: _caption,
                      maxLength: 200,
                      maxLines: 3,
                      minLines: 1,
                      cursorColor: Colors.white,
                      style: const TextStyle(color: Colors.white, fontSize: 14.5),
                      decoration: const InputDecoration(
                        hintText: 'Add a caption...',
                        hintStyle: TextStyle(color: _grey),
                        counterText: '',
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                    Text(
                      '${_caption.text.length}/200',
                      style: const TextStyle(color: _grey, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  const Icon(Icons.access_time_rounded,
                      color: _grey, size: 17),
                  const SizedBox(width: 7),
                  const Text(
                    '24h Status • Expires in 24h',
                    style: TextStyle(color: _grey, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// ADJUSTABLE CROP SCREEN
// =========================================================================

class _CropResult {
  const _CropResult(this.bytes, this.ratio);
  final Uint8List bytes;
  final double ratio;
}

class _StatusCropScreen extends StatefulWidget {
  const _StatusCropScreen({required this.bytes});
  final Uint8List bytes;

  @override
  State<_StatusCropScreen> createState() => _StatusCropScreenState();
}

class _StatusCropScreenState extends State<_StatusCropScreen> {
  int _imgW = 1;
  int _imgH = 1;
  double _imgRatio = 1;
  bool _ready = false;
  bool _saving = false;

  Rect _dispRect = Rect.zero;
  Rect _crop = Rect.zero;
  double? _lockedAspect; // null = free

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    final codec = await ui.instantiateImageCodec(widget.bytes);
    final frame = await codec.getNextFrame();
    _imgW = frame.image.width;
    _imgH = frame.image.height;
    _imgRatio = _imgW / _imgH;
    frame.image.dispose();
    codec.dispose();
    if (mounted) setState(() => _ready = true);
  }

  Rect _fitCropToAspect(Rect bounds, double aspect) {
    final cx = bounds.center.dx;
    final cy = bounds.center.dy;
    var w = bounds.width;
    var h = bounds.height;
    if (w / h > aspect) {
      w = h * aspect;
    } else {
      h = w / aspect;
    }
    return Rect.fromCenter(center: Offset(cx, cy), width: w, height: h);
  }

  void _selectAspect(double? aspect) {
    setState(() {
      _lockedAspect = aspect;
      if (aspect == null) return;
      _crop = _fitCropToAspect(_dispRect, aspect);
    });
  }

  Future<void> _apply() async {
    if (_saving || _dispRect.isEmpty || _crop.isEmpty) return;
    setState(() => _saving = true);
    try {
      final nx1 = ((_crop.left - _dispRect.left) / _dispRect.width).clamp(0.0, 1.0);
      final ny1 = ((_crop.top - _dispRect.top) / _dispRect.height).clamp(0.0, 1.0);
      final nx2 = ((_crop.right - _dispRect.left) / _dispRect.width).clamp(0.0, 1.0);
      final ny2 = ((_crop.bottom - _dispRect.top) / _dispRect.height).clamp(0.0, 1.0);

      final src = Rect.fromLTWH(
        nx1 * _imgW,
        ny1 * _imgH,
        (nx2 - nx1) * _imgW,
        (ny2 - ny1) * _imgH,
      );
      final outW = math.max(1, src.width.round());
      final outH = math.max(1, src.height.round());

      final codec = await ui.instantiateImageCodec(widget.bytes);
      final frame = await codec.getNextFrame();
      final img = frame.image;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawImageRect(
        img,
        src,
        Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      final pic = recorder.endRecording();
      final out = await pic.toImage(outW, outH);
      final data = await out.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      out.dispose();
      pic.dispose();
      codec.dispose();

      final bytes = data?.buffer.asUint8List();
      if (bytes == null || bytes.isEmpty) {
        setState(() => _saving = false);
        return;
      }
      if (mounted) {
        Navigator.of(context).pop(_CropResult(bytes, outW / outH));
      }
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _dragCorner(int corner, DragUpdateDetails d, Rect bounds) {
    const minSize = 64.0;
    var l = _crop.left;
    var t = _crop.top;
    var r = _crop.right;
    var b = _crop.bottom;

    if (corner == 0) {
      l = (l + d.delta.dx).clamp(bounds.left, r - minSize);
      t = (t + d.delta.dy).clamp(bounds.top, b - minSize);
    } else if (corner == 1) {
      r = (r + d.delta.dx).clamp(l + minSize, bounds.right);
      t = (t + d.delta.dy).clamp(bounds.top, b - minSize);
    } else if (corner == 2) {
      l = (l + d.delta.dx).clamp(bounds.left, r - minSize);
      b = (b + d.delta.dy).clamp(t + minSize, bounds.bottom);
    } else {
      r = (r + d.delta.dx).clamp(l + minSize, bounds.right);
      b = (b + d.delta.dy).clamp(t + minSize, bounds.bottom);
    }

    var next = Rect.fromLTRB(l, t, r, b);
    if (_lockedAspect != null) {
      final aspect = _lockedAspect!;
      if (corner == 0) {
        next = Rect.fromLTRB(next.right - next.height * aspect, next.bottom - next.height, next.right, next.bottom);
      } else if (corner == 1) {
        next = Rect.fromLTRB(next.left, next.bottom - next.width / aspect, next.left + next.width, next.bottom);
      } else if (corner == 2) {
        next = Rect.fromLTRB(next.right - next.height * aspect, next.top, next.right, next.top + next.height);
      } else {
        next = Rect.fromLTRB(next.left, next.top, next.left + next.height * aspect, next.top + next.height);
      }
      if (next.left < bounds.left ||
          next.top < bounds.top ||
          next.right > bounds.right ||
          next.bottom > bounds.bottom ||
          next.width < minSize ||
          next.height < minSize) {
        return;
      }
    }
    setState(() => _crop = next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Crop',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        actions: [
          TextButton(
            onPressed: _saving ? null : _apply,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Done',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: !_ready
          ? const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white54),
            )
          : Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final cw = constraints.maxWidth;
                        final ch = constraints.maxHeight;
                        final scale =
                            math.min(cw / _imgW, ch / _imgH);
                        final dw = _imgW * scale;
                        final dh = _imgH * scale;
                        final dx = (cw - dw) / 2;
                        final dy = (ch - dh) / 2;
                        _dispRect = Rect.fromLTWH(dx, dy, dw, dh);

                        if (_crop.isEmpty) {
                          _crop = _dispRect;
                        } else {
                          _crop = Rect.fromLTRB(
                            _crop.left.clamp(_dispRect.left, _dispRect.right - 64),
                            _crop.top.clamp(_dispRect.top, _dispRect.bottom - 64),
                            _crop.right.clamp(_dispRect.left + 64, _dispRect.right),
                            _crop.bottom.clamp(_dispRect.top + 64, _dispRect.bottom),
                          );
                        }

                        Widget handle(int corner) {
                          const s = 34.0;
                          final pos = [
                            _crop.topLeft,
                            _crop.topRight,
                            _crop.bottomLeft,
                            _crop.bottomRight,
                          ][corner];
                          return Positioned(
                            left: pos.dx - s / 2,
                            top: pos.dy - s / 2,
                            width: s,
                            height: s,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanUpdate: (d) =>
                                  _dragCorner(corner, d, _dispRect),
                              child: Center(
                                child: Container(
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(4),
                                    boxShadow: const [
                                      BoxShadow(
                                          color: Colors.black54, blurRadius: 4)
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }

                        return Stack(
                          children: [
                            Positioned(
                              left: dx,
                              top: dy,
                              width: dw,
                              height: dh,
                              child: Image.memory(widget.bytes,
                                  fit: BoxFit.fill),
                            ),
                            Positioned.fill(
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: _CropOverlayPainter(_crop),
                                ),
                              ),
                            ),
                            Positioned(
                              left: _crop.left,
                              top: _crop.top,
                              width: _crop.width,
                              height: _crop.height,
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onPanUpdate: (d) {
                                  var nx = _crop.left + d.delta.dx;
                                  var ny = _crop.top + d.delta.dy;
                                  nx = nx.clamp(
                                      _dispRect.left,
                                      _dispRect.right - _crop.width);
                                  ny = ny.clamp(
                                      _dispRect.top,
                                      _dispRect.bottom - _crop.height);
                                  setState(() {
                                    _crop = Rect.fromLTWH(
                                        nx, ny, _crop.width, _crop.height);
                                  });
                                },
                              ),
                            ),
                            handle(0),
                            handle(1),
                            handle(2),
                            handle(3),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Row(
                    children: [
                      _aspectChip('Free', null),
                      const SizedBox(width: 8),
                      _aspectChip('Original', _imgRatio),
                      const SizedBox(width: 8),
                      _aspectChip('1:1', 1.0),
                      const SizedBox(width: 8),
                      _aspectChip('4:5', 4 / 5),
                      const SizedBox(width: 8),
                      _aspectChip('16:9', 16 / 9),
                      const SizedBox(width: 8),
                      _aspectChip('9:16', 9 / 16),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _aspectChip(String label, double? aspect) {
    final on = _lockedAspect == aspect;
    return GestureDetector(
      onTap: () => _selectAspect(aspect),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: on ? Colors.white : const Color(0xFF161616),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? Colors.white : _line),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: on ? Colors.black : Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _CropOverlayPainter extends CustomPainter {
  _CropOverlayPainter(this.crop);
  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) {
    final dim = Paint()..color = Colors.black54;
    final path = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRect(crop)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, dim);

    final border = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawRect(crop, border);

    final grid = Paint()
      ..color = Colors.white30
      ..strokeWidth = 0.8;
    for (var i = 1; i < 3; i++) {
      final x = crop.left + crop.width * i / 3;
      final y = crop.top + crop.height * i / 3;
      canvas.drawLine(Offset(x, crop.top), Offset(x, crop.bottom), grid);
      canvas.drawLine(Offset(crop.left, y), Offset(crop.right, y), grid);
    }
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter old) => old.crop != crop;
}