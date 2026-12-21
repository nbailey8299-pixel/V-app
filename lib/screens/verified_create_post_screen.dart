import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../offline_cache.dart';
import '../v_media_fast.dart';
import 'home_widgets.dart' show VAvatar;
import 'verified_badge.dart';

const _panel = Color(0xFF0E0F13);
const _line = Color(0xFF1B1D24);
const _grey = Color(0xFF8A8A8A);
const _postBlue = Color(0xFF2F80ED);

const _maxVideoBytes = 50 * 1024 * 1024;
const _maxVideoMinutes = 5;

String _dur(Duration d) {
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '${d.inMinutes}:$s';
}

class VerifiedCreatePostScreen extends StatefulWidget {
  const VerifiedCreatePostScreen({super.key});

  @override
  State<VerifiedCreatePostScreen> createState() =>
      _VerifiedCreatePostScreenState();
}

class _VerifiedCreatePostScreenState extends State<VerifiedCreatePostScreen> {
  final _sb = Supabase.instance.client;
  final _text = TextEditingController();

  Map<String, dynamic>? _me;

  final List<Uint8List> _photos = [];
  final List<double> _ratios = [];

  File? _video;
  VideoPlayerController? _vc;

  bool _posting = false;

  @override
  void initState() {
    super.initState();
    _loadMe();
  }

  @override
  void dispose() {
    _text.dispose();
    _vc?.dispose();
    super.dispose();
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

  Future<void> _loadMe() async {
    try {
      final uid = _sb.auth.currentUser?.id;
      if (uid == null) return;

      final me = await _sb
          .from('profiles')
          .select(
              'display_name, username, avatar_url, account_type, is_verified, paid_verified_until')
          .eq('id', uid)
          .maybeSingle();

      if (mounted && me != null) {
        setState(() => _me = Map<String, dynamic>.from(me));
      }
    } catch (_) {}
  }

  bool get _hasContent =>
      _text.text.trim().isNotEmpty || _photos.isNotEmpty || _video != null;

  Future<void> _pickMedia() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.photo_outlined, color: Colors.white),
              title: const Text('Photos',
                  style: TextStyle(color: Colors.white)),
              subtitle: const Text('Up to 4',
                  style: TextStyle(color: _grey, fontSize: 12)),
              onTap: () => Navigator.of(sheet).pop('photos'),
            ),
            ListTile(
              leading:
                  const Icon(Icons.videocam_outlined, color: Colors.white),
              title: const Text('Video',
                  style: TextStyle(color: Colors.white)),
              subtitle: const Text('One video, up to 50 MB and 5 minutes',
                  style: TextStyle(color: _grey, fontSize: 12)),
              onTap: () => Navigator.of(sheet).pop('video'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (choice == 'photos') await _pickPhotos();
    if (choice == 'video') await _pickVideo();
  }

  Future<double> _ratioOf(Uint8List bytes) async {
    try {
      final img = await decodeImageFromList(bytes);
      final r = img.width / img.height;
      img.dispose();
      return r;
    } catch (_) {
      return 1.0;
    }
  }

  Future<void> _pickPhotos() async {
    try {
      if (_video != null) _clearVideo();

      final room = 4 - _photos.length;
      if (room <= 0) {
        _toast('You can add up to 4 photos');
        return;
      }

      final picker = ImagePicker();
      List<XFile> files;

      if (room == 1) {
        final one = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1280,
          imageQuality: 72,
        );
        files = one == null ? [] : [one];
      } else {
        files =
            await picker.pickMultiImage(maxWidth: 1280, imageQuality: 72);
      }

      for (final f in files.take(room)) {
        final bytes = await f.readAsBytes();
        final r = await _ratioOf(bytes);
        _photos.add(bytes);
        _ratios.add(r);
      }

      if (mounted) setState(() {});
    } catch (_) {
      _toast('Could not open your photos.');
    }
  }

  void _clearVideo() {
    _vc?.dispose();
    _vc = null;
    _video = null;
  }

  Future<void> _pickVideo() async {
    try {
      final x = await ImagePicker().pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(minutes: _maxVideoMinutes),
      );
      if (x == null) return;

      final file = File(x.path);

      if (await file.length() > _maxVideoBytes) {
        _toast('That video is too big. The limit is 50 MB.');
        return;
      }

      final c = VideoPlayerController.file(file);
      await c.initialize();

      if (c.value.duration > const Duration(minutes: _maxVideoMinutes)) {
        await c.dispose();
        _toast('That video is too long. The limit is 5 minutes.');
        return;
      }

      _photos.clear();
      _ratios.clear();
      _clearVideo();

      if (!mounted) {
        await c.dispose();
        return;
      }

      setState(() {
        _video = file;
        _vc = c;
      });
    } catch (_) {
      _toast('Could not open that video.');
    }
  }

  void _insert(String s) {
    final sel = _text.selection;
    final t = _text.text;
    final start = sel.isValid ? sel.start : t.length;
    final end = sel.isValid ? sel.end : t.length;

    _text.value = TextEditingValue(
      text: t.replaceRange(start, end, s),
      selection: TextSelection.collapsed(offset: start + s.length),
    );
  }

  String _videoMime(String path) {
    final p = path.toLowerCase();
    if (p.endsWith('.mov')) return 'video/quicktime';
    if (p.endsWith('.webm')) return 'video/webm';
    if (p.endsWith('.3gp')) return 'video/3gpp';
    return 'video/mp4';
  }

  Future<void> _post() async {
    if (_posting || !_hasContent) return;
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return;

    setState(() => _posting = true);

    try {
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final optimisticId = 'local_post_$stamp';
      final localPaths = <String>[];
      final ratios = <double>[];
      for (var i = 0; i < _photos.length; i++) {
        final mime = VMediaCache.detectMime(_photos[i]);
        final ext = VMediaCache.extForMime(mime, fallback: 'jpg');
        final lp = await VMediaCache.saveBytes(_photos[i], ext: ext);
        localPaths.add(lp);
        ratios.add(_ratios[i]);
      }

      String? localVideoPath;
      String videoMime = 'video/mp4';
      String videoExt = 'mp4';
      if (_video != null) {
        final name = _video!.path.split('/').last;
        videoExt =
            name.contains('.') ? name.split('.').last.toLowerCase() : 'mp4';
        videoMime = _videoMime(name);
        localVideoPath = await VMediaCache.saveFile(_video!, ext: videoExt);
      }

      final body = _text.text.trim();
      final profileMap = <String, dynamic>{
        if (_me != null) ...Map<String, dynamic>.from(_me!),
        'id': uid,
      };
      final optimistic = <String, dynamic>{
        'id': optimisticId,
        '_local_id': optimisticId,
        '_pending': true,
        'author_id': uid,
        'body': body,
        'image_urls': localPaths,
        'image_ratios': ratios,
        if (localVideoPath != null) 'video_url': localVideoPath,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'liked': false,
        'like_count': 0,
        'comment_count': 0,
        'profiles': profileMap,
      };
      await OfflineCache.prependToList('home_posts', optimistic, maxItems: 80);
      try {
        await OfflineCache.prependToList('profile_posts_$uid', optimistic,
            maxItems: 80);
      } catch (_) {}

      await OfflineCache.queueAction(
        type: 'post_media',
        payload: {
          'optimistic_id': optimisticId,
          'author_id': uid,
          'body': body,
          'image_local_paths': localPaths,
          'image_ratios': ratios,
          'photo_bucket': 'post-media',
          'video_local_path': localVideoPath,
          'video_mime': videoMime,
          'video_bucket': 'post-videos',
          'author_profile': profileMap,
        },
      );
      unawaited(VMediaOutbox.flush());
      if (!mounted) return;
      setState(() => _posting = false);
      Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _posting = false);
        _toast('Could not prepare post. Try again.');
      }
    }
  }

  Widget _topBar() {
    final ok = _hasContent && !_posting;

    return SizedBox(
      height: 60,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Text(
            'Create Post',
            style: TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.close, color: Colors.white, size: 26),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 14),
              child: GestureDetector(
                onTap: ok ? _post : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 26),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: ok ? _postBlue : const Color(0xFF22252E),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: _posting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Post',
                          style: TextStyle(
                            color: ok ? Colors.white : _grey,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _identity() {
    final me = _me;
    final name = (me?['display_name'] ?? me?['username'] ?? 'You').toString();
    final badge = verifiedBadgeFor(me, size: 20);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(
        children: [
          VAvatar(url: me?['avatar_url']?.toString(), size: 60),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 7),
                      badge,
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () => _toast('More audiences are coming soon'),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF2E313A)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.people_alt_rounded,
                            color: Colors.white, size: 19),
                        SizedBox(width: 8),
                        Text(
                          'Everyone',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(Icons.keyboard_arrow_down_rounded,
                            color: Colors.white, size: 20),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: const Color(0xFF14161B),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFF2A2C33)),
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFFB4B7C2), size: 21),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFFC9CBD3),
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chips() {
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _chip(Icons.photo_camera_outlined, 'Photo/Video', _pickMedia),
          _chip(Icons.music_note_outlined, 'Music',
              () => _toast('Music is coming soon')),
          _chip(Icons.local_offer_outlined, 'Tag',
              () => _toast('Tags are coming soon')),
          _chip(Icons.tag, 'Hashtag', () => _insert('#')),
          _chip(Icons.alternate_email, 'Mention', () => _insert('@')),
        ],
      ),
    );
  }

  Widget _photoPreview() {
    return SizedBox(
      height: 120,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _photos.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) => Stack(
          clipBehavior: Clip.none,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                _photos[i],
                width: 120,
                height: 120,
                fit: BoxFit.cover,
              ),
            ),
            Positioned(
              top: -6,
              right: -6,
              child: _xButton(() => setState(() {
                    _photos.removeAt(i);
                    _ratios.removeAt(i);
                  })),
            ),
          ],
        ),
      ),
    );
  }

  Widget _xButton(VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: Colors.black,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white38),
        ),
        child: const Icon(Icons.close, size: 16, color: Colors.white),
      ),
    );
  }

  Widget _videoPreview() {
    final c = _vc;

    if (c == null || !c.value.isInitialized) {
      return const SizedBox.shrink();
    }

    final r = c.value.aspectRatio.clamp(0.8, 1.78).toDouble();

    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: r,
            child: FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: c.value.size.width,
                height: c.value.size.height,
                child: VideoPlayer(c),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Center(
            child: Container(
              width: 58,
              height: 58,
              decoration: const BoxDecoration(
                color: Color(0x99000000),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 38,
              ),
            ),
          ),
        ),
        Positioned(
          left: 10,
          bottom: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0x99000000),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _dur(c.value.duration),
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ),
        Positioned(
          top: -6,
          right: -6,
          child: _xButton(() => setState(_clearVideo)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              decoration: const BoxDecoration(
                color: _panel,
                border: Border(bottom: BorderSide(color: _line)),
              ),
              child: Column(
                children: [
                  _topBar(),
                  Container(height: 1, color: _line),
                  _identity(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                    child: TextField(
                      controller: _text,
                      autofocus: true,
                      minLines: 3,
                      maxLines: 8,
                      maxLength: 2000,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        height: 1.3,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'What\u2019s on your mind?',
                        hintStyle: TextStyle(color: _grey, fontSize: 21),
                        counterText: '',
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                  _chips(),
                  const SizedBox(height: 14),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_photos.isNotEmpty) _photoPreview(),
                    if (_video != null) _videoPreview(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}