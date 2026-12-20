import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../v_image_crop.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);
const _line = Color(0xFF2A2A2A);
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

  XFile? _file;
  Uint8List? _origBytes;
  Uint8List? _bytes;
  double? _ratio;
  double? _cropTarget;
  bool _isVideo = false;
  VideoPlayerController? _video;
  bool _posting = false;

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
      ));
  }

  void _dropOld(VideoPlayerController? old) {
    if (old == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  Future<void> _pickPhoto() async {
    final f = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1080,
      imageQuality: 82,
    );
    if (f == null) return;
    final orig = await f.readAsBytes();
    final origRatio = await vImageRatio(orig);
    var bytes = orig;
    var ratio = origRatio;
    if (_cropTarget != null) {
      bytes = await vCropCenter(orig, _cropTarget!);
      ratio = _cropTarget!;
    }
    final old = _video;
    setState(() {
      _file = f;
      _origBytes = orig;
      _bytes = bytes;
      _ratio = ratio;
      _isVideo = false;
      _video = null;
    });
    _dropOld(old);
  }

  Future<void> _setCrop(double? target) async {
    if (_isVideo || _origBytes == null) return;
    setState(() => _cropTarget = target);
    if (target == null) {
      final r = await vImageRatio(_origBytes!);
      if (!mounted) return;
      setState(() {
        _bytes = _origBytes;
        _ratio = r;
      });
    } else {
      final b = await vCropCenter(_origBytes!, target);
      if (!mounted) return;
      setState(() {
        _bytes = b;
        _ratio = target;
      });
    }
  }

  Future<void> _pickVideo() async {
    final f = await _picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: _maxVideoSeconds),
    );
    if (f == null) return;
    if (await f.length() > _maxBytes) {
      _snack('That video is too big. Keep it under 25 MB.');
      return;
    }
    final c = VideoPlayerController.networkUrl(Uri.parse(f.path));
    try {
      await c.initialize();
    } catch (_) {
      await c.dispose();
      _snack('Could not open that video.');
      return;
    }
    if (c.value.duration.inSeconds > _maxVideoSeconds) {
      await c.dispose();
      _snack('Videos can be up to $_maxVideoSeconds seconds.');
      return;
    }
    c.setLooping(true);
    c.play();
    final old = _video;
    setState(() {
      _file = f;
      _origBytes = null;
      _bytes = null;
      _ratio = c.value.aspectRatio;
      _cropTarget = null;
      _isVideo = true;
      _video = c;
    });
    _dropOld(old);
  }

  static const _allowed = {
    'image/jpeg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp',
    'video/mp4': 'mp4',
    'video/quicktime': 'mov',
    'video/webm': 'webm',
  };

  Future<void> _post() async {
    final f = _file;
    if (f == null || _posting) return;
    setState(() => _posting = true);
    try {
      final me = _sb.auth.currentUser!.id;
      final bytes = _isVideo ? await f.readAsBytes() : _bytes!;
      if (bytes.length > _maxBytes) {
        _snack('That file is too big. Keep it under 25 MB.');
        return;
      }
      var mime = f.mimeType ?? '';
      if (!_allowed.containsKey(mime)) {
        mime = _isVideo ? 'video/mp4' : 'image/png';
      }
      final path =
          '$me/${DateTime.now().millisecondsSinceEpoch}.${_allowed[mime]}';
      await _sb.storage.from('status-media').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mime),
          );
      final url = _sb.storage.from('status-media').getPublicUrl(path);
      final cap = _caption.text.trim();
      await _sb.from('statuses').insert({
        'author_id': me,
        'media_url': url,
        'media_type': _isVideo ? 'video' : 'image',
        'caption': cap.isEmpty ? null : cap,
        'media_ratio': _ratio,
      });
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

  Widget _pickButton(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 130,
          decoration: BoxDecoration(
            color: _dark,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _line),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: Colors.white, size: 34),
            const SizedBox(height: 10),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 15)),
          ]),
        ),
      ),
    );
  }

  Widget _ratioChip(String label, double? value) {
    final on = _cropTarget == value;
    return GestureDetector(
      onTap: () => _setCrop(value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: on ? Colors.white : _dark,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? Colors.white : _line),
        ),
        child: Text(label,
            style: TextStyle(
                color: on ? Colors.black : _grey, fontSize: 12)),
      ),
    );
  }

  Widget _preview() {
    if (_file == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Row(children: [
            _pickButton(Icons.photo_outlined, 'Photo', _pickPhoto),
            const SizedBox(width: 14),
            _pickButton(Icons.videocam_outlined, 'Video', _pickVideo),
          ]),
          const SizedBox(height: 16),
          const Text(
              'Your status disappears after 24 hours.\nVideos can be up to 30 seconds.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _grey, fontSize: 13, height: 1.4)),
        ]),
      );
    }
    final v = _video;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          color: _dark,
          width: double.infinity,
          child: _isVideo && v != null
              ? GestureDetector(
                  onTap: () => setState(() {
                    v.value.isPlaying ? v.pause() : v.play();
                  }),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: v.value.aspectRatio,
                      child: VideoPlayer(v),
                    ),
                  ),
                )
              : Image.memory(_bytes!, fit: BoxFit.contain),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasFile = _file != null;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Row(children: [
              IconButton(
                onPressed: () => Navigator.of(context).pop(false),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
              const Expanded(
                child: Center(
                  child: Text('New status',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(width: 48),
            ]),
          ),
          Expanded(child: _preview()),
          if (hasFile && !_isVideo)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Wrap(spacing: 8, children: [
                _ratioChip('Original', null),
                _ratioChip('9:16', 9 / 16),
                _ratioChip('1:1', 1.0),
                _ratioChip('16:9', 16 / 9),
              ]),
            ),
          if (hasFile)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(children: [
                TextButton.icon(
                  onPressed: _posting ? null : _pickPhoto,
                  icon: const Icon(Icons.photo_outlined,
                      color: Colors.white, size: 20),
                  label: const Text('Photo', style: TextStyle(color: Colors.white)),
                ),
                TextButton.icon(
                  onPressed: _posting ? null : _pickVideo,
                  icon: const Icon(Icons.videocam_outlined,
                      color: Colors.white, size: 20),
                  label: const Text('Video', style: TextStyle(color: Colors.white)),
                ),
              ]),
            ),
          if (hasFile)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _caption,
                    maxLength: 200,
                    cursorColor: Colors.white,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Add a caption',
                      hintStyle: const TextStyle(color: _grey),
                      counterText: '',
                      filled: true,
                      fillColor: _dark,
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: _line),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: _line),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: Colors.white),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: _posting ? null : _post,
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: _posting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.black))
                        : const Text('Post',
                            style: TextStyle(
                                color: Colors.black,
                                fontSize: 16,
                                fontWeight: FontWeight.w600)),
                  ),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}