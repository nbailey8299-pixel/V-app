import 'dart:async';
import 'dart:io' show Directory;
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import '../v_image_crop.dart';
import '../v_media_fast.dart';
import '../widgets/auth_kit.dart' show showAuthError;

const _grey = Color(0xFF8A939D);
const _dark = Color(0xFF111820);
const _border = Color(0xFF303943);
const _blue = Color(0xFF39B9FF);

class _Pic {
  _Pic({
    required this.origBytes,
    required this.origRatio,
    required this.bytes,
    required this.ratio,
  });
  final Uint8List origBytes;
  final double origRatio;
  Uint8List bytes;
  double ratio;
}

class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({super.key, this.communityId, this.communityName});

  final String? communityId;
  final String? communityName;

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  final _sb = Supabase.instance.client;
  final _picker = ImagePicker();
  final _text = TextEditingController();
  final List<_Pic> _pics = [];
  final _rec = AudioRecorder();

  double? _cropTarget;

  List<String> _gameTags = [];
  Uint8List? _audio;
  String _audioName = '';
  String _audioExt = 'm4a';
  bool _recording = false;
  int _seconds = 0;
  Timer? _timer;

  bool _posting = false;
  String _name = '';
  String? _avatar;
  Map<String, dynamic>? _meProfile;
  String? _communityId;
  String? _communityName;

  @override
  void initState() {
    super.initState();
    _communityId = widget.communityId;
    _communityName = widget.communityName;
    _loadMe();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _rec.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _loadMe() async {
    try {
      final p = await _sb
          .from('profiles')
          .select(
              'display_name, username, avatar_url, account_type, is_verified, paid_verified_until')
          .eq('id', _sb.auth.currentUser!.id)
          .maybeSingle();
      if (p == null || !mounted) return;
      setState(() {
        _meProfile = Map<String, dynamic>.from(p);
        _name = (p['display_name'] ?? p['username'] ?? '').toString();
        _avatar = p['avatar_url']?.toString();
      });
    } catch (_) {}
  }

  bool get _ok =>
      !_posting &&
      !_recording &&
      (_text.text.trim().isNotEmpty || _pics.isNotEmpty || _audio != null);

  Future<void> _addPhotos() async {
    final room = 4 - _pics.length;
    if (room <= 0) {
      showAuthError(context, 'You can add up to 4 photos.');
      return;
    }
    try {
      final files = await _picker.pickMultiImage(
        maxWidth: 1280,
        imageQuality: 72,
      );
      for (final f in files.take(room)) {
        final orig = await f.readAsBytes();
        final origRatio = await vImageRatio(orig);
        var bytes = orig;
        var ratio = origRatio;
        if (_cropTarget != null) {
          bytes = await vCropCenter(orig, _cropTarget!);
          ratio = _cropTarget!;
        }
        if (!mounted) return;
        setState(() => _pics.add(_Pic(
              origBytes: orig,
              origRatio: origRatio,
              bytes: bytes,
              ratio: ratio,
            )));
      }
    } catch (_) {
      if (mounted) showAuthError(context, 'Could not open your photos.');
    }
  }

  Future<void> _setCrop(double? target) async {
    setState(() => _cropTarget = target);
    if (_pics.isEmpty) return;
    final updated = <_Pic>[];
    for (final p in _pics) {
      if (target == null) {
        updated.add(_Pic(
          origBytes: p.origBytes,
          origRatio: p.origRatio,
          bytes: p.origBytes,
          ratio: p.origRatio,
        ));
      } else {
        final b = await vCropCenter(p.origBytes, target);
        updated.add(_Pic(
          origBytes: p.origBytes,
          origRatio: p.origRatio,
          bytes: b,
          ratio: target,
        ));
      }
    }
    if (mounted) {
      setState(() {
        _pics
          ..clear()
          ..addAll(updated);
      });
    }
  }

  static const _maxAudio = 10 * 1024 * 1024;
  static const _types = {
    'm4a': 'audio/mp4',
    'mp3': 'audio/mpeg',
    'aac': 'audio/aac',
    'wav': 'audio/wav',
    'ogg': 'audio/ogg',
    'webm': 'audio/webm',
  };

  Future<void> _toggleRecord() async {
    try {
      if (_recording) {
        _timer?.cancel();
        final path = await _rec.stop();
        if (path == null) return;
        final bytes = await XFile(path).readAsBytes();
        if (!mounted) return;
        setState(() {
          _recording = false;
          _audio = bytes;
          _audioName = 'Voice note';
        });
        return;
      }
      if (!await _rec.hasPermission()) {
        if (mounted) showAuthError(context, 'Allow the microphone first.');
        return;
      }
      final opus = kIsWeb && await _rec.isEncoderSupported(AudioEncoder.opus);
      _audioExt = opus ? 'webm' : 'm4a';
      await _rec.start(
        RecordConfig(encoder: opus ? AudioEncoder.opus : AudioEncoder.aacLc),
        path: kIsWeb
            ? ''
            : '${Directory.systemTemp.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
      );
      if (!mounted) return;
      setState(() {
        _recording = true;
        _seconds = 0;
        _audio = null;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _seconds++);
        if (_seconds >= 60) _toggleRecord();
      });
    } catch (_) {
      _timer?.cancel();
      if (!mounted) return;
      setState(() => _recording = false);
      showAuthError(context, 'Could not record.');
    }
  }

  Future<void> _pickMusic() async {
    if (_recording) return;
    try {
      final f = await openFile(acceptedTypeGroups: [
        XTypeGroup(
          label: 'audio',
          extensions: _types.keys.toList(),
          mimeTypes: _types.values.toList(),
        ),
      ]);
      if (f == null) return;
      final ext = f.name.split('.').last.toLowerCase();
      if (!_types.containsKey(ext)) {
        if (mounted) showAuthError(context, 'Pick an mp3, m4a or wav file.');
        return;
      }
      final bytes = await f.readAsBytes();
      if (!mounted) return;
      if (bytes.length > _maxAudio) {
        showAuthError(context, 'Keep the audio under 10 MB.');
        return;
      }
      setState(() {
        _audio = bytes;
        _audioExt = ext;
        _audioName = f.name.substring(0, f.name.length - ext.length - 1);
      });
    } catch (_) {
      if (mounted) showAuthError(context, 'Could not open that file.');
    }
  }

  Future<void> _pickGame() async {
    List<String> options = [];
    try {
      final rows = await _sb.from('games').select('name').order('name');
      options = [for (final r in rows) r['name'].toString()];
    } catch (_) {}
    if (options.isEmpty) {
      options = [
        'Call of Duty',
        'Fortnite',
        'GTA 6',
        'Minecraft',
        'EA FC',
        'Valorant',
        'PUBG',
        'Free Fire',
      ];
    }
    final selected = <String>{..._gameTags};
    if (!mounted) return;
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      backgroundColor: _dark,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setLocal) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Tag Game (up to 3)',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final g in options)
                      CheckboxListTile(
                        activeColor: _blue,
                        checkColor: Colors.black,
                        value: selected.contains(g),
                        title:
                            Text(g, style: const TextStyle(color: Colors.white)),
                        onChanged: (v) {
                          setLocal(() {
                            if (v == true) {
                              if (selected.length < 3) selected.add(g);
                            } else {
                              selected.remove(g);
                            }
                          });
                        },
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _blue,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () => Navigator.of(sheet).pop(selected.toList()),
                    child: const Text('Done'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() => _gameTags = result);
    }
  }

  Future<void> _post() async {
    if (_posting) return;
    setState(() => _posting = true);
    try {
      final uid = _sb.auth.currentUser!.id;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final optimisticId = 'local_post_$stamp';
      final localPaths = <String>[];
      final ratios = <double>[];
      for (final p in _pics) {
        final mime = VMediaCache.detectMime(p.bytes);
        final ext = VMediaCache.extForMime(mime, fallback: 'jpg');
        final lp = await VMediaCache.saveBytes(p.bytes, ext: ext);
        localPaths.add(lp);
        ratios.add(double.parse(p.ratio.toStringAsFixed(3)));
      }

      String? localAudioPath;
      final audio = _audio;
      if (audio != null) {
        localAudioPath = await VMediaCache.saveBytes(audio, ext: _audioExt);
      }

      final body = _text.text.trim();
      final profileMap = <String, dynamic>{
        if (_meProfile != null) ...Map<String, dynamic>.from(_meProfile!),
        'id': uid,
        'display_name': _name,
        'avatar_url': _avatar,
      };
      final optimistic = <String, dynamic>{
        'id': optimisticId,
        '_local_id': optimisticId,
        '_pending': true,
        'author_id': uid,
        'body': body.isEmpty ? null : body,
        'image_urls': localPaths,
        'image_ratios': ratios,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'game_tags': _gameTags,
        'community_id': _communityId,
        'liked': false,
        'like_count': 0,
        'comment_count': 0,
        'profiles': profileMap,
        if (_communityId != null)
          'communities': {
            'id': _communityId,
            'name': _communityName ?? 'Community',
            'is_verified': false,
          },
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
          'game_tags': _gameTags,
          'community_id': _communityId,
          'photo_bucket': 'post-images',
          'audio_local_path': localAudioPath,
          'audio_ext': _audioExt,
          'audio_mime': _types[_audioExt] ?? 'audio/mp4',
          'audio_name': _audioName,
          'author_profile': profileMap,
        },
      );
      unawaited(VMediaOutbox.flush());
      if (!mounted) return;
      setState(() => _posting = false);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _posting = false);
        showAuthError(context, 'Could not prepare post: $e');
      }
    }
  }

  Future<void> _pickCommunity() async {
    try {
      final rows = await _sb
          .from('community_members')
          .select('role, communities(id, name)')
          .eq('user_id', _sb.auth.currentUser!.id)
          .eq('status', 'active')
          .or('role.eq.owner,role.eq.admin');

      final list = [
        for (final r in rows)
          if (r['communities'] != null)
            Map<String, dynamic>.from(r['communities'] as Map),
      ];

      if (!mounted) return;
      if (list.isEmpty) {
        showAuthError(context, 'You are not an admin of any community.');
        return;
      }

      final picked = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        backgroundColor: _dark,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 14),
              const Text(
                'Post as',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              ListTile(
                leading: const Icon(Icons.person, color: _grey),
                title: const Text('Yourself',
                    style: TextStyle(color: Colors.white)),
                trailing: _communityId == null
                    ? const Icon(Icons.check, color: _blue)
                    : null,
                onTap: () => Navigator.of(sheet).pop(<String, dynamic>{}),
              ),
              for (final c in list)
                ListTile(
                  leading: const Icon(Icons.hub_rounded, color: _grey),
                  title: Text(c['name'].toString(),
                      style: const TextStyle(color: Colors.white)),
                  trailing: _communityId == c['id'].toString()
                      ? const Icon(Icons.check, color: _blue)
                      : null,
                  onTap: () => Navigator.of(sheet).pop(c),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );

      if (picked == null) return;
      setState(() {
        _communityId = picked['id']?.toString();
        _communityName = picked['name']?.toString();
      });
    } catch (_) {
      if (mounted) showAuthError(context, 'Could not load your communities.');
    }
  }

  Widget _pill({
    required IconData icon,
    required String label,
    bool dropdown = false,
  }) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: _dark,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: _grey, size: 17),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFC2CAD3),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (dropdown) ...[
            const SizedBox(width: 7),
            const Icon(Icons.keyboard_arrow_down, color: _grey, size: 18),
          ],
        ],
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
          color: on ? _blue.withAlpha(40) : _dark,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? _blue : _border),
        ),
        child: Text(label,
            style: TextStyle(color: on ? _blue : _grey, fontSize: 12)),
      ),
    );
  }

  Widget _thumb(int i) {
    return Padding(
      padding: const EdgeInsets.only(left: 10),
      child: SizedBox(
        width: 78,
        height: 78,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(_pics[i].bytes, fit: BoxFit.cover),
              ),
            ),
            Positioned(
              top: -6,
              right: -6,
              child: GestureDetector(
                onTap: () => setState(() => _pics.removeAt(i)),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: Colors.black,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child:
                      const Icon(Icons.close, size: 14, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addMedia() {
    return GestureDetector(
      onTap: _addPhotos,
      child: CustomPaint(
        painter: _DashedBorderPainter(),
        child: Container(
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            color: _dark,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.photo_library_outlined,
                  color: Color(0xFFB5C0CA), size: 28),
              SizedBox(height: 6),
              Text('Add media', style: TextStyle(color: _grey, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080B10),
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 52,
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon:
                        const Icon(Icons.close, color: Colors.white, size: 27),
                  ),
                  const Expanded(
                    child: Center(
                      child: Text(
                        'Create Post',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: _ok ? _post : null,
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _ok
                            ? const Color(0xFF34404B)
                            : const Color(0xFF202932),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: const Color(0xFF46525E)),
                      ),
                      child: _posting
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : Text(
                              'Post',
                              style: TextStyle(
                                color:
                                    _ok ? Colors.white : const Color(0xFF9BA6B0),
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 1),
                ],
              ),
            ),
            Container(height: 1, color: const Color(0xFF20252D)),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: _blue, width: 1.5),
                          ),
                          child: ClipOval(
                            child: Container(
                              color: const Color(0xFF202832),
                              child: (_avatar != null && _avatar!.isNotEmpty)
                                  ? VMediaImage(_avatar!,
                                      width: 48,
                                      height: 48,
                                      fit: BoxFit.cover,
                                      backgroundColor:
                                          const Color(0xFF202832),
                                      errorIcon: Icons.person)
                                  : const Icon(Icons.person,
                                      color: _grey, size: 30),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _name.isEmpty ? 'You' : _name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _pill(
                                        icon: Icons.public,
                                        label: 'Public',
                                        dropdown: true),
                                    const SizedBox(width: 8),
                                    GestureDetector(
                                      onTap: _pickCommunity,
                                      child: _pill(
                                        icon: Icons.hub_rounded,
                                        label: _communityName ?? 'No community',
                                        dropdown: true,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),
                    Container(
                      height: 206,
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10171F),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: const Color(0xFF303943), width: 1),
                      ),
                      child: TextField(
                        controller: _text,
                        autofocus: true,
                        maxLines: null,
                        expands: true,
                        maxLength: 2000,
                        textAlignVertical: TextAlignVertical.top,
                        cursorColor: _blue,
                        onChanged: (_) => setState(() {}),
                        buildCounter: (context,
                                {required currentLength,
                                required isFocused,
                                maxLength}) =>
                            null,
                        style: const TextStyle(color: Colors.white, fontSize: 18),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          hintText: 'Wagwan?',
                          hintStyle: TextStyle(color: _grey, fontSize: 18),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          GestureDetector(
                            onTap: _pickGame,
                            child: _pill(
                              icon: Icons.sell,
                              label: _gameTags.isEmpty
                                  ? 'Tag Game'
                                  : _gameTags.join(', '),
                              dropdown: true,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _pill(icon: Icons.people, label: 'Tag Friends'),
                          const SizedBox(width: 8),
                          _pill(icon: Icons.location_on, label: 'Location'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      height: 88,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        clipBehavior: Clip.none,
                        children: [
                          if (_pics.length < 4) _addMedia(),
                          for (var i = 0; i < _pics.length; i++) _thumb(i),
                        ],
                      ),
                    ),
                    if (_pics.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 6, children: [
                        _ratioChip('Original', null),
                        _ratioChip('4:5', 4 / 5),
                        _ratioChip('1:1', 1.0),
                        _ratioChip('16:9', 16 / 9),
                      ]),
                    ],
                    const SizedBox(height: 14),
                    Row(children: [
                      GestureDetector(
                        onTap: _toggleRecord,
                        child: _pill(
                          icon: _recording ? Icons.stop : Icons.mic,
                          label: _recording
                              ? 'Stop  ${_seconds}s'
                              : 'Voice note',
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _pickMusic,
                        child: _pill(icon: Icons.music_note, label: 'Music'),
                      ),
                    ]),
                    if (_audio != null)
                      Row(children: [
                        const Icon(Icons.audiotrack, color: _blue, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_audioName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white)),
                        ),
                        IconButton(
                          onPressed: () => setState(() => _audio = null),
                          icon: const Icon(Icons.close, color: _grey),
                        ),
                      ]),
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

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF46525E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.6, 0.6, size.width - 1.2, size.height - 1.2),
      const Radius.circular(10),
    );
    final path = Path()..addRRect(rect);
    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final end = (distance + 6).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += 10;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) => false;
}