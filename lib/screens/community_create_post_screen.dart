// community_create_post_screen.dart
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../offline_cache.dart';
import '../v_image_crop.dart';
import '../v_media_fast.dart';
import '../widgets/v_sticker_picker.dart';
import 'community_widgets.dart' show CommunityAvatar;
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

const _roleSuggestions = [
  'IGL',
  'Sniper',
  'Support',
  'Entry Fragger',
  'Driver',
  'Midfielder',
  'Striker',
  'Goalkeeper',
  'Defender',
  'Healer',
  'Tank',
  'DPS',
  'Coach',
];

const _scrimFormats = ['1v1', '2v2', '3v3', '4v4', '5v5', '6v6', '11v11'];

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

  String _type = 'normal';
  // normal | poll | challenge | video | recruit | scrim | event

  final _title = TextEditingController();
  final _text = TextEditingController();
  final _pollQuestion = TextEditingController();
  final _challengeText = TextEditingController();
  final _recruitText = TextEditingController();
  final _scrimText = TextEditingController();
  final _eventText = TextEditingController();
  final _targetSearch = TextEditingController();
  final _customRoleCtrl = TextEditingController();
  final _rankCtrl = TextEditingController();
  final _regionCtrl = TextEditingController();
  final _scrimGameCtrl = TextEditingController();
  final _scrimFormatCtrl = TextEditingController();
  final _scrimRegionCtrl = TextEditingController();
  final _eventWhereCtrl = TextEditingController();
  final _eventPrizeCtrl = TextEditingController();
  final List<TextEditingController> _pollOpts = [
    TextEditingController(),
    TextEditingController(),
  ];

  String _pollDuration = '24h';
  bool _pollMultiple = false;
  bool _pollAnonymous = false;

  final List<_Pic> _pics = [];
  double? _cropTarget;
  XFile? _videoFile;
  String? _stickerPath;
  bool _stickerIsVideo = false;
  List<String> _rolesNeeded = [];
  String _scrimFormat = '';
  DateTime? _eventWhen;
  DateTime? _scheduledAt;
  List<String> _gameTags = [];
  List<String> _gameOptions = [];
  Map<String, dynamic>? _targetCommunity;
  List<Map<String, dynamic>> _communityChoices = [];

  bool _pinToCommunity = false;
  bool _isAnnouncement = false;
  bool _allowComments = true;
  bool _allowShare = true;
  bool _crossPostProfile = false;
  bool _membersOnly = false;
  bool _posting = false;
  bool _draftLoaded = false;

  String get _uid => _sb.auth.currentUser?.id ?? '';
  String get _draftKey => 'comm_post_draft_${widget.communityId}';

  @override
  void initState() {
    super.initState();
    _communityName = widget.communityName ?? 'Community';
    _communityVerified = widget.communityVerified;
    _loadMeta();
    _loadGames();
    _restoreDraft();
  }

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    _pollQuestion.dispose();
    _challengeText.dispose();
    _recruitText.dispose();
    _scrimText.dispose();
    _eventText.dispose();
    _targetSearch.dispose();
    _customRoleCtrl.dispose();
    _rankCtrl.dispose();
    _regionCtrl.dispose();
    _scrimGameCtrl.dispose();
    _scrimFormatCtrl.dispose();
    _scrimRegionCtrl.dispose();
    _eventWhereCtrl.dispose();
    _eventPrizeCtrl.dispose();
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
        _metaLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _metaLoading = false);
    }
  }

  Future<void> _loadGames() async {
    List<String> options = [];
    try {
      final rows = await _sb.from('games').select('name').order('name');
      options = [for (final r in rows) r['name'].toString()];
    } catch (_) {}
    if (options.isEmpty) {
      options = const [
        'Call of Duty: Mobile',
        'EA Sports FC',
        'Free Fire',
        'PUBG Mobile',
        'Valorant',
        'Fortnite',
        'Minecraft',
        'GTA',
        'Rocket League',
        'Asphalt',
      ];
    }
    if (mounted) setState(() => _gameOptions = options);
  }

  Future<void> _restoreDraft() async {
    try {
      final d = await OfflineCache.load(_draftKey);
      if (d is Map && mounted) {
        final m = Map<String, dynamic>.from(d);
        setState(() {
          _type = (m['type'] ?? 'normal').toString();
          _title.text = (m['title'] ?? '').toString();
          _text.text = (m['text'] ?? '').toString();
          _pollQuestion.text = (m['pollQuestion'] ?? '').toString();
          _challengeText.text = (m['challengeText'] ?? '').toString();
          _recruitText.text = (m['recruitText'] ?? '').toString();
          _scrimText.text = (m['scrimText'] ?? '').toString();
          _eventText.text = (m['eventText'] ?? '').toString();
          _customRoleCtrl.text = (m['customRole'] ?? '').toString();
          _rankCtrl.text = (m['rank'] ?? '').toString();
          _regionCtrl.text = (m['region'] ?? '').toString();
          _scrimGameCtrl.text = (m['scrimGame'] ?? '').toString();
          _scrimFormatCtrl.text = (m['scrimFormatText'] ?? '').toString();
          _scrimRegionCtrl.text = (m['scrimRegion'] ?? '').toString();
          _eventWhereCtrl.text = (m['eventWhere'] ?? '').toString();
          _eventPrizeCtrl.text = (m['eventPrize'] ?? '').toString();
          _gameTags = [
            for (final g in (m['gameTags'] as List? ?? const []))
              g.toString()
          ];
          _rolesNeeded = [
            for (final r in (m['rolesNeeded'] as List? ?? const []))
              r.toString()
          ];
          _scrimFormat = (m['scrimFormat'] ?? '').toString();
          _pinToCommunity = m['pin'] == true;
          _isAnnouncement = m['announce'] == true;
          _allowComments = m['allowComments'] != false;
          _allowShare = m['allowShare'] != false;
          _crossPostProfile = m['crossPost'] == true;
          _membersOnly = m['membersOnly'] == true;
          _draftLoaded = true;
        });
      } else {
        _draftLoaded = true;
      }
    } catch (_) {
      _draftLoaded = true;
    }
  }

  Future<void> _saveDraft() async {
    try {
      await OfflineCache.save(_draftKey, {
        'type': _type,
        'title': _title.text,
        'text': _text.text,
        'pollQuestion': _pollQuestion.text,
        'pollOptions': [for (final c in _pollOpts) c.text],
        'challengeText': _challengeText.text,
        'recruitText': _recruitText.text,
        'scrimText': _scrimText.text,
        'eventText': _eventText.text,
        'customRole': _customRoleCtrl.text,
        'rank': _rankCtrl.text,
        'region': _regionCtrl.text,
        'scrimGame': _scrimGameCtrl.text,
        'scrimFormatText': _scrimFormatCtrl.text,
        'scrimRegion': _scrimRegionCtrl.text,
        'eventWhere': _eventWhereCtrl.text,
        'eventPrize': _eventPrizeCtrl.text,
        'gameTags': _gameTags,
        'rolesNeeded': _rolesNeeded,
        'scrimFormat': _scrimFormat,
        'pin': _pinToCommunity,
        'announce': _isAnnouncement,
        'allowComments': _allowComments,
        'allowShare': _allowShare,
        'crossPost': _crossPostProfile,
        'membersOnly': _membersOnly,
      });
      _toast('Draft saved');
    } catch (_) {
      _toast('Could not save draft.');
    }
  }

  Future<void> _clearDraft() async {
    try {
      await OfflineCache.save(_draftKey, {});
    } catch (_) {}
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

  Future<void> _pickSticker() async {
    final res = await showStickerPicker(context);
    if (res == null) return;
    setState(() {
      _stickerPath = res.localPath;
      _stickerIsVideo = res.isVideo;
    });
  }

  Future<void> _pickGameTags() async {
    final selected = <String>{..._gameTags};
    final ctrl = TextEditingController();
    String q = '';
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      backgroundColor: _panel,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final filtered = q.trim().isEmpty
              ? _gameOptions
              : _gameOptions
                  .where((g) =>
                      g.toLowerCase().contains(q.trim().toLowerCase()))
                  .toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.62,
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    const Text('Tag Games (up to 3)',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600)),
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
                            const Icon(Icons.search,
                                color: _grey, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: ctrl,
                                onChanged: (v) => setLocal(() => q = v),
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 14),
                                decoration: const InputDecoration(
                                  hintText: 'Search games...',
                                  hintStyle:
                                      TextStyle(color: _grey, fontSize: 13.5),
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
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final g = filtered[i];
                          final on = selected.contains(g);
                          return ListTile(
                            dense: true,
                            title: Text(g,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 13.5)),
                            trailing: on
                                ? const Icon(Icons.check,
                                    color: Colors.white, size: 18)
                                : null,
                            onTap: () {
                              setLocal(() {
                                if (on) {
                                  selected.remove(g);
                                } else if (selected.length < 3) {
                                  selected.add(g);
                                }
                              });
                            },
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
                            ),
                            onPressed: () =>
                                Navigator.of(sheet).pop(selected.toList()),
                            child: const Text('Done'),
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
    ctrl.dispose();
    if (result != null && mounted) setState(() => _gameTags = result);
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
                    const Text('Choose community to challenge',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600)),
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
                            const Icon(Icons.search,
                                color: _grey, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _targetSearch,
                                onChanged: (v) => setLocal(() => q = v),
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 14),
                                decoration: const InputDecoration(
                                  hintText: 'Search communities...',
                                  hintStyle:
                                      TextStyle(color: _grey, fontSize: 13),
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
                              child: Text('No community found.',
                                  style: TextStyle(color: _grey)))
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (_, i) {
                                final c = filtered[i];
                                return ListTile(
                                  leading: CommunityAvatar(
                                    url: c['avatar_url']?.toString(),
                                    size: 40,
                                  ),
                                  title: Row(children: [
                                    Flexible(
                                      child: Text(c['name'].toString(),
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600)),
                                    ),
                                    if (c['is_verified'] == true) ...[
                                      const SizedBox(width: 5),
                                      const VerifiedBadge(size: 14),
                                    ],
                                    if (c['is_private'] == true) ...[
                                      const SizedBox(width: 5),
                                      const Icon(Icons.lock_outline,
                                          size: 13, color: _grey),
                                    ],
                                  ]),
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

  Future<DateTime?> _pickDateTime({DateTime? initial}) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: initial ?? now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: Colors.white,
            onPrimary: Colors.black,
            surface: _panel,
            onSurface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial ?? now),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: Colors.white,
            onPrimary: Colors.black,
            surface: _panel,
            onSurface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (time == null) return date;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  String _fmtDt(DateTime d) {
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${m[d.month - 1]} ${d.year}, $hh:$mm';
  }

  void _addCustomRole() {
    final r = _customRoleCtrl.text.trim();
    if (r.isEmpty) return;
    if (!_rolesNeeded.contains(r)) {
      setState(() => _rolesNeeded.add(r));
    }
    _customRoleCtrl.clear();
  }

  void _addScrimFormat() {
    final v = _scrimFormatCtrl.text.trim();
    if (v.isEmpty) return;
    setState(() => _scrimFormat = v);
    _scrimFormatCtrl.clear();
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

  Future<String?> _uploadSticker(String localPath, bool isVideo) async {
    try {
      final f = File(localPath);
      if (!f.existsSync()) return null;
      final ext = isVideo ? 'mp4' : 'png';
      final mime = isVideo ? 'video/mp4' : 'image/png';
      final path =
          '$_uid/commstk_${widget.communityId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _sb.storage.from('post-images').uploadBinary(
        path,
        await f.readAsBytes(),
        fileOptions: FileOptions(contentType: mime, upsert: true),
      );
      return _sb.storage.from('post-images').getPublicUrl(path);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _buildDetails() {
    return {
      if (_title.text.trim().isNotEmpty) 'title': _title.text.trim(),
      if (_type == 'recruit')
        'recruit': {
          'roles': _rolesNeeded,
          'rank': _rankCtrl.text.trim(),
          'region': _regionCtrl.text.trim(),
        },
      if (_type == 'scrim')
        'scrim': {
          'game': _scrimGameCtrl.text.trim(),
          'format': _scrimFormat,
          'when': _scheduledAt?.toIso8601String(),
          'region': _scrimRegionCtrl.text.trim(),
        },
      if (_type == 'event')
        'event': {
          'when': _eventWhen?.toIso8601String(),
          'where': _eventWhereCtrl.text.trim(),
          'prize': _eventPrizeCtrl.text.trim(),
        },
      if (_type == 'poll')
        'poll_meta': {
          'multiple': _pollMultiple,
          'anonymous': _pollAnonymous,
        },
    };
  }

  String _composeBody() {
    final base = switch (_type) {
      'poll' => _pollQuestion.text.trim(),
      'challenge' => _challengeText.text.trim().isEmpty
          ? 'Challenge request'
          : _challengeText.text.trim(),
      'recruit' => _recruitText.text.trim(),
      'scrim' => _scrimText.text.trim(),
      'event' => _eventText.text.trim(),
      _ => _text.text.trim(),
    };
    final title = _title.text.trim();
    final lines = <String>[];
    if (title.isNotEmpty) lines.add('$title\n');
    if (base.isNotEmpty) lines.add(base);
    if (_type == 'recruit') {
      if (_rolesNeeded.isNotEmpty) {
        lines.add('Roles needed: ${_rolesNeeded.join(', ')}');
      }
      if (_rankCtrl.text.trim().isNotEmpty) {
        lines.add('Rank/Level: ${_rankCtrl.text.trim()}');
      }
      if (_regionCtrl.text.trim().isNotEmpty) {
        lines.add('Region/Timezone: ${_regionCtrl.text.trim()}');
      }
    } else if (_type == 'scrim') {
      if (_scrimFormat.isNotEmpty) lines.add('Format: $_scrimFormat');
      if (_scrimGameCtrl.text.trim().isNotEmpty) {
        lines.add('Game: ${_scrimGameCtrl.text.trim()}');
      }
      if (_scheduledAt != null) {
        lines.add('When: ${_fmtDt(_scheduledAt!)}');
      }
      if (_scrimRegionCtrl.text.trim().isNotEmpty) {
        lines.add('Region: ${_scrimRegionCtrl.text.trim()}');
      }
    } else if (_type == 'event') {
      if (_eventWhen != null) lines.add('When: ${_fmtDt(_eventWhen!)}');
      if (_eventWhereCtrl.text.trim().isNotEmpty) {
        lines.add('Where: ${_eventWhereCtrl.text.trim()}');
      }
      if (_eventPrizeCtrl.text.trim().isNotEmpty) {
        lines.add('Prize: ${_eventPrizeCtrl.text.trim()}');
      }
    } else if (_type == 'poll') {
      if (_pollMultiple) lines.add('Multi-select poll');
      if (_pollAnonymous) lines.add('Anonymous poll');
    }
    if (_scheduledAt != null && _type != 'scrim' && _type != 'event') {
      lines.add('Scheduled for: ${_fmtDt(_scheduledAt!)}');
    }
    return lines.join('\n').trim();
  }

  Future<void> _insertWithFallback(Map<String, dynamic> payload) async {
    var current = Map<String, dynamic>.from(payload);
    for (var i = 0; i < 8; i++) {
      try {
        await _sb.from('posts').insert(current);
        return;
      } on PostgrestException catch (e) {
        final msg = e.message.toLowerCase();
        final missingCol = e.code == '42703' ||
            e.code == 'PGRST204' ||
            msg.contains('column');
        if (!missingCol) rethrow;
        // remove one unknown column if named, else strip extended keys
        final RegExpMatch? match =
            RegExp("column [\"']?([a-zA-Z0-9_]+)[\"']?")
                .firstMatch(e.message);
        if (match != null && match.group(1) != null) {
          final col = match.group(1)!;
          if (current.containsKey(col) && col != 'community_id') {
            current.remove(col);
            continue;
          }
        }
        const extended = [
          'title',
          'is_pinned',
          'is_announcement',
          'scheduled_at',
          'cross_post_profile',
          'members_only',
          'post_meta',
          'sticker_url',
          'sticker_video',
          'poll_multiple',
          'poll_anonymous',
        ];
        var removed = false;
        for (final k in extended) {
          if (current.containsKey(k)) {
            current.remove(k);
            removed = true;
            break;
          }
        }
        if (!removed) rethrow;
      }
    }
    await _sb.from('posts').insert(current);
  }

  Future<void> _submit() async {
    if (_posting) return;
    if (!_isAdmin) {
      _toast('Only community admins can post.');
      return;
    }

    String postType = 'normal';
    String body = _composeBody();
    List<Map<String, String>> pollOpts = [];
    String? pollEndsAt;
    String? targetCid;

    if (_type == 'poll') {
      postType = 'poll';
      for (var i = 0; i < _pollOpts.length; i++) {
        final t = _pollOpts[i].text.trim();
        if (t.isNotEmpty) pollOpts.add({'id': 'o${i + 1}', 'text': t});
      }
      if (_pollQuestion.text.trim().isEmpty || pollOpts.length < 2) {
        _toast('Poll needs a question and at least 2 options.');
        return;
      }
      if (_pollDuration == '24h') {
        pollEndsAt = DateTime.now()
            .toUtc()
            .add(const Duration(hours: 24))
            .toIso8601String();
      } else if (_pollDuration == '3d') {
        pollEndsAt = DateTime.now()
            .toUtc()
            .add(const Duration(days: 3))
            .toIso8601String();
      } else if (_pollDuration == '7d') {
        pollEndsAt = DateTime.now()
            .toUtc()
            .add(const Duration(days: 7))
            .toIso8601String();
      }
    } else if (_type == 'challenge') {
      postType = 'challenge';
      targetCid = _targetCommunity?['id']?.toString();
      if (targetCid == null || targetCid.isEmpty) {
        _toast('Pick the community to challenge.');
        return;
      }
      if (body.isEmpty) body = 'Challenge request';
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
    } else if (_type == 'recruit') {
      postType = 'recruit';
      if (body.isEmpty) {
        _toast('Describe who you are recruiting.');
        return;
      }
    } else if (_type == 'scrim') {
      postType = 'scrim';
      if (_scrimFormat.isEmpty) {
        _toast('Pick or enter a scrim format (e.g. 1v1, 4v4).');
        return;
      }
      if (body.isEmpty) body = 'LFG / Scrim $_scrimFormat';
    } else if (_type == 'event') {
      postType = 'event';
      if (_eventWhen == null) {
        _toast('Pick an event date and time.');
        return;
      }
      if (body.isEmpty) body = 'Community event';
    } else {
      postType = 'normal';
      if (body.isEmpty && _pics.isEmpty && _stickerPath == null) {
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
        if (f.existsSync()) videoUrl = await _uploadVideo(f);
      }

      String? stickerUrl;
      if (_stickerPath != null) {
        stickerUrl = await _uploadSticker(_stickerPath!, _stickerIsVideo);
      }

      final details = _buildDetails();
      final basePayload = <String, dynamic>{
        'author_id': _uid,
        'community_id': widget.communityId,
        'body': body.isEmpty ? null : body,
        'post_type': postType,
        'audience': _membersOnly ? 'community' : 'public',
        'visibility': _membersOnly ? 'community' : 'public',
        'allow_comments': _allowComments,
        'allow_share': _allowShare,
        'image_urls': imageUrls,
        'image_ratios': imageRatios,
        if (videoUrl != null) 'video_url': videoUrl,
        if (_gameTags.isNotEmpty) 'game_tags': _gameTags,
        if (postType == 'poll') 'poll_options': pollOpts,
        if (pollEndsAt != null) 'poll_ends_at': pollEndsAt,
        if (targetCid != null) 'challenge_target_community_id': targetCid,
      };
      final payload = <String, dynamic>{
        ...basePayload,
        if (_title.text.trim().isNotEmpty) 'title': _title.text.trim(),
        'is_pinned': _pinToCommunity,
        'is_announcement': _isAnnouncement,
        if (_scheduledAt != null)
          'scheduled_at': _scheduledAt!.toUtc().toIso8601String(),
        'cross_post_profile': _crossPostProfile,
        'members_only': _membersOnly,
        if (details.isNotEmpty) 'post_meta': details,
        if (stickerUrl != null) 'sticker_url': stickerUrl,
        if (stickerUrl != null) 'sticker_video': _stickerIsVideo,
        if (postType == 'poll') 'poll_multiple': _pollMultiple,
        if (postType == 'poll') 'poll_anonymous': _pollAnonymous,
      };

      await _insertWithFallback(payload);

      if (postType == 'challenge' && targetCid != null) {
        try {
          final baseLookup = _sb
              .from('posts')
              .select('id')
              .eq('author_id', _uid)
              .eq('community_id', widget.communityId);
          final row = await (body.isEmpty
                  ? baseLookup.isFilter('body', null)
                  : baseLookup.eq('body', body))
              .order('created_at', ascending: false)
              .limit(1)
              .maybeSingle();
          if (row != null) {
            await _sb.from('community_challenges').upsert({
              'post_id': row['id'],
              'from_community_id': widget.communityId,
              'to_community_id': targetCid,
              'status': 'pending',
            }, onConflict: 'post_id');
          }
        } catch (_) {}
      }

      await _clearDraft();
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
                    style:
                        const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Option ${i + 1}',
                      hintStyle:
                          const TextStyle(color: _grey, fontSize: 13.5),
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
                      setState(() => _pollOpts.removeAt(i).dispose());
                    },
                    icon: const Icon(Icons.close, color: _grey, size: 18),
                  ),
              ],
            ),
          ),
        if (_pollOpts.length < 6)
          TextButton.icon(
            onPressed: () =>
                setState(() => _pollOpts.add(TextEditingController())),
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
                        color: _pollDuration == d ? Colors.white : _border),
                  ),
                  child: Text(
                    d,
                    style: TextStyle(
                      color: _pollDuration == d ? Colors.white : _grey,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _miniSwitch(
                'Multi-select',
                _pollMultiple,
                (v) => setState(() => _pollMultiple = v),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _miniSwitch(
                'Anonymous',
                _pollAnonymous,
                (v) => setState(() => _pollAnonymous = v),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _miniSwitch(
      String label, bool value, ValueChanged<bool> onChanged) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style:
                    const TextStyle(color: Colors.white70, fontSize: 12)),
          ),
          Transform.scale(
            scale: 0.72,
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
                  CommunityAvatar(url: t['avatar_url']?.toString(), size: 36)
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
        const Text('Message / match details (optional)',
            style: TextStyle(color: _grey, fontSize: 11.5)),
      ],
    );
  }

  Widget _recruitSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('ROLES NEEDED (tap suggestions or add your own)',
            style: TextStyle(color: _grey, fontSize: 11)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final r in _roleSuggestions)
              GestureDetector(
                onTap: () => setState(() {
                  if (_rolesNeeded.contains(r)) {
                    _rolesNeeded.remove(r);
                  } else {
                    _rolesNeeded.add(r);
                  }
                }),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: _rolesNeeded.contains(r)
                        ? const Color(0xFF222226)
                        : _panel,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: _rolesNeeded.contains(r)
                            ? Colors.white
                            : _border),
                  ),
                  child: Text(
                    r,
                    style: TextStyle(
                      color:
                          _rolesNeeded.contains(r) ? Colors.white : _grey,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (_rolesNeeded.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in _rolesNeeded)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B1F27),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(r,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 11.5)),
                      const SizedBox(width: 5),
                      GestureDetector(
                        onTap: () =>
                            setState(() => _rolesNeeded.remove(r)),
                        child:
                            const Icon(Icons.close, color: _grey, size: 13),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customRoleCtrl,
                style:
                    const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration:
                    _inputDec('Add custom role (e.g. Driver, Striker)'),
                onSubmitted: (_) => _addCustomRole(),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: _addCustomRole,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: _border),
              ),
              child: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _rankCtrl,
                style:
                    const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: _inputDec('Rank / Level (optional)'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _regionCtrl,
                style:
                    const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: _inputDec('Region / Timezone (optional)'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _scrimSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _scrimGameCtrl,
          style: const TextStyle(color: Colors.white, fontSize: 13.5),
          decoration: _inputDec('Game / Mode (optional)'),
        ),
        const SizedBox(height: 10),
        const Text('FORMAT / TEAM SIZE (pick or type custom)',
            style: TextStyle(color: _grey, fontSize: 11)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in _scrimFormats)
              GestureDetector(
                onTap: () => setState(() => _scrimFormat = f),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: _scrimFormat == f
                        ? const Color(0xFF222226)
                        : _panel,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: _scrimFormat == f ? Colors.white : _border),
                  ),
                  child: Text(
                    f,
                    style: TextStyle(
                      color: _scrimFormat == f ? Colors.white : _grey,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (_scrimFormat.isNotEmpty &&
            !_scrimFormats.contains(_scrimFormat)) ...[
          const SizedBox(height: 8),
          Text('Selected: $_scrimFormat',
              style: const TextStyle(color: _soft, fontSize: 12)),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _scrimFormatCtrl,
                style:
                    const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration:
                    _inputDec('Custom format (e.g. 10v10, 1v1)'),
                onSubmitted: (_) => _addScrimFormat(),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: _addScrimFormat,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: _border),
              ),
              child: const Text('Set'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () async {
                  final d = await _pickDateTime(initial: _scheduledAt);
                  if (d != null) setState(() => _scheduledAt = d);
                },
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: _panel,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today_rounded,
                          color: Colors.white70, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _scheduledAt == null
                              ? 'When (optional)'
                              : _fmtDt(_scheduledAt!),
                          style: TextStyle(
                            color:
                                _scheduledAt == null ? _grey : Colors.white,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _scrimRegionCtrl,
                style:
                    const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: _inputDec('Region (optional)'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _eventSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () async {
            final d = await _pickDateTime(initial: _eventWhen);
            if (d != null) setState(() => _eventWhen = d);
          },
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                const Icon(Icons.event_rounded,
                    color: Colors.white70, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _eventWhen == null
                        ? 'Event date & time (required)'
                        : _fmtDt(_eventWhen!),
                    style: TextStyle(
                      color: _eventWhen == null ? _grey : Colors.white,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _eventWhereCtrl,
          style: const TextStyle(color: Colors.white, fontSize: 13.5),
          decoration: _inputDec('Location / Platform (optional)'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _eventPrizeCtrl,
          style: const TextStyle(color: Colors.white, fontSize: 13.5),
          decoration: _inputDec('Prize / Details (optional)'),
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
                    v == null ? 'Pick video (up to 60s)' : v.name,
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

  Widget _settingsCard() {
    Widget row(
      IconData icon,
      String label,
      bool value,
      ValueChanged<bool> onChanged,
    ) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          children: [
            Icon(icon, color: Colors.white70, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label,
                  style:
                      const TextStyle(color: Colors.white, fontSize: 13.5)),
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

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          row(Icons.push_pin_outlined, 'Pin to community', _pinToCommunity,
              (v) => setState(() => _pinToCommunity = v)),
          row(Icons.campaign_outlined, 'Mark as announcement',
              _isAnnouncement, (v) => setState(() => _isAnnouncement = v)),
          row(Icons.mode_comment_outlined, 'Allow comments', _allowComments,
              (v) => setState(() => _allowComments = v)),
          row(Icons.share_outlined, 'Allow share', _allowShare,
              (v) => setState(() => _allowShare = v)),
          row(Icons.person_outline, 'Cross-post to profile',
              _crossPostProfile,
              (v) => setState(() => _crossPostProfile = v)),
          row(Icons.lock_outline, 'Members only', _membersOnly,
              (v) => setState(() => _membersOnly = v)),
        ],
      ),
    );
  }

  Widget _previewCard() {
    final title = _title.text.trim();
    final body = _composeBody();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('PREVIEW',
              style: TextStyle(
                  color: _grey,
                  fontSize: 11,
                  letterSpacing: 1,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Row(
            children: [
              CommunityAvatar(url: _communityAvatar, size: 30),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _communityName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700),
                ),
              ),
              if (_pinToCommunity)
                const Icon(Icons.push_pin, color: _soft, size: 15),
            ],
          ),
          if (title.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(title,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700)),
          ],
          if (body.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              body,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white70, fontSize: 13, height: 1.35),
            ),
          ],
          if (_gameTags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final g in _gameTags)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1B1F27),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(g,
                        style:
                            const TextStyle(color: _soft, fontSize: 11)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  InputDecoration _inputDec(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: _grey, fontSize: 13),
        filled: true,
        fillColor: _panel,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white54),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_metaLoading) {
      return const Scaffold(
        backgroundColor: _bg,
        body: Center(
          child:
              CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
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
            _type == 'video' ||
            _type == 'recruit' ||
            _type == 'scrim' ||
            _type == 'event' ||
            _text.text.trim().isNotEmpty ||
            _title.text.trim().isNotEmpty ||
            _pics.isNotEmpty ||
            _stickerPath != null);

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
                      child: Icon(Icons.close,
                          color: Colors.white, size: 22),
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
                  TextButton(
                    onPressed: _posting ? null : _saveDraft,
                    child: const Text('Draft',
                        style: TextStyle(color: _grey, fontSize: 12.5)),
                  ),
                  GestureDetector(
                    onTap: canSubmit ? _submit : null,
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: canSubmit
                            ? Colors.white
                            : const Color(0xFF1B1B1F),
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
                        _typeChip('normal', 'Photos / Text',
                            Icons.photo_outlined),
                        _typeChip(
                            'poll', 'Poll', Icons.bar_chart_rounded),
                        _typeChip('challenge', 'Vs Community',
                            Icons.sports_kabaddi_outlined),
                        _typeChip(
                          'video',
                          'Video',
                          Icons.videocam_outlined,
                          enabled: _communityVerified,
                          disabledNote:
                              'Only verified communities can post videos.',
                        ),
                        _typeChip(
                            'recruit', 'Recruitment', Icons.group_add_outlined),
                        _typeChip('scrim', 'LFG / Scrim',
                            Icons.sports_esports_outlined),
                        _typeChip(
                            'event', 'Event', Icons.event_available_outlined),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _title,
                      onChanged: (_) => setState(() {}),
                      maxLength: 80,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600),
                      decoration: const InputDecoration(
                        hintText: 'Title (optional)',
                        hintStyle:
                            TextStyle(color: _grey, fontSize: 15),
                        counterText: '',
                        border: InputBorder.none,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (_type == 'poll') ...[
                      TextField(
                        controller: _pollQuestion,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15),
                        decoration: const InputDecoration(
                          hintText: 'Ask a question...',
                          hintStyle:
                              TextStyle(color: _grey, fontSize: 15),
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
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15),
                        decoration: const InputDecoration(
                          hintText: 'Say something to them...',
                          hintStyle:
                              TextStyle(color: _grey, fontSize: 14.5),
                          border: InputBorder.none,
                        ),
                      ),
                    ] else if (_type == 'recruit') ...[
                      _recruitSection(),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _recruitText,
                        onChanged: (_) => setState(() {}),
                        minLines: 2,
                        maxLines: 4,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15),
                        decoration: const InputDecoration(
                          hintText:
                              'Describe who you are recruiting...',
                          hintStyle:
                              TextStyle(color: _grey, fontSize: 14.5),
                          border: InputBorder.none,
                        ),
                      ),
                    ] else if (_type == 'scrim') ...[
                      _scrimSection(),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _scrimText,
                        onChanged: (_) => setState(() {}),
                        minLines: 2,
                        maxLines: 4,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15),
                        decoration: const InputDecoration(
                          hintText:
                              'Match details / notes (optional)...',
                          hintStyle:
                              TextStyle(color: _grey, fontSize: 14.5),
                          border: InputBorder.none,
                        ),
                      ),
                    ] else if (_type == 'event') ...[
                      _eventSection(),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _eventText,
                        onChanged: (_) => setState(() {}),
                        minLines: 2,
                        maxLines: 4,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15),
                        decoration: const InputDecoration(
                          hintText: 'Event details...',
                          hintStyle:
                              TextStyle(color: _grey, fontSize: 14.5),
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
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15),
                        decoration: const InputDecoration(
                          hintText: 'Caption...',
                          hintStyle:
                              TextStyle(color: _grey, fontSize: 14.5),
                          border: InputBorder.none,
                        ),
                      ),
                    ] else ...[
                      TextField(
                        controller: _text,
                        onChanged: (_) => setState(() {}),
                        minLines: 3,
                        maxLines: 6,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15.5),
                        decoration: const InputDecoration(
                          hintText: 'Write a community post...',
                          hintStyle:
                              TextStyle(color: _grey, fontSize: 15),
                          border: InputBorder.none,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _photosSection(),
                    ],
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        GestureDetector(
                          onTap: _pickGameTags,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: _panel,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: _gameTags.isNotEmpty
                                      ? Colors.white
                                      : _border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.sports_esports_outlined,
                                    color: Colors.white70, size: 15),
                                const SizedBox(width: 6),
                                Text(
                                  _gameTags.isEmpty
                                      ? 'Tag games'
                                      : _gameTags.join(', '),
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: _pickSticker,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: _panel,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: _stickerPath != null
                                      ? Colors.white
                                      : _border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.emoji_emotions_outlined,
                                    color: Colors.white70, size: 15),
                                const SizedBox(width: 6),
                                Text(
                                  _stickerPath == null
                                      ? 'Sticker'
                                      : 'Sticker ✓',
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    GestureDetector(
                      onTap: () async {
                        final d =
                            await _pickDateTime(initial: _scheduledAt);
                        if (d != null) setState(() => _scheduledAt = d);
                      },
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: _panel,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _border),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.schedule_rounded,
                                color: Colors.white70, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _scheduledAt == null
                                    ? 'Schedule post (optional)'
                                    : 'Scheduled: ${_fmtDt(_scheduledAt!)}',
                                style: TextStyle(
                                  color: _scheduledAt == null
                                      ? _grey
                                      : Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            if (_scheduledAt != null)
                              GestureDetector(
                                onTap: () =>
                                    setState(() => _scheduledAt = null),
                                child: const Icon(Icons.close,
                                    color: _grey, size: 16),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _settingsCard(),
                    const SizedBox(height: 14),
                    _previewCard(),
                    const SizedBox(height: 20),
                    Center(
                      child: Text(
                        'Posting to $_communityName',
                        style: const TextStyle(
                            color: _grey, fontSize: 11.5),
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