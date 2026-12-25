import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import '../v_image_crop.dart';
import '../v_media_fast.dart';
import 'community_widgets.dart' show CommunityAvatar;
import 'tournament_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A90);
const _bg = Color(0xFF08080A);
const _panel = Color(0xFF121215);
const _border = Color(0xFF26262B);
const _soft = Color(0xFFD5DAE3);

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

class CommunityCreatePostScreen extends StatefulWidget {
  const CommunityCreatePostScreen({
    super.key,
    required this.communityId,
    this.communityName,
    this.communityVerified = false,
  });

  final String communityId;
  final String? communityName;
  final bool communityVerified;

  @override
  State<CommunityCreatePostScreen> createState() =>
      _CommunityCreatePostScreenState();
}

class _CommunityCreatePostScreenState
    extends State<CommunityCreatePostScreen> {
  final _sb = Supabase.instance.client;
  final _picker = ImagePicker();

  bool _metaLoading = true;
  bool _isAdmin = false;
  String _communityName = '';
  String _communityAvatar = '';
  bool _communityVerified = false;
  bool _communityPrivate = false;
  int _memberCount = 0;

  String _type = 'normal'; // normal | poll | challenge | tournament | video

  final _text = TextEditingController();
  final _pollQuestion = TextEditingController();
  final _challengeText = TextEditingController();
  final _tournamentText = TextEditingController();
  final _targetSearch = TextEditingController();

  final List<TextEditingController> _pollOpts = [
    TextEditingController(),
    TextEditingController(),
  ];
  String _pollDuration = '24h';

  final List<_Pic> _pics = [];
  double? _cropTarget;

  Map<String, dynamic>? _targetCommunity;
  List<Map<String, dynamic>> _communityChoices = [];
  String? _latestTournamentId;
  String? _latestTournamentTitle;

  XFile? _videoFile;
  bool _posting = false;

  String get _uid => _sb.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    _communityName = widget.communityName ?? 'Community';
    _communityVerified = widget.communityVerified;
    _loadMeta();
  }

  @override
  void dispose() {
    _text.dispose();
    _pollQuestion.dispose();
    _challengeText.dispose();
    _tournamentText.dispose();
    _targetSearch.dispose();
    for (final c in _pollOpts) {
      c.dispose();
    }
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

  Future<void> _loadMeta() async {
    try {
      final c = await _sb
          .from('communities')
          .select('name, avatar_url, is_verified, is_private, owner_id')
          .eq('id', widget.communityId)
          .maybeSingle();
      final mem = await _sb
          .from('community_members')
          .select('role')
          .eq('community_id', widget.communityId)
          .eq('user_id', _uid)
          .maybeSingle();

      int count = 0;
      try {
        final ov = await _sb
            .from('community_overview')
            .select('member_count')
            .eq('id', widget.communityId)
            .maybeSingle();
        count = (ov?['member_count'] as num?)?.toInt() ?? 0;
      } catch (_) {}

      String? tid;
      String? ttitle;
      try {
        final t = await _sb
            .from('tournaments')
            .select('id, title')
            .eq('community_id', widget.communityId)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
        if (t != null) {
          tid = t['id']?.toString();
          ttitle = t['title']?.toString();
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        if (c != null) {
          _communityName = (c['name'] ?? _communityName).toString();
          _communityAvatar = (c['avatar_url'] ?? '').toString();
          _communityVerified = c['is_verified'] == true;
          _communityPrivate = c['is_private'] == true;
        }
        final role = (mem?['role'] ?? 'member').toString();
        _isAdmin = role == 'owner' || role == 'admin';
        _memberCount = count;
        _latestTournamentId = tid;
        _latestTournamentTitle = ttitle;
        _metaLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _metaLoading = false);
    }
  }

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
      _toast('Up to 4 photos.');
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
      _toast('Could not open photos.');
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

  Future<void> _pickVideo() async {
    if (!_communityVerified) {
      _toast('Only verified communities can post videos.');
      return;
    }
    try {
      final x = await _picker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(seconds: 60),
      );
      if (x == null) return;
      final f = File(x.path);
      if (!f.existsSync()) return;
      if (await f.length() > 25 * 1024 * 1024) {
        _toast('Video is over 25 MB.');
        return;
      }
      if (mounted) setState(() => _videoFile = x);
    } catch (_) {
      _toast('Could not pick video.');
    }
  }

  Future<void> _openTargetPicker() async {
    List<Map<String, dynamic>> list = [];
    try {
      final rows = await _sb
          .from('communities')
          .select('id, name, avatar_url, is_verified, is_private')
          .neq('id', widget.communityId)
          .order('name')
          .limit(150);
      list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
    } catch (_) {}
    if (!mounted) return;
    setState(() => _communityChoices = list);

    String q = '';
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: _panel,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final filtered = q.trim().isEmpty
              ? list
              : list
                  .where((c) => c['name']
                      .toString()
                      .toLowerCase()
                      .contains(q.trim().toLowerCase()))
                  .toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.68,
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    const Text(
                      'Choose community to challenge',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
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
                                controller: _targetSearch,
                                onChanged: (v) => setLocal(() => q = v),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                ),
                                decoration: const InputDecoration(
                                  hintText: 'Search communities...',
                                  hintStyle: TextStyle(
                                    color: _grey,
                                    fontSize: 13,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(
                              child: Text(
                                'No community found.',
                                style: TextStyle(color: _grey),
                              ),
                            )
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (_, i) {
                                final c = filtered[i];
                                return ListTile(
                                  leading: CommunityAvatar(
                                    url: c['avatar_url']?.toString(),
                                    size: 40,
                                  ),
                                  title: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          c['name'].toString(),
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      if (c['is_verified'] == true) ...[
                                        const SizedBox(width: 5),
                                        const VerifiedBadge(size: 14),
                                      ],
                                      if (c['is_private'] == true) ...[
                                        const SizedBox(width: 5),
                                        const Icon(
                                          Icons.lock_outline,
                                          size: 13,
                                          color: _grey,
                                        ),
                                      ],
                                    ],
                                  ),
                                  onTap: () => Navigator.pop(sheet, c),
                                );
                              },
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

    if (picked != null && mounted) {
      setState(() => _targetCommunity = picked);
    }
  }

  Future<String> _uploadPhoto(Uint8List bytes, int idx) async {
    final mime = VMediaCache.detectMime(bytes);
    final ext = VMediaCache.extForMime(mime, fallback: 'jpg');
    final path =
        '$_uid/comm_${widget.communityId}_${DateTime.now().millisecondsSinceEpoch}_$idx.$ext';
    await _sb.storage.from('post-images').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mime, upsert: true),
        );
    return _sb.storage.from('post-images').getPublicUrl(path);
  }

  Future<String> _uploadVideo(File file) async {
    final bytes = await file.readAsBytes();
    var name = file.path.split('/').last;
    var ext = VMediaCache.extFromName(name);
    if (ext.isEmpty || ext == 'bin') ext = 'mp4';
    final mime = VMediaCache.mimeFromName('v.$ext');
    final path =
        '$_uid/commv_${widget.communityId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    const buckets = ['post-videos', 'videos', 'post-images', 'chat-media'];
    Object? lastErr;
    for (final b in buckets) {
      try {
        await _sb.storage.from(b).uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(contentType: mime, upsert: true),
            );
        return _sb.storage.from(b).getPublicUrl(path);
      } catch (e) {
        lastErr = e;
      }
    }
    throw Exception('Video upload failed: $lastErr');
  }

  Future<void> _openTournamentTable() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TournamentScreen(
        ownerType: 'community',
        ownerId: widget.communityId,
      ),
    ));
    _loadMeta();
  }

  Future<void> _submit() async {
    if (_posting) return;
    if (!_isAdmin) {
      _toast('Only community admins can post.');
      return;
    }

    String postType = 'normal';
    String body = _text.text.trim();
    List<Map<String, String>> pollOpts = [];
    String? pollEndsAt;
    String? targetCid;

    if (_type == 'poll') {
      postType = 'poll';
      body = _pollQuestion.text.trim();
      pollOpts = [];
      for (var i = 0; i < _pollOpts.length; i++) {
        final t = _pollOpts[i].text.trim();
        if (t.isNotEmpty) {
          pollOpts.add({'id': 'o${i + 1}', 'text': t});
        }
      }
      if (body.isEmpty || pollOpts.length < 2) {
        _toast('Poll needs a question and at least 2 options.');
        return;
      }
      final dur = _pollDuration;
      if (dur == '24h') {
        pollEndsAt =
            DateTime.now().toUtc().add(const Duration(hours: 24)).toIso8601String();
      } else if (dur == '3d') {
        pollEndsAt =
            DateTime.now().toUtc().add(const Duration(days: 3)).toIso8601String();
      } else if (dur == '7d') {
        pollEndsAt =
            DateTime.now().toUtc().add(const Duration(days: 7)).toIso8601String();
      }
    } else if (_type == 'challenge') {
      postType = 'challenge';
      body = _challengeText.text.trim();
      targetCid = _targetCommunity?['id']?.toString();
      if (targetCid == null || targetCid.isEmpty) {
        _toast('Pick the community to challenge.');
        return;
      }
      if (body.isEmpty) body = 'Challenge request';
    } else if (_type == 'tournament') {
      postType = 'tournament';
      body = _tournamentText.text.trim();
      if (body.isEmpty) body = 'Tournament table update';
    } else if (_type == 'video') {
      postType = 'normal';
      if (!_communityVerified) {
        _toast('Only verified communities can post videos.');
        return;
      }
      if (_videoFile == null) {
        _toast('Pick a video first.');
        return;
      }
    } else {
      postType = 'normal';
      if (body.isEmpty && _pics.isEmpty) {
        _toast('Write something or add photos.');
        return;
      }
    }

    setState(() => _posting = true);
    try {
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final imageUrls = <String>[];
      final imageRatios = <double>[];
      for (var i = 0; i < _pics.length; i++) {
        final url = await _uploadPhoto(_pics[i].bytes, i);
        imageUrls.add(url);
        imageRatios.add(double.parse(_pics[i].ratio.toStringAsFixed(3)));
      }

      String? videoUrl;
      if (_type == 'video' && _videoFile != null) {
        final f = File(_videoFile!.path);
        if (f.existsSync()) {
          videoUrl = await _uploadVideo(f);
        }
      }

      final payload = <String, dynamic>{
        'author_id': _uid,
        'community_id': widget.communityId,
        'body': body.isEmpty ? null : body,
        'post_type': postType,
        'audience': 'community',
        'visibility': 'community',
        'allow_comments': true,
        'allow_share': true,
        'image_urls': imageUrls,
        'image_ratios': imageRatios,
        if (videoUrl != null) 'video_url': videoUrl,
        if (postType == 'poll') 'poll_options': pollOpts,
        if (pollEndsAt != null) 'poll_ends_at': pollEndsAt,
        if (targetCid != null) 'challenge_target_community_id': targetCid,
        if (postType == 'tournament' && _latestTournamentId != null)
          'tournament_id': _latestTournamentId,
      };

      final row = Map<String, dynamic>.from(
        (await _sb.from('posts').insert(payload).select().single()) as Map,
      );

      if (postType == 'challenge' && targetCid != null) {
        try {
          await _sb.from('community_challenges').upsert({
            'post_id': row['id'],
            'from_community_id': widget.communityId,
            'to_community_id': targetCid,
            'status': 'pending',
          }, onConflict: 'post_id');
        } catch (_) {}
      }

      Map<String, dynamic>? meProf;
      try {
        final p = await _sb
            .from('profiles')
            .select('username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
            .eq('id', _uid)
            .maybeSingle();
        if (p != null) meProf = Map<String, dynamic>.from(p);
      } catch (_) {}

      final commMap = <String, dynamic>{
        'id': widget.communityId,
        'name': _communityName,
        'avatar_url': _communityAvatar,
        'is_verified': _communityVerified,
        'is_private': _communityPrivate,
        'member_count': _memberCount,
      };

      final optimistic = <String, dynamic>{
        ...row,
        'profiles': meProf,
        'communities': commMap,
        'community_is_member': true,
        'community_request_pending': false,
        'liked': false,
        'like_count': 0,
        'comment_count': 0,
        'poll_counts': <String, int>{},
        'my_poll_vote': null,
        'challenge_status': postType == 'challenge' ? 'pending' : null,
        'can_respond_challenge': false,
        if (postType == 'challenge' && _targetCommunity != null)
          'challenge_target_community': _targetCommunity,
      };

      await OfflineCache.prependToList('home_posts', optimistic, maxItems: 80);
      VMediaOutbox.homeFeedTick.value++;
      if (!mounted) return;
      setState(() => _posting = false);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _posting = false);
      _toast(e.toString().replaceFirst('PostgrestException: ', ''));
    }
  }

  Widget _typeChip(String id, String label, IconData icon,
      {bool enabled = true, String? disabledNote}) {
    final on = _type == id;
    return GestureDetector(
      onTap: () {
        if (!enabled) {
          if (disabledNote != null) _toast(disabledNote);
          return;
        }
        setState(() => _type = id);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: on ? const Color(0xFF222226) : _panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? Colors.white : _border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: on ? Colors.white : _grey),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: on ? Colors.white : _grey,
                fontSize: 12.5,
                fontWeight: on ? FontWeight.w600 : FontWeight.w500,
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

  Widget _photosSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_pics.isEmpty)
          GestureDetector(
            onTap: _addPhotos,
            child: Container(
              height: 110,
              width: double.infinity,
              decoration: BoxDecoration(
                color: _panel,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _border),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.image_outlined, color: _grey, size: 28),
                  SizedBox(height: 8),
                  Text('Add photos (up to 4)',
                      style: TextStyle(color: _grey, fontSize: 13)),
                ],
              ),
            ),
          )
        else ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < _pics.length; i++)
                  GestureDetector(
                    onTap: () => _editPhoto(i),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: SizedBox(
                        width: 96,
                        height: 96,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.memory(_pics[i].bytes,
                                    fit: BoxFit.cover),
                              ),
                            ),
                            Positioned(
                              top: -6,
                              right: -6,
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => _pics.removeAt(i)),
                                child: Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1A1A1E),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: _border),
                                  ),
                                  child: const Icon(Icons.close,
                                      size: 13, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_pics.length < 4)
                  GestureDetector(
                    onTap: _addPhotos,
                    child: Container(
                      width: 72,
                      height: 96,
                      decoration: BoxDecoration(
                        color: _panel,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _border),
                      ),
                      child: const Icon(Icons.add, color: _grey, size: 24),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 6),
          const Text(
            'Tap a thumbnail to crop, draw or add text before posting.',
            style: TextStyle(color: _grey, fontSize: 11.5),
          ),
        ],
      ],
    );
  }

  Widget _pollSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _pollOpts.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _pollOpts[i],
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Option ${i + 1}',
                      hintStyle: const TextStyle(color: _grey, fontSize: 13.5),
                      filled: true,
                      fillColor: _panel,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 11),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                if (_pollOpts.length > 2)
                  IconButton(
                    onPressed: () {
                      setState(() {
                        _pollOpts.removeAt(i).dispose();
                      });
                    },
                    icon: const Icon(Icons.close, color: _grey, size: 18),
                  ),
              ],
            ),
          ),
        if (_pollOpts.length < 6)
          TextButton.icon(
            onPressed: () {
              setState(() => _pollOpts.add(TextEditingController()));
            },
            icon: const Icon(Icons.add, color: _soft, size: 17),
            label: const Text('Add option',
                style: TextStyle(color: _soft, fontSize: 12.5)),
          ),
        const SizedBox(height: 8),
        const Text('Duration',
            style: TextStyle(color: _grey, fontSize: 11.5)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            for (final d in ['24h', '3d', '7d'])
              GestureDetector(
                onTap: () => setState(() => _pollDuration = d),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _pollDuration == d
                        ? const Color(0xFF222226)
                        : _panel,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color:
                            _pollDuration == d ? Colors.white : _border),
                  ),
                  child: Text(
                    d,
                    style: TextStyle(
                      color:
                          _pollDuration == d ? Colors.white : _grey,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _challengeSection() {
    final t = _targetCommunity;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: _openTargetPicker,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                if (t != null)
                  CommunityAvatar(
                    url: t['avatar_url']?.toString(),
                    size: 36,
                  )
                else
                  const Icon(Icons.groups_2_outlined,
                      color: _grey, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    t == null
                        ? 'Choose community to challenge'
                        : (t['name'] ?? '').toString(),
                    style: TextStyle(
                      color: t == null ? _grey : Colors.white,
                      fontSize: 14,
                      fontWeight:
                          t == null ? FontWeight.w400 : FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: _grey),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Message / match details (optional)',
          style: TextStyle(color: _grey, fontSize: 11.5),
        ),
      ],
    );
  }

  Widget _tournamentSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              const Icon(Icons.emoji_events_outlined,
                  color: _soft, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _latestTournamentTitle == null
                          ? 'No tournament table yet'
                          : _latestTournamentTitle!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'You can create or manage the bracket first, then post it here.',
                      style: TextStyle(color: _grey, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _openTournamentTable,
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: const BorderSide(color: Color(0xFF2A2F3D)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
          icon: const Icon(Icons.table_chart_outlined, size: 18),
          label: const Text('Open tournament table'),
        ),
        const SizedBox(height: 8),
        const Text(
          'Announcement text',
          style: TextStyle(color: _grey, fontSize: 11.5),
        ),
      ],
    );
  }

  Widget _videoSection() {
    if (!_communityVerified) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: const Row(
          children: [
            Icon(Icons.lock_outline, color: _grey, size: 18),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Only verified communities can post videos.',
                style: TextStyle(color: _grey, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }
    final v = _videoFile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: _pickVideo,
          child: Container(
            height: 100,
            width: double.infinity,
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    v == null
                        ? Icons.videocam_outlined
                        : Icons.videocam_rounded,
                    color: v == null ? _grey : Colors.white,
                    size: 28,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    v == null
                        ? 'Pick video (up to 60s)'
                        : v.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: v == null ? _grey : Colors.white,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (v != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() => _videoFile = null),
              child: const Text('Remove video',
                  style: TextStyle(color: _grey, fontSize: 12)),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_metaLoading) {
      return const Scaffold(
        backgroundColor: _bg,
        body: Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
      );
    }
    if (!_isAdmin) {
      return Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          iconTheme: const IconThemeData(color: Colors.white),
          title: const Text('Community post',
              style: TextStyle(color: Colors.white, fontSize: 16)),
        ),
        body: const Center(
          child: Text('Only community admins can create posts.',
              style: TextStyle(color: _grey)),
        ),
      );
    }

    final canSubmit = !_posting &&
        (_type == 'poll' ||
            _type == 'challenge' ||
            _type == 'tournament' ||
            _type == 'video' ||
            _text.text.trim().isNotEmpty ||
            _pics.isNotEmpty);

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
                  CommunityAvatar(url: _communityAvatar, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            _communityName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (_communityVerified) ...[
                          const SizedBox(width: 5),
                          const VerifiedBadge(size: 14),
                        ],
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: canSubmit ? _submit : null,
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: canSubmit ? Colors.white : const Color(0xFF1B1B1F),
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
                                color: canSubmit ? Colors.black : _grey,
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
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _typeChip('normal', 'Photos / Text', Icons.photo_outlined),
                        _typeChip('poll', 'Poll', Icons.bar_chart_rounded),
                        _typeChip('challenge', 'Vs Community',
                            Icons.sports_kabaddi_outlined),
                        _typeChip(
                            'tournament', 'Tournament', Icons.emoji_events_outlined),
                        _typeChip(
                          'video',
                          'Video',
                          Icons.videocam_outlined,
                          enabled: _communityVerified,
                          disabledNote:
                              'Only verified communities can post videos.',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (_type == 'poll') ...[
                      TextField(
                        controller: _pollQuestion,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(color: Colors.white, fontSize: 15),
                        decoration: const InputDecoration(
                          hintText: 'Ask a question...',
                          hintStyle: TextStyle(color: _grey, fontSize: 15),
                          border: InputBorder.none,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _pollSection(),
                    ] else if (_type == 'challenge') ...[
                      _challengeSection(),
                      TextField(
                        controller: _challengeText,
                        onChanged: (_) => setState(() {}),
                        minLines: 2,
                        maxLines: 4,
                        style: const TextStyle(color: Colors.white, fontSize: 15),
                        decoration: const InputDecoration(
                          hintText: 'Say something to them...',
                          hintStyle: TextStyle(color: _grey, fontSize: 14.5),
                          border: InputBorder.none,
                        ),
                      ),
                    ] else if (_type == 'tournament') ...[
                      _tournamentSection(),
                      TextField(
                        controller: _tournamentText,
                        onChanged: (_) => setState(() {}),
                        minLines: 2,
                        maxLines: 4,
                        style: const TextStyle(color: Colors.white, fontSize: 15),
                        decoration: const InputDecoration(
                          hintText: 'Write tournament announcement...',
                          hintStyle: TextStyle(color: _grey, fontSize: 14.5),
                          border: InputBorder.none,
                        ),
                      ),
                    ] else if (_type == 'video') ...[
                      _videoSection(),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _text,
                        onChanged: (_) => setState(() {}),
                        minLines: 2,
                        maxLines: 4,
                        style: const TextStyle(color: Colors.white, fontSize: 15),
                        decoration: const InputDecoration(
                          hintText: 'Caption...',
                          hintStyle: TextStyle(color: _grey, fontSize: 14.5),
                          border: InputBorder.none,
                        ),
                      ),
                    ] else ...[
                      TextField(
                        controller: _text,
                        onChanged: (_) => setState(() {}),
                        minLines: 3,
                        maxLines: 6,
                        style: const TextStyle(color: Colors.white, fontSize: 15.5),
                        decoration: const InputDecoration(
                          hintText: 'Write a community post...',
                          hintStyle: TextStyle(color: _grey, fontSize: 15),
                          border: InputBorder.none,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _photosSection(),
                    ],
                    const SizedBox(height: 20),
                    Center(
                      child: Text(
                        _type == 'poll'
                            ? 'Community Poll'
                            : _type == 'challenge'
                                ? 'Community Challenge'
                                : _type == 'tournament'
                                    ? 'Community Tournament'
                                    : 'Posting to $_communityName',
                        style: const TextStyle(color: _grey, fontSize: 11.5),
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