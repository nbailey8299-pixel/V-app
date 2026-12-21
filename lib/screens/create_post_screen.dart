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

const _grey = Color(0xFF8A93A3);
const _bg = Color(0xFF07090F);
const _panel = Color(0xFF0F121B);
const _border = Color(0xFF242938);
const _purple = Color(0xFF6D5DF6);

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
      backgroundColor: _panel,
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
                        activeColor: _purple,
                        checkColor: Colors.white,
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
                      backgroundColor: _purple,
                      foregroundColor: Colors.white,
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
        backgroundColor: _panel,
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
                    ? const Icon(Icons.check, color: _purple)
                    : null,
                onTap: () => Navigator.of(sheet).pop(<String, dynamic>{}),
              ),
              for (final c in list)
                ListTile(
                  leading: const Icon(Icons.hub_rounded, color: _grey),
                  title: Text(c['name'].toString(),
                      style: const TextStyle(color: Colors.white)),
                  trailing: _communityId == c['id'].toString()
                      ? const Icon(Icons.check, color: _purple)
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

  Widget _chip({
    required IconData icon,
    required String label,
    VoidCallback? onTap,
    Color iconColor = const Color(0xFFB8C0D4),
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: _border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: iconColor, size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _circleAction({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    String? badge,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withAlpha(36),
              shape: BoxShape.circle,
              border: Border.all(color: color.withAlpha(120)),
            ),
            child: Icon(icon, color: color, size: 21),
          ),
          if (badge != null)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF4D67),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ),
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
          color: on ? _purple.withAlpha(45) : _panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? _purple : _border),
        ),
        child: Text(label,
            style: TextStyle(
                color: on ? const Color(0xFFB9B2FF) : _grey,
                fontSize: 12.5,
                fontWeight: FontWeight.w500)),
      ),
    );
  }

  Widget _thumb(int i) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: SizedBox(
        width: 86,
        height: 86,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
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
                  child: const Icon(Icons.close, size: 14, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addPhotoCard() {
    return GestureDetector(
      onTap: _addPhotos,
      child: Container(
        width: 92,
        height: 92,
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border, width: 1.2),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.photo_library_outlined,
                color: Color(0xFFB8C0D4), size: 28),
            SizedBox(height: 7),
            Text('Add photos',
                style: TextStyle(color: _grey, fontSize: 12.5)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final charCount = _text.text.length;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            // Top bar
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 14),
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).pop(false),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          color: _panel,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close,
                            color: Colors.white, size: 22),
                      ),
                    ),
                  ),
                  const Expanded(
                    child: Center(
                      child: Text(
                        'Create Post',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: GestureDetector(
                      onTap: _ok ? _post : null,
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _ok ? _purple : const Color(0xFF1A1D28),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: _posting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : Text(
                                'Post',
                                style: TextStyle(
                                  color: _ok ? Colors.white : _grey,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Avatar + audience row
                    Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: const Color(0xFF7B6CFF), width: 2),
                          ),
                          child: ClipOval(
                            child: Container(
                              color: const Color(0xFF202532),
                              child: (_avatar != null && _avatar!.isNotEmpty)
                                  ? VMediaImage(_avatar!,
                                      width: 48,
                                      height: 48,
                                      fit: BoxFit.cover,
                                      backgroundColor:
                                          const Color(0xFF202532),
                                      errorIcon: Icons.person)
                                  : const Icon(Icons.person,
                                      color: _grey, size: 28),
                            ),
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: _pickCommunity,
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: _panel,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: _border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.public,
                                    color: Colors.white, size: 17),
                                const SizedBox(width: 8),
                                Text(
                                  _communityName ?? 'Public',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                const Icon(Icons.keyboard_arrow_down,
                                    color: Colors.white70, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Text box
                    Container(
                      height: 218,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D1018),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _border, width: 1.2),
                      ),
                      child: Column(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _text,
                              autofocus: true,
                              maxLines: null,
                              expands: true,
                              maxLength: 500,
                              textAlignVertical: TextAlignVertical.top,
                              cursorColor: const Color(0xFF7B6CFF),
                              onChanged: (_) => setState(() {}),
                              buildCounter: (context,
                                      {required currentLength,
                                      required isFocused,
                                      maxLength}) =>
                                  null,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 18.5),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                contentPadding: EdgeInsets.zero,
                                hintText: 'Wagwan?',
                                hintStyle:
                                    TextStyle(color: _grey, fontSize: 18.5),
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment.bottomRight,
                            child: Text(
                              '$charCount / 500',
                              style: const TextStyle(
                                  color: _grey, fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Row 1 chips
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _chip(
                            icon: Icons.sports_esports_outlined,
                            label: _gameTags.isEmpty
                                ? 'Tag Game'
                                : _gameTags.join(', '),
                            onTap: _pickGame,
                            iconColor: const Color(0xFF8FA2C4),
                          ),
                          const SizedBox(width: 10),
                          _chip(
                            icon: Icons.people_alt_outlined,
                            label: 'Tag Friends',
                            iconColor: const Color(0xFF8E8CFF),
                            onTap: () => showAuthError(
                                context, 'Friend tagging is coming soon.'),
                          ),
                          const SizedBox(width: 10),
                          _chip(
                            icon: Icons.bar_chart_rounded,
                            label: 'Add Poll',
                            iconColor: const Color(0xFF6EC6FF),
                            onTap: () => showAuthError(
                                context, 'Polls are coming soon.'),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Row 2 circular actions
                    Row(
                      children: [
                        _circleAction(
                          icon: Icons.location_on_rounded,
                          color: const Color(0xFF3BA8FF),
                          onTap: () => showAuthError(
                              context, 'Location tagging is coming soon.'),
                        ),
                        const SizedBox(width: 12),
                        _circleAction(
                          icon: _recording
                              ? Icons.stop_rounded
                              : Icons.graphic_eq_rounded,
                          color: const Color(0xFF9B7BFF),
                          badge: _recording ? '${_seconds}s' : null,
                          onTap: _toggleRecord,
                        ),
                        const SizedBox(width: 12),
                        _circleAction(
                          icon: Icons.music_note_rounded,
                          color: const Color(0xFFFF5C8A),
                          onTap: _pickMusic,
                        ),
                      ],
                    ),

                    if (_audio != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(children: [
                          const Icon(Icons.audiotrack,
                              color: _purple, size: 18),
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
                      ),

                    const SizedBox(height: 14),

                    // Add photos + thumbnails
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        if (_pics.length < 4) _addPhotoCard(),
                        for (var i = 0; i < _pics.length; i++) _thumb(i),
                      ],
                    ),

                    if (_pics.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        _ratioChip('Original', null),
                        _ratioChip('4:5', 4 / 5),
                        _ratioChip('1:1', 1.0),
                        _ratioChip('16:9', 16 / 9),
                      ]),
                    ],

                    const SizedBox(height: 26),

                    Center(
                      child: Text(
                        'Anyone can reply  •  Visible to Public 🌐',
                        style: TextStyle(
                          color: _grey.withAlpha(190),
                          fontSize: 12.5,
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
    );
  }
}