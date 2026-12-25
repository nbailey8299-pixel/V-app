import 'dart:async';
import 'dart:io' show Directory, File;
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

const _grey = Color(0xFF8A8A90);
const _bg = Color(0xFF08080A);
const _panel = Color(0xFF121215);
const _border = Color(0xFF26262B);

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
  final _linkCtrl = TextEditingController();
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

  bool _allowComments = true;
  bool _allowShare = true;

  bool _posting = false;
  String _name = '';
  String? _avatar;
  Map<String, dynamic>? _meProfile;
  String? _communityId;
  String? _communityName;

  String _audience = 'public';

  @override
  void initState() {
    super.initState();
    _communityId = widget.communityId;
    _communityName = widget.communityName;
    _loadMeFast();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _rec.dispose();
    _text.dispose();
    _linkCtrl.dispose();
    super.dispose();
  }

  /// Fast open: hydrate from cache first, then refresh in background.
  Future<void> _loadMeFast() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return;

    Map<String, dynamic>? cached;
    try {
      final home = await OfflineCache.load('home_me');
      if (home is Map) cached = Map<String, dynamic>.from(home);
    } catch (_) {}
    if (cached == null) {
      try {
        final prof = await OfflineCache.load('profile_$uid');
        if (prof is Map) cached = Map<String, dynamic>.from(prof);
      } catch (_) {}
    }

    if (cached != null && mounted) {
      setState(() {
        _meProfile = cached;
        _name = (cached!['display_name'] ?? cached['username'] ?? '').toString();
        _avatar = cached['avatar_url']?.toString();
      });
    }

    try {
      final p = await _sb
          .from('profiles')
          .select(
              'display_name, username, avatar_url, account_type, is_verified, paid_verified_until')
          .eq('id', uid)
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

  Future<Uint8List> _compressBytes(Uint8List bytes) async {
    if (bytes.length <= 1200 * 1024) return bytes;
    try {
      return await VMediaCache.resizeImageBytes(bytes, maxDim: 1080);
    } catch (_) {
      return bytes;
    }
  }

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
        bytes = await _compressBytes(bytes);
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

  Future<void> _editPhoto(int index) async {
    final pic = _pics[index];
    final tmp = await VMediaCache.saveBytes(pic.bytes, ext: 'png');
    if (!mounted) return;
    final edited = await openVMediaEditor(
      context,
      file: File(tmp),
      isVideo: false,
    );
    if (edited == null || edited.bytes == null) return;
    final compressed = await _compressBytes(edited.bytes!);
    final newRatio = await vImageRatio(compressed);
    if (mounted) {
      setState(() {
        _pics[index] = _Pic(
          origBytes: pic.origBytes,
          origRatio: pic.origRatio,
          bytes: compressed,
          ratio: newRatio,
        );
      });
    }
  }

  Future<void> _setCrop(double? target) async {
    setState(() => _cropTarget = target);
    if (_pics.isEmpty) return;
    final updated = <_Pic>[];
    for (final p in _pics) {
      if (target == null) {
        final comp = await _compressBytes(p.origBytes);
        updated.add(_Pic(
          origBytes: p.origBytes,
          origRatio: p.origRatio,
          bytes: comp,
          ratio: p.origRatio,
        ));
      } else {
        final b = await vCropCenter(p.origBytes, target);
        final comp = await _compressBytes(b);
        updated.add(_Pic(
          origBytes: p.origBytes,
          origRatio: p.origRatio,
          bytes: comp,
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
        'PUBG Mobile',
        'PUBG Mobile Lite',
      ];
    }

    if (!mounted) return;
    final selected = <String>{..._gameTags};
    final searchCtrl = TextEditingController();
    String query = '';

    final result = await showModalBottomSheet<List<String>>(
      context: context,
      backgroundColor: _panel,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final filtered = query.trim().isEmpty
              ? options
              : options
                  .where((g) =>
                      g.toLowerCase().contains(query.trim().toLowerCase()))
                  .toList();

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.64,
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                      child: Row(
                        children: [
                          const Text(
                            'Tag Game',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${selected.length}/3 selected',
                            style: const TextStyle(color: _grey, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1A1F),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _border),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.search, color: _grey, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: searchCtrl,
                                onChanged: (v) => setLocal(() => query = v),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                ),
                                decoration: const InputDecoration(
                                  hintText: 'Search games...',
                                  hintStyle: TextStyle(
                                    color: _grey,
                                    fontSize: 13.5,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                              ),
                            ),
                            if (query.isNotEmpty)
                              GestureDetector(
                                onTap: () {
                                  searchCtrl.clear();
                                  setLocal(() => query = '');
                                },
                                child: const Icon(Icons.close,
                                    color: _grey, size: 17),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(
                              child: Text(
                                'No games match your search.',
                                style: TextStyle(color: _grey, fontSize: 13),
                              ),
                            )
                          : ListView.builder(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              itemCount: filtered.length,
                              itemBuilder: (_, i) {
                                final g = filtered[i];
                                final on = selected.contains(g);
                                return InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () {
                                    setLocal(() {
                                      if (on) {
                                        selected.remove(g);
                                      } else if (selected.length < 3) {
                                        selected.add(g);
                                      }
                                    });
                                  },
                                  child: Container(
                                    height: 44,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10),
                                    margin: const EdgeInsets.only(bottom: 4),
                                    decoration: BoxDecoration(
                                      color: on
                                          ? const Color(0xFF222226)
                                          : const Color(0xFF16161A),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: on ? Colors.white : _border,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.sports_esports_outlined,
                                          size: 16,
                                          color: on ? Colors.white : _grey,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            g,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13.5,
                                              fontWeight: on
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                            ),
                                          ),
                                        ),
                                        if (on)
                                          const Icon(Icons.check,
                                              color: Colors.white, size: 18),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Row(
                        children: [
                          if (selected.isNotEmpty)
                            TextButton(
                              onPressed: () => setLocal(selected.clear),
                              child: const Text('Clear',
                                  style: TextStyle(color: _grey)),
                            ),
                          const Spacer(),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 22, vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            onPressed: () =>
                                Navigator.of(sheet).pop(selected.toList()),
                            child: const Text(
                              'Done',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    searchCtrl.dispose();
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
      final link = _linkCtrl.text.trim();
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
        'link': link.isEmpty ? null : link,
        'allow_comments': _allowComments,
        'allow_share': _allowShare,
        'image_urls': localPaths,
        'image_ratios': ratios,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'game_tags': _gameTags,
        'community_id': _communityId,
        'audience': _communityId != null ? 'community' : _audience,
        'visibility': _communityId != null ? 'community' : _audience,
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
          'link': link.isEmpty ? null : link,
          'allow_comments': _allowComments,
          'allow_share': _allowShare,
          'image_local_paths': localPaths,
          'image_ratios': ratios,
          'game_tags': _gameTags,
          'community_id': _communityId,
          'audience': _communityId != null ? 'community' : _audience,
          'visibility': _communityId != null ? 'community' : _audience,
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

  Future<void> _pickAudience() async {
    List<Map<String, dynamic>> communities = [];
    try {
      final rows = await _sb
          .from('community_members')
          .select('role, communities(id, name)')
          .eq('user_id', _sb.auth.currentUser!.id)
          .eq('status', 'active')
          .or('role.eq.owner,role.eq.admin');
      communities = [
        for (final r in rows)
          if (r['communities'] != null)
            Map<String, dynamic>.from(r['communities'] as Map),
      ];
    } catch (_) {}

    if (!mounted) return;

    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 14),
            const Text(
              'Who can see this?',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            ListTile(
              dense: true,
              leading: const Icon(Icons.public, color: _grey, size: 20),
              title: const Text('Public',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              subtitle: const Text('Anyone on V',
                  style: TextStyle(color: _grey, fontSize: 11.5)),
              trailing: _communityId == null && _audience == 'public'
                  ? const Icon(Icons.check, color: Colors.white, size: 19)
                  : null,
              onTap: () => Navigator.of(sheet)
                  .pop(<String, dynamic>{'kind': 'audience', 'value': 'public'}),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.people_alt_outlined,
                  color: _grey, size: 20),
              title: const Text('Private (Connected)',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              subtitle: const Text('Only your connected friends can see this',
                  style: TextStyle(color: _grey, fontSize: 11.5)),
              trailing: _communityId == null && _audience == 'connected'
                  ? const Icon(Icons.check, color: Colors.white, size: 19)
                  : null,
              onTap: () => Navigator.of(sheet).pop(
                  <String, dynamic>{'kind': 'audience', 'value': 'connected'}),
            ),
            ListTile(
              dense: true,
              leading: const Icon(Icons.lock_outline, color: _grey, size: 20),
              title: const Text('Only you',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              subtitle: const Text('Private to yourself',
                  style: TextStyle(color: _grey, fontSize: 11.5)),
              trailing: _communityId == null && _audience == 'only_you'
                  ? const Icon(Icons.check, color: Colors.white, size: 19)
                  : null,
              onTap: () => Navigator.of(sheet).pop(
                  <String, dynamic>{'kind': 'audience', 'value': 'only_you'}),
            ),
            if (communities.isNotEmpty) ...[
              const Divider(color: Color(0xFF24242A), height: 18),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'POST TO COMMUNITY',
                    style: TextStyle(
                      color: _grey,
                      fontSize: 10.5,
                      letterSpacing: 0.7,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              for (final c in communities)
                ListTile(
                  dense: true,
                  leading:
                      const Icon(Icons.hub_rounded, color: _grey, size: 20),
                  title: Text(c['name'].toString(),
                      style:
                          const TextStyle(color: Colors.white, fontSize: 14)),
                  trailing: _communityId == c['id'].toString()
                      ? const Icon(Icons.check, color: Colors.white, size: 19)
                      : null,
                  onTap: () => Navigator.of(sheet)
                      .pop(<String, dynamic>{'kind': 'community', 'data': c}),
                ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (picked == null) return;
    setState(() {
      if (picked['kind'] == 'community') {
        final c = Map<String, dynamic>.from(picked['data'] as Map);
        _communityId = c['id']?.toString();
        _communityName = c['name']?.toString();
      } else {
        _communityId = null;
        _communityName = null;
        _audience = picked['value']?.toString() ?? 'public';
      }
    });
  }

  String get _audienceLabel {
    if (_communityId != null) return _communityName ?? 'Community';
    switch (_audience) {
      case 'connected':
        return 'Private';
      case 'only_you':
        return 'Only you';
      default:
        return 'Public';
    }
  }

  IconData get _audienceIcon {
    if (_communityId != null) return Icons.hub_rounded;
    switch (_audience) {
      case 'connected':
        return Icons.people_alt_outlined;
      case 'only_you':
        return Icons.lock_outline;
      default:
        return Icons.public;
    }
  }

  String get _bottomVisibilityText {
    if (_communityId != null) {
      return 'Visible in ${_communityName ?? 'Community'}  •  ${_allowComments ? 'Comments on' : 'Comments off'}  •  ${_allowShare ? 'Share on' : 'Share off'}';
    }
    final vis = _audience == 'connected'
        ? 'Connected only'
        : _audience == 'only_you'
            ? 'Only you'
            : 'Public';
    return 'Visible to $vis  •  ${_allowComments ? 'Comments on' : 'Comments off'}  •  ${_allowShare ? 'Share on' : 'Share off'}';
  }

  Widget _pillBtn({
    required IconData icon,
    required String label,
    VoidCallback? onTap,
    bool active = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF222226) : const Color(0xFF111114),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active ? Colors.white : _border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: active ? Colors.white : _grey),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumb(int i) {
    return GestureDetector(
      onTap: () => _editPhoto(i),
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: SizedBox(
          width: 92,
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
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A1E),
                      shape: BoxShape.circle,
                      border: Border.all(color: _border),
                    ),
                    child:
                        const Icon(Icons.close, size: 13, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _photoBox() {
    if (_pics.isEmpty) {
      return GestureDetector(
        onTap: _addPhotos,
        child: Container(
          width: 104,
          height: 78,
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _border),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.image_outlined, color: _grey, size: 22),
              SizedBox(height: 5),
              Text(
                'Photos',
                style: TextStyle(color: _grey, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < _pics.length; i++) _thumb(i),
              if (_pics.length < 4)
                GestureDetector(
                  onTap: _addPhotos,
                  child: Container(
                    width: 64,
                    height: 78,
                    decoration: BoxDecoration(
                      color: _panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _border),
                    ),
                    child: const Icon(Icons.add, color: _grey, size: 22),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: _addPhotos,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.photo_outlined, color: Colors.white70, size: 15),
              SizedBox(width: 6),
              Text(
                'Photos',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _settingSwitch({
    required IconData icon,
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Icon(icon, color: _grey, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Transform.scale(
            scale: 0.8,
            child: Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: Colors.black,
              activeTrackColor: Colors.white,
              inactiveThumbColor: const Color(0xFF9A9AA2),
              inactiveTrackColor: const Color(0xFF1E1E24),
            ),
          ),
        ],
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
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(false),
                    behavior: HitTestBehavior.opaque,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.close, color: Colors.white, size: 22),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () =>
                        showAuthError(context, 'Drafts are coming soon.'),
                    behavior: HitTestBehavior.opaque,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Drafts',
                        style: TextStyle(
                          color: _grey,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: _ok ? _post : null,
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _ok ? Colors.white : const Color(0xFF1B1B1F),
                        borderRadius: BorderRadius.circular(17),
                      ),
                      child: _posting
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            )
                          : Text(
                              'Post',
                              style: TextStyle(
                                color: _ok ? Colors.black : _grey,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFF2C2C33),
                              width: 1.5,
                            ),
                          ),
                          child: ClipOval(
                            child: Container(
                              color: const Color(0xFF1D1D22),
                              child: (_avatar != null && _avatar!.isNotEmpty)
                                  ? VMediaImage(
                                      _avatar!,
                                      width: 40,
                                      height: 40,
                                      fit: BoxFit.cover,
                                      backgroundColor:
                                          const Color(0xFF1D1D22),
                                      errorIcon: Icons.person,
                                    )
                                  : const Icon(Icons.person,
                                      color: _grey, size: 22),
                            ),
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: _pickAudience,
                          child: Container(
                            height: 34,
                            padding: const EdgeInsets.symmetric(horizontal: 11),
                            decoration: BoxDecoration(
                              color: const Color(0xFF111114),
                              borderRadius: BorderRadius.circular(17),
                              border: Border.all(color: _border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(_audienceIcon,
                                    color: Colors.white70, size: 14),
                                const SizedBox(width: 6),
                                ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 110),
                                  child: Text(
                                    _audienceLabel,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(Icons.keyboard_arrow_down,
                                    color: _grey, size: 16),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _text,
                      autofocus: true,
                      minLines: 3,
                      maxLines: 6,
                      maxLength: 500,
                      cursorColor: Colors.white,
                      onChanged: (_) => setState(() {}),
                      buildCounter: (context,
                              {required currentLength,
                              required isFocused,
                              maxLength}) =>
                          null,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        height: 1.4,
                      ),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        hintText:
                            'Cast your spark into the ether...\n#tags, thoughts, or media',
                        hintStyle: TextStyle(
                          color: Color(0xFF7A7A82),
                          fontSize: 15.5,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          '$charCount/500',
                          style: const TextStyle(color: _grey, fontSize: 11.5),
                        ),
                        const Spacer(),
                        if (_recording)
                          GestureDetector(
                            onTap: _toggleRecord,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF222226),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.white),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.stop_rounded,
                                      color: Colors.white, size: 15),
                                  const SizedBox(width: 5),
                                  Text(
                                    '${_seconds}s',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          GestureDetector(
                            onTap: _toggleRecord,
                            behavior: HitTestBehavior.opaque,
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(
                                Icons.mic_none_rounded,
                                color: Colors.white70,
                                size: 21,
                              ),
                            ),
                          ),
                      ],
                    ),
                    Container(
                      height: 1,
                      color: _border,
                      margin: const EdgeInsets.only(top: 6, bottom: 14),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _photoBox(),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              GestureDetector(
                                onTap: _pickMusic,
                                child: Container(
                                  height: 34,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 10),
                                  decoration: BoxDecoration(
                                    color: _panel,
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(color: _border),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.music_note_rounded,
                                          color: Colors.white70, size: 16),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _audio != null
                                              ? _audioName
                                              : 'Music',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: _audio != null
                                                ? Colors.white
                                                : _grey,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                      if (_audio != null)
                                        GestureDetector(
                                          onTap: () =>
                                              setState(() => _audio = null),
                                          child: const Icon(Icons.close,
                                              color: _grey, size: 15),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              GestureDetector(
                                onTap: _pickGame,
                                child: Container(
                                  height: 34,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 10),
                                  decoration: BoxDecoration(
                                    color: _panel,
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(color: _border),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                          Icons.sports_esports_outlined,
                                          color: Colors.white70,
                                          size: 16),
                                      const SizedBox(width: 7),
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                            maxWidth: 140),
                                        child: Text(
                                          _gameTags.isEmpty
                                              ? 'Tag game'
                                              : _gameTags.join(', '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: _gameTags.isEmpty
                                                ? _grey
                                                : Colors.white,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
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
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _pillBtn(
                          icon: Icons.sports_esports_outlined,
                          label: 'Tag game',
                          active: _gameTags.isNotEmpty,
                          onTap: _pickGame,
                        ),
                        const SizedBox(width: 8),
                        _pillBtn(
                          icon: Icons.bar_chart_rounded,
                          label: 'Poll',
                          onTap: () => showAuthError(
                              context, 'Polls are coming soon.'),
                        ),
                      ],
                    ),
                    if (_pics.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _cropChip('Original', null),
                          _cropChip('4:5', 4 / 5),
                          _cropChip('1:1', 1.0),
                          _cropChip('16:9', 16 / 9),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Tap a photo thumbnail to crop, draw or add text before posting.',
                        style: TextStyle(color: _grey, fontSize: 11.5),
                      ),
                    ],
                    const SizedBox(height: 20),
                    const Text(
                      'POST SETTINGS',
                      style: TextStyle(
                        color: _grey,
                        fontSize: 11,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _settingSwitch(
                      icon: Icons.mode_comment_outlined,
                      label: 'Allow comments',
                      value: _allowComments,
                      onChanged: (v) => setState(() => _allowComments = v),
                    ),
                    const SizedBox(height: 8),
                    _settingSwitch(
                      icon: Icons.share_outlined,
                      label: 'Allow share',
                      value: _allowShare,
                      onChanged: (v) => setState(() => _allowShare = v),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: _panel,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _border),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.link_rounded,
                              color: _grey, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _linkCtrl,
                              onChanged: (_) => setState(() {}),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                              ),
                              decoration: const InputDecoration(
                                hintText: 'Add link (https://...)',
                                hintStyle: TextStyle(
                                  color: _grey,
                                  fontSize: 13,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                            ),
                          ),
                          if (_linkCtrl.text.isNotEmpty)
                            GestureDetector(
                              onTap: () {
                                _linkCtrl.clear();
                                setState(() {});
                              },
                              child: const Icon(Icons.close,
                                  color: _grey, size: 16),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: Text(
                        _bottomVisibilityText,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF6E6E76),
                          fontSize: 11.5,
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

  Widget _cropChip(String label, double? value) {
    final on = _cropTarget == value;
    return GestureDetector(
      onTap: () => _setCrop(value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: on ? const Color(0xFF222226) : _panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? Colors.white : _border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: on ? Colors.white : _grey,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}