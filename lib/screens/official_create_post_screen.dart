// official_create_post_screen.dart
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../offline_cache.dart';
import '../v_media_fast.dart';
import 'sponsor_catalog.dart';

const _grey = Color(0xFF8A8A90);
const _bg = Color(0xFF08080A);
const _panel = Color(0xFF121215);
const _border = Color(0xFF26262B);
const _danger = Color(0xFFFF5C6C);

class OfficialPostData {
  const OfficialPostData({
    required this.type,
    required this.body,
    this.link,
    this.cta,
    this.objective,
    this.duration,
    this.targetGame,
    this.targetApp,
    this.targetCountry,
    this.noteToAdmin,
    this.mediaPath,
    this.mediaIsVideo = false,
    this.allowComments = true,
    this.allowShare = true,
    this.pinned = false,
    this.giveawayWinners,
    this.giveawayRules,
    this.giveawayEndsAt,
    this.releaseAt,
    this.eventAt,
    this.eventPrize,
    this.pollOptions,
    this.expiry,
    this.gameTags = const [],
    this.audioBytes,
    this.audioName = '',
    this.audioExt = 'm4a',
  });

  final String type;
  final String body;
  final String? link;
  final String? cta;
  final String? objective;
  final String? duration;
  final String? targetGame;
  final String? targetApp;
  final String? targetCountry;
  final String? noteToAdmin;
  final String? mediaPath;
  final bool mediaIsVideo;
  final bool allowComments;
  final bool allowShare;
  final bool pinned;
  final int? giveawayWinners;
  final List<String>? giveawayRules;
  final DateTime? giveawayEndsAt;
  final DateTime? releaseAt;
  final DateTime? eventAt;
  final String? eventPrize;
  final List<String>? pollOptions;
  final String? expiry;
  final List<String> gameTags;
  final Uint8List? audioBytes;
  final String audioName;
  final String audioExt;
}

class _TypeOpt {
  const _TypeOpt(this.id, this.label, this.icon);
  final String id;
  final String label;
  final IconData icon;
}

const _typeOpts = [
  _TypeOpt('announcement', 'Announcement', Icons.campaign_rounded),
  _TypeOpt('sponsored', 'Sponsored', Icons.bolt_rounded),
  _TypeOpt('giveaway', 'Giveaway', Icons.card_giftcard_rounded),
  _TypeOpt('drop', 'Drop', Icons.rocket_launch_rounded),
  _TypeOpt('event', 'Event', Icons.event_rounded),
  _TypeOpt('poll', 'Poll', Icons.poll_rounded),
];

Future<OfficialPostData?> openOfficialCreatePostScreen(
  BuildContext context, {
  String accountName = 'Official Account',
  List<String> games = const [],
  List<String> apps = const [],
  List<String> countries = const [],
}) {
  return Navigator.of(context).push<OfficialPostData>(
    MaterialPageRoute(
      builder: (_) => OfficialCreatePostScreen(
        accountName: accountName,
        games: games,
        apps: apps,
        countries: countries,
      ),
    ),
  );
}

String _fmtDate(DateTime d) {
  const m = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

class OfficialCreatePostScreen extends StatefulWidget {
  const OfficialCreatePostScreen({
    super.key,
    this.accountName = 'Official Account',
    this.games = const [],
    this.apps = const [],
    this.countries = const [],
  });

  final String accountName;
  final List<String> games;
  final List<String> apps;
  final List<String> countries;

  @override
  State<OfficialCreatePostScreen> createState() =>
      _OfficialCreatePostScreenState();
}

class _OfficialCreatePostScreenState extends State<OfficialCreatePostScreen> {
  final _sb = Supabase.instance.client;
  final _body = TextEditingController();
  final _link = TextEditingController();
  final _note = TextEditingController();
  final _prize = TextEditingController();
  final _pollCtrls = <TextEditingController>[];

  String _type = 'announcement';
  String _cta = 'Visit';
  String _objective = 'Traffic';
  String _sponsorDuration = '24h';
  String _announcementDuration = '24h';
  String _game = '';
  String _app = '';
  String _country = '';

  String? _mediaPath;
  bool _mediaIsVideo = false;

  List<String> _gameTags = [];

  Uint8List? _audio;
  String _audioName = '';
  String _audioExt = 'm4a';
  static const _maxAudio = 10 * 1024 * 1024;
  static const _audioTypes = {
    'm4a': 'audio/mp4',
    'mp3': 'audio/mpeg',
    'aac': 'audio/aac',
    'wav': 'audio/wav',
    'ogg': 'audio/ogg',
    'webm': 'audio/webm',
  };

  bool _allowComments = true;
  bool _allowShare = true;
  bool _pinned = false;

  int _winners = 1;
  final Set<String> _rules = {'Follow', 'Like'};
  DateTime? _giveawayEnds;
  DateTime? _releaseAt;
  DateTime? _eventAt;

  bool _posting = false;

  static const _ctas = [
    'Visit',
    'Play',
    'Shop',
    'Learn more',
    'Install now',
    'Sign up',
    'Event sign',
    'Connect',
  ];

  static const _objectives = [
    'Awareness',
    'Traffic',
    'Engagement',
    'App Installs',
    'Sign-ups',
    'Event Promo',
    'Community Growth',
  ];

  static const _durations = ['24h', '3d', '7d'];

  @override
  void initState() {
    super.initState();
    _pollCtrls.addAll([TextEditingController(), TextEditingController()]);
    for (final c in [_body, _link, _note, _prize, ..._pollCtrls]) {
      c.addListener(_onChanged);
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in [_body, _link, _note, _prize, ..._pollCtrls]) {
      c.removeListener(_onChanged);
      c.dispose();
    }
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

  List<String> _mergeUnique(List<String> primary, List<String> fallback) {
    final seen = <String>{};
    final out = <String>[];
    for (final raw in [...primary, ...fallback]) {
      final v = raw.trim();
      if (v.isEmpty || v.toLowerCase() == 'any') continue;
      if (seen.add(v.toLowerCase())) out.add(v);
    }
    return out;
  }

  List<String> get _allGames =>
      _mergeUnique(widget.games, SponsorCatalog.allGames);
  List<String> get _allApps =>
      _mergeUnique(widget.apps, SponsorCatalog.allApps);
  List<String> get _allCountries =>
      _mergeUnique(widget.countries, SponsorCatalog.allCountries);

  Uri? _parseHttpUri(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final candidate = trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(candidate);
    if (uri == null || !uri.hasAuthority || !uri.host.contains('.')) {
      return null;
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    return uri;
  }

  bool get _linkValid => _parseHttpUri(_link.text) != null;

  bool get _valid {
    if (_body.text.trim().isEmpty) return false;
    if (_link.text.trim().isNotEmpty && !_linkValid) return false;
    if (_type == 'sponsored' && !_linkValid) return false;
    if (_type == 'poll') {
      final n = _pollCtrls.where((c) => c.text.trim().isNotEmpty).length;
      if (n < 2) return false;
    }
    if (_type == 'giveaway') {
      if (_giveawayEnds == null || _rules.isEmpty) return false;
    }
    if (_type == 'drop' && _releaseAt == null) return false;
    if (_type == 'event' && _eventAt == null) return false;
    return true;
  }

  String get _bodyHint {
    switch (_type) {
      case 'sponsored':
        return "What's the post about? Add your caption...";
      case 'giveaway':
        return 'Describe the giveaway...';
      case 'drop':
        return "What's dropping?";
      case 'event':
        return 'Tell people about the event...';
      case 'poll':
        return 'Ask a question...';
      default:
        return 'Write an announcement...';
    }
  }

  String _typeLabel(String id) {
    for (final o in _typeOpts) {
      if (o.id == id) return o.label;
    }
    return id;
  }

  Future<Uint8List> _compressImage(Uint8List bytes) async {
    if (bytes.length <= 1200 * 1024) return bytes;
    try {
      return await VMediaCache.resizeImageBytes(bytes, maxDim: 1080);
    } catch (_) {
      return bytes;
    }
  }

  Future<double> _ratioOf(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final r = frame.image.width / frame.image.height;
    frame.image.dispose();
    codec.dispose();
    return r;
  }

  Future<void> _pickMedia({required bool video}) async {
    try {
      final picker = ImagePicker();
      final f = video
          ? await picker.pickVideo(source: ImageSource.gallery)
          : await picker.pickImage(
              source: ImageSource.gallery,
              maxWidth: 1600,
              imageQuality: 88,
            );
      if (f == null) return;
      if (!mounted) return;
      setState(() {
        _mediaPath = f.path;
        _mediaIsVideo = video;
      });
    } catch (_) {
      _snack('Could not open picker.');
    }
  }

  Future<void> _pickMusic() async {
    try {
      final f = await openFile(acceptedTypeGroups: [
        XTypeGroup(
          label: 'audio',
          extensions: _audioTypes.keys.toList(),
          mimeTypes: _audioTypes.values.toList(),
        ),
      ]);
      if (f == null) return;
      final ext = f.name.split('.').last.toLowerCase();
      if (!_audioTypes.containsKey(ext)) {
        _snack('Pick an mp3, m4a or wav file.');
        return;
      }
      final bytes = await f.readAsBytes();
      if (!mounted) return;
      if (bytes.length > _maxAudio) {
        _snack('Keep the audio under 10 MB.');
        return;
      }
      setState(() {
        _audio = bytes;
        _audioExt = ext;
        _audioName = f.name.substring(0, f.name.length - ext.length - 1);
      });
    } catch (_) {
      _snack('Could not open that file.');
    }
  }

  Future<void> _pickGame() async {
    List<String> options = [];
    try {
      final rows = await _sb.from('games').select('name').order('name');
      options = [for (final r in rows) r['name'].toString()];
    } catch (_) {}
    if (options.isEmpty) {
      options = _allGames;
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
                        color: const Color(0xFF33333A),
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
                                          ? Colors.white.withAlpha(22)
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
                                  borderRadius: BorderRadius.circular(20)),
                            ),
                            onPressed: () =>
                                Navigator.of(sheet).pop(selected.toList()),
                            child: const Text(
                              'Done',
                              style: TextStyle(
                                  fontSize: 13.5, fontWeight: FontWeight.w700),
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
    if (result != null && mounted) setState(() => _gameTags = result);
  }

  Future<void> _pickDate({
    required DateTime? current,
    required String help,
    required ValueChanged<DateTime> onPicked,
  }) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
      helpText: help,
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
    if (picked != null) setState(() => onPicked(picked));
  }

  void _addPollOption() {
    if (_pollCtrls.length >= 4) return;
    final c = TextEditingController()..addListener(_onChanged);
    setState(() => _pollCtrls.add(c));
  }

  void _removePollOption(int i) {
    if (_pollCtrls.length <= 2) return;
    final c = _pollCtrls.removeAt(i);
    c.removeListener(_onChanged);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
  }

  Future<void> _openPicker({
    required String title,
    required String hint,
    required List<String> items,
    required String current,
    required ValueChanged<String> onPick,
  }) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _panel,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _OfficialCatalogSheet(
        title: title,
        hint: hint,
        items: items,
        current: current,
      ),
    );
    if (picked != null) onPick(picked);
  }

  OfficialPostData _buildData() {
    final linkUri = _parseHttpUri(_link.text);
    return OfficialPostData(
      type: _type,
      body: _body.text.trim(),
      link: linkUri?.toString(),
      cta: (_type == 'sponsored' || linkUri != null) ? _cta : null,
      objective: _type == 'sponsored' ? _objective : null,
      duration: _type == 'sponsored' ? _sponsorDuration : null,
      targetGame: _game.isEmpty ? null : _game,
      targetApp: _type == 'sponsored' && _app.isNotEmpty ? _app : null,
      targetCountry:
          _type == 'sponsored' && _country.isNotEmpty ? _country : null,
      noteToAdmin: _type == 'sponsored' && _note.text.trim().isNotEmpty
          ? _note.text.trim()
          : null,
      mediaPath: _mediaPath,
      mediaIsVideo: _mediaIsVideo,
      allowComments: _allowComments,
      allowShare: _allowShare,
      pinned: _pinned,
      giveawayWinners: _type == 'giveaway' ? _winners : null,
      giveawayRules: _type == 'giveaway' ? _rules.toList() : null,
      giveawayEndsAt: _type == 'giveaway' ? _giveawayEnds : null,
      releaseAt: _type == 'drop' ? _releaseAt : null,
      eventAt: _type == 'event' ? _eventAt : null,
      eventPrize: _type == 'event' && _prize.text.trim().isNotEmpty
          ? _prize.text.trim()
          : null,
      pollOptions: _type == 'poll'
          ? [
              for (final c in _pollCtrls)
                if (c.text.trim().isNotEmpty) c.text.trim(),
            ]
          : null,
      expiry: _type == 'announcement' ? _announcementDuration : null,
      gameTags: _gameTags,
      audioBytes: _audio,
      audioName: _audioName,
      audioExt: _audioExt,
    );
  }

  Future<void> _submit() async {
    if (!_valid || _posting) return;
    final data = _buildData();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _ReviewSheet(
        data: data,
        typeLabel: _typeLabel(data.type),
      ),
    );
    if (ok == true && mounted) {
      await _post(data);
    }
  }

  Future<void> _post(OfficialPostData data) async {
    if (_posting) return;
    setState(() => _posting = true);
    try {
      final uid = _sb.auth.currentUser!.id;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final optimisticId = 'local_post_$stamp';
      final localPaths = <String>[];
      final ratios = <double>[];
      String? videoLocalPath;
      String? videoMime;
      String? videoExt;
      int? videoDurationSec;

      if (_mediaPath != null) {
        final f = File(_mediaPath!);
        if (f.existsSync()) {
          if (_mediaIsVideo) {
            var ext = VMediaCache.extFromName(_mediaPath!);
            if (ext == 'bin' || ext.isEmpty) ext = 'mp4';
            videoLocalPath = await VMediaCache.saveFile(f, ext: ext);
            videoMime = VMediaCache.mimeFromName(videoLocalPath);
            videoExt = VMediaCache.extFromName(videoLocalPath);
            try {
              final ctrl = VideoPlayerController.file(File(videoLocalPath));
              await ctrl.initialize();
              videoDurationSec = ctrl.value.duration.inSeconds;
              await ctrl.dispose();
            } catch (_) {}
          } else {
            final orig = await f.readAsBytes();
            final comp = await _compressImage(orig);
            final mime = VMediaCache.detectMime(comp);
            final ext = VMediaCache.extForMime(mime, fallback: 'jpg');
            final lp = await VMediaCache.saveBytes(comp, ext: ext);
            localPaths.add(lp);
            final r = await _ratioOf(comp);
            ratios.add(double.parse(r.toStringAsFixed(3)));
          }
        }
      }

      String? localAudioPath;
      if (data.audioBytes != null) {
        localAudioPath = await VMediaCache.saveBytes(
          data.audioBytes!,
          ext: data.audioExt,
        );
      }

      final body = data.body;
      final isSponsored = data.type == 'sponsored';
      final link = data.link ?? '';

      Map<String, dynamic>? pollMap;
      if (data.pollOptions != null && data.pollOptions!.isNotEmpty) {
        pollMap = {
          'options': data.pollOptions,
          'duration_days': 1,
          'expires_at': DateTime.now()
              .toUtc()
              .add(const Duration(days: 1))
              .toIso8601String(),
        };
      }

      Map<String, dynamic>? meProfile;
      try {
        final p = await _sb
            .from('profiles')
            .select(
                'display_name, username, avatar_url, is_verified, account_type, paid_verified_until')
            .eq('id', uid)
            .maybeSingle();
        if (p != null) meProfile = Map<String, dynamic>.from(p);
      } catch (_) {}

      final profileMap = <String, dynamic>{
        if (meProfile != null) ...meProfile,
        'id': uid,
        'display_name': meProfile?['display_name'] ?? '',
        'avatar_url': meProfile?['avatar_url'],
        'is_verified': true,
        'account_type': 'official',
      };

      final optimistic = <String, dynamic>{
        'id': optimisticId,
        '_local_id': optimisticId,
        '_pending': true,
        'author_id': uid,
        'body': body,
        'link': link.isEmpty ? null : link,
        'allow_comments': data.allowComments,
        'allow_share': data.allowShare,
        'image_urls': localPaths,
        'image_ratios': ratios,
        'video_url': videoLocalPath,
        'video_duration_sec': videoDurationSec,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'game_tags': data.gameTags,
        if (pollMap != null) 'poll': pollMap,
        'liked': false,
        'like_count': 0,
        'comment_count': 0,
        'is_sponsored': isSponsored,
        'sponsor_type': isSponsored ? 'official' : null,
        'sponsor_status': isSponsored ? 'pending' : null,
        'sponsor_cta': data.cta,
        'profiles': profileMap,
      };

      await OfflineCache.prependToList('home_posts', optimistic, maxItems: 80);
      try {
        await OfflineCache.prependToList('profile_posts_$uid', optimistic,
            maxItems: 80);
      } catch (_) {}

      final payload = <String, dynamic>{
        'optimistic_id': optimisticId,
        'author_id': uid,
        'body': body,
        'link': link.isEmpty ? null : link,
        'allow_comments': data.allowComments,
        'allow_share': data.allowShare,
        'image_local_paths': localPaths,
        'image_ratios': ratios,
        'game_tags': data.gameTags,
        if (pollMap != null) 'poll': pollMap,
        'audience': 'public',
        'visibility': 'public',
        'photo_bucket': 'post-images',
        'audio_local_path': localAudioPath,
        'audio_ext': data.audioExt,
        'audio_mime': _audioTypes[data.audioExt] ?? 'audio/mp4',
        'audio_name': data.audioName,
        'author_profile': profileMap,
        'is_sponsored': isSponsored,
        if (isSponsored) 'sponsor_type': 'official',
        if (isSponsored) 'sponsor_status': 'pending',
        if (data.cta != null) 'sponsor_cta': data.cta,
        if (data.objective != null) 'sponsor_objective': data.objective,
        if (data.duration != null) 'sponsor_duration': data.duration,
        if (data.targetGame != null && data.targetGame!.isNotEmpty)
          'sponsor_target_game': data.targetGame,
        if (data.targetCountry != null && data.targetCountry!.isNotEmpty)
          'sponsor_target_country': data.targetCountry,
        if (data.noteToAdmin != null && data.noteToAdmin!.isNotEmpty)
          'sponsor_note': data.noteToAdmin,
        if (videoLocalPath != null) 'video_local_path': videoLocalPath,
        if (videoLocalPath != null)
          'video_mime': videoMime ?? 'video/mp4',
        if (videoLocalPath != null) 'video_ext': videoExt ?? 'mp4',
        if (videoLocalPath != null) 'video_duration_sec': videoDurationSec,
        if (videoLocalPath != null) 'video_trim_start_ms': 0,
        if (videoLocalPath != null)
          'video_trim_end_ms': ((videoDurationSec ?? 0) * 1000),
      };

      await OfflineCache.queueAction(type: 'post_media', payload: payload);
      unawaited(VMediaOutbox.flush());

      if (!mounted) return;
      setState(() => _posting = false);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _posting = false);
        _snack('Could not prepare post: $e');
      }
    }
  }

  // ---------------------------------------------------------------- helpers

  Widget _sectionHeader(String label, {VoidCallback? onSearch}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: _grey,
                fontSize: 11.5,
                letterSpacing: 0.9,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onSearch != null)
            InkWell(
              onTap: onSearch,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _panel,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _border),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.search_rounded,
                        color: Colors.white70, size: 14),
                    SizedBox(width: 4),
                    Text(
                      'Search',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _field({
    required TextEditingController ctrl,
    required String hint,
    int maxLength = 200,
    int maxLines = 1,
    bool showClear = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: TextField(
        controller: ctrl,
        maxLength: maxLength,
        maxLines: maxLines,
        cursorColor: Colors.white,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        decoration: InputDecoration(
          counterText: '',
          border: InputBorder.none,
          hintText: hint,
          hintStyle: const TextStyle(color: _grey, fontSize: 13.5),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          suffixIcon: showClear && ctrl.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close, color: _grey, size: 17),
                  onPressed: ctrl.clear,
                )
              : null,
        ),
      ),
    );
  }

  Widget _segmented(
    List<String> options,
    String value,
    ValueChanged<String> onPick,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          GestureDetector(
            onTap: () => onPick(o),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: value == o ? Colors.white : _panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: value == o ? Colors.white : _border,
                ),
              ),
              child: Text(
                o,
                style: TextStyle(
                  color: value == o ? Colors.black : Colors.white70,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _targetChips({
    required List<String> suggestions,
    required String selected,
    required ValueChanged<String> onPick,
  }) {
    final chips = <String>['Any'];
    for (final s in suggestions) {
      if (!chips.contains(s)) chips.add(s);
    }
    if (selected.isNotEmpty && !chips.contains(selected)) {
      chips.add(selected);
    }
    return _segmented(
      chips,
      selected.isEmpty ? 'Any' : selected,
      (v) => onPick(v == 'Any' ? '' : v),
    );
  }

  Widget _targetSection({
    required String label,
    required List<String> suggestions,
    required String selected,
    required ValueChanged<String> onPick,
    required String title,
    required String hint,
    required List<String> items,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          label,
          onSearch: () => _openPicker(
            title: title,
            hint: hint,
            items: items,
            current: selected,
            onPick: onPick,
          ),
        ),
        _targetChips(
          suggestions: suggestions,
          selected: selected,
          onPick: onPick,
        ),
      ],
    );
  }

  Widget _multiChips(
    List<String> options,
    Set<String> selected,
    void Function(String) toggle,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          GestureDetector(
            onTap: () => setState(() => toggle(o)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: selected.contains(o) ? Colors.white : _panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected.contains(o) ? Colors.white : _border,
                ),
              ),
              child: Text(
                o,
                style: TextStyle(
                  color: selected.contains(o) ? Colors.black : Colors.white70,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _pillBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool active = false,
    double? maxWidth,
    Widget? trailing,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF222226) : const Color(0xFF111114),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: active ? Colors.white : _border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: active ? Colors.white : _grey),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth ?? 160),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? Colors.white : Colors.white70,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 6),
              trailing,
            ],
          ],
        ),
      ),
    );
  }

  Widget _dateRow(String label, DateTime? value, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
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
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                value == null ? label : _fmtDate(value),
                style: TextStyle(
                  color: value == null ? _grey : Colors.white,
                  fontSize: 13.5,
                ),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: _grey, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _notice(String text) {
    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 2),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111216),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF262B3A)),
      ),
      child: Row(
        children: [
          const Icon(Icons.campaign_rounded,
              color: Colors.white70, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _contentField() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          TextField(
            controller: _body,
            maxLength: 500,
            maxLines: 6,
            minLines: 3,
            cursorColor: Colors.white,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              height: 1.35,
            ),
            decoration: InputDecoration(
              counterText: '',
              border: InputBorder.none,
              hintText: _bodyHint,
              hintStyle: const TextStyle(color: _grey, fontSize: 14.5),
            ),
          ),
          Text(
            '${_body.text.length}/500',
            style: const TextStyle(color: _grey, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _mediaBtn(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white70, size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mediaSection() {
    if (_mediaPath != null) {
      return Container(
        height: 220,
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_mediaIsVideo)
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.play_circle_outline_rounded,
                        color: Colors.white70, size: 44),
                    SizedBox(height: 8),
                    Text(
                      'Video selected',
                      style: TextStyle(color: _grey, fontSize: 12.5),
                    ),
                  ],
                ),
              )
            else
              Image.file(File(_mediaPath!), fit: BoxFit.cover),
            Positioned(
              right: 8,
              top: 8,
              child: GestureDetector(
                onTap: () => setState(() {
                  _mediaPath = null;
                  _mediaIsVideo = false;
                }),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: const BoxDecoration(
                    color: Color(0xCC000000),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close,
                      color: Colors.white, size: 16),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Row(
      children: [
        Expanded(
          child: _mediaBtn(
            Icons.photo_outlined,
            'Photo',
            () => _pickMedia(video: false),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _mediaBtn(
            Icons.videocam_outlined,
            'Video',
            () => _pickMedia(video: true),
          ),
        ),
      ],
    );
  }

  Widget _composerPills() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _pillBtn(
          icon: Icons.sports_esports_outlined,
          label: _gameTags.isEmpty ? 'Tag game' : _gameTags.join(', '),
          active: _gameTags.isNotEmpty,
          maxWidth: 190,
          onTap: _pickGame,
        ),
        _pillBtn(
          icon: Icons.music_note_rounded,
          label: _audio != null ? _audioName : 'Music',
          active: _audio != null,
          maxWidth: 190,
          onTap: _pickMusic,
          trailing: _audio != null
              ? GestureDetector(
                  onTap: () => setState(() {
                    _audio = null;
                    _audioName = '';
                  }),
                  child: const Icon(Icons.close, color: _grey, size: 15),
                )
              : null,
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
              child: Text(
                label,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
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

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          row(
            Icons.mode_comment_outlined,
            'Allow comments',
            _allowComments,
            (v) => setState(() => _allowComments = v),
          ),
          row(
            Icons.share_outlined,
            'Allow share',
            _allowShare,
            (v) => setState(() => _allowShare = v),
          ),
          row(
            Icons.push_pin_outlined,
            'Pin to profile',
            _pinned,
            (v) => setState(() => _pinned = v),
          ),
        ],
      ),
    );
  }

  Widget _linkError() {
    if (_link.text.trim().isEmpty || _linkValid) {
      return const SizedBox.shrink();
    }
    return const Padding(
      padding: EdgeInsets.only(top: 6, left: 4),
      child: Text(
        'Enter a valid website link (e.g. https://example.com).',
        style: TextStyle(color: _danger, fontSize: 11.5),
      ),
    );
  }

  List<Widget> _typeSpecific() {
    final out = <Widget>[];

    if (_type == 'sponsored') {
      out.addAll([
        const SizedBox(height: 4),
        _notice(
          'Sponsored posts are reviewed by V before they go live. '
          'Payment will be requested after approval.',
        ),
        _sectionHeader('DESTINATION LINK'),
        _field(
          ctrl: _link,
          hint: 'https://...',
          maxLength: 300,
          showClear: true,
        ),
        _linkError(),
        _sectionHeader('CALL TO ACTION'),
        _segmented(_ctas, _cta, (v) => setState(() => _cta = v)),
        _sectionHeader('OBJECTIVE'),
        _segmented(
          _objectives,
          _objective,
          (v) => setState(() => _objective = v),
        ),
        _sectionHeader('CAMPAIGN DURATION'),
        _segmented(
          _durations,
          _sponsorDuration,
          (v) => setState(() => _sponsorDuration = v),
        ),
        _targetSection(
          label: 'TARGET GAME (OPTIONAL)',
          suggestions: SponsorCatalog.topGameSuggestions,
          selected: _game,
          onPick: (v) => setState(() => _game = v),
          title: 'Select game',
          hint: 'Search games...',
          items: _allGames,
        ),
        _targetSection(
          label: 'TARGET APP (OPTIONAL)',
          suggestions: SponsorCatalog.topAppSuggestions,
          selected: _app,
          onPick: (v) => setState(() => _app = v),
          title: 'Select app',
          hint: 'Search apps...',
          items: _allApps,
        ),
        _targetSection(
          label: 'TARGET COUNTRY (OPTIONAL)',
          suggestions: SponsorCatalog.topCountrySuggestions,
          selected: _country,
          onPick: (v) => setState(() => _country = v),
          title: 'Select country',
          hint: 'Search countries...',
          items: _allCountries,
        ),
        _sectionHeader('NOTE TO ADMIN (OPTIONAL)'),
        _field(
          ctrl: _note,
          hint: 'Anything we should know about this sponsorship?',
          maxLength: 300,
          maxLines: 3,
        ),
      ]);
    } else if (_type == 'announcement') {
      out.addAll([
        _sectionHeader('EXPIRES IN'),
        _segmented(
          const ['24h', '3d', '7d', 'Never'],
          _announcementDuration == 'never'
              ? 'Never'
              : _announcementDuration,
          (v) => setState(
            () => _announcementDuration = v == 'Never' ? 'never' : v,
          ),
        ),
      ]);
    } else if (_type == 'giveaway') {
      out.addAll([
        _sectionHeader('WINNERS'),
        _segmented(
          const ['1', '3', '5', '10'],
          '$_winners',
          (v) => setState(() => _winners = int.parse(v)),
        ),
        _sectionHeader('ENTRY RULES'),
        _multiChips(
          const ['Follow', 'Like', 'Reply', 'Repost'],
          _rules,
          (o) {
            if (_rules.contains(o)) {
              _rules.remove(o);
            } else {
              _rules.add(o);
            }
          },
        ),
        _sectionHeader('ENDS ON'),
        _dateRow(
          'Pick end date',
          _giveawayEnds,
          () => _pickDate(
            current: _giveawayEnds,
            help: 'Giveaway end date',
            onPicked: (d) => _giveawayEnds = d,
          ),
        ),
      ]);
    } else if (_type == 'drop') {
      out.addAll([
        _targetSection(
          label: 'GAME (OPTIONAL)',
          suggestions: SponsorCatalog.topGameSuggestions,
          selected: _game,
          onPick: (v) => setState(() => _game = v),
          title: 'Select game',
          hint: 'Search games...',
          items: _allGames,
        ),
        _sectionHeader('RELEASE DATE'),
        _dateRow(
          'Pick release date',
          _releaseAt,
          () => _pickDate(
            current: _releaseAt,
            help: 'Release date',
            onPicked: (d) => _releaseAt = d,
          ),
        ),
        _sectionHeader('LINK (OPTIONAL)'),
        _field(
          ctrl: _link,
          hint: 'https://...',
          maxLength: 300,
          showClear: true,
        ),
        _linkError(),
        _sectionHeader('CALL TO ACTION'),
        _segmented(_ctas, _cta, (v) => setState(() => _cta = v)),
      ]);
    } else if (_type == 'event') {
      out.addAll([
        _targetSection(
          label: 'GAME (OPTIONAL)',
          suggestions: SponsorCatalog.topGameSuggestions,
          selected: _game,
          onPick: (v) => setState(() => _game = v),
          title: 'Select game',
          hint: 'Search games...',
          items: _allGames,
        ),
        _sectionHeader('EVENT DATE'),
        _dateRow(
          'Pick event date',
          _eventAt,
          () => _pickDate(
            current: _eventAt,
            help: 'Event date',
            onPicked: (d) => _eventAt = d,
          ),
        ),
        _sectionHeader('PRIZE (OPTIONAL)'),
        _field(
          ctrl: _prize,
          hint: 'e.g. ₦100,000 or in-game items',
          maxLength: 120,
          showClear: true,
        ),
        _sectionHeader('LINK (OPTIONAL)'),
        _field(
          ctrl: _link,
          hint: 'https://...',
          maxLength: 300,
          showClear: true,
        ),
        _linkError(),
        _sectionHeader('CALL TO ACTION'),
        _segmented(_ctas, _cta, (v) => setState(() => _cta = v)),
      ]);
    } else if (_type == 'poll') {
      out.addAll([
        _sectionHeader('OPTIONS'),
        for (var i = 0; i < _pollCtrls.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: _field(
                    ctrl: _pollCtrls[i],
                    hint: 'Option ${i + 1}',
                    maxLength: 80,
                    showClear: true,
                  ),
                ),
                if (_pollCtrls.length > 2)
                  IconButton(
                    onPressed: () => _removePollOption(i),
                    icon: const Icon(Icons.close, color: _grey, size: 18),
                  ),
              ],
            ),
          ),
        if (_pollCtrls.length < 4)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _addPollOption,
              icon: const Icon(Icons.add, color: Colors.white70, size: 16),
              label: const Text(
                'Add option',
                style: TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
            ),
          ),
      ]);
    }

    return out;
  }

  Widget _topBar() {
    final canPost = _valid && !_posting;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 14, 4),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, color: Colors.white, size: 26),
          ),
          const Expanded(
            child: Center(
              child: Text(
                'Official Studio',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          GestureDetector(
            onTap: canPost ? _submit : null,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: canPost ? Colors.white : const Color(0xFF1E1E1E),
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
                        color:
                            canPost ? Colors.black : const Color(0xFF777777),
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _identityRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A1E),
              shape: BoxShape.circle,
              border: Border.all(color: _border),
            ),
            alignment: Alignment.center,
            child: const Text(
              'V',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.accountName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.verified_rounded,
                      color: Colors.white,
                      size: 15,
                    ),
                  ],
                ),
                const Text(
                  'OFFICIAL ACCOUNT',
                  style: TextStyle(
                    color: _grey,
                    fontSize: 10,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _typeChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final o in _typeOpts)
            GestureDetector(
              onTap: () => setState(() => _type = o.id),
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: _type == o.id ? Colors.white : _panel,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _type == o.id ? Colors.white : _border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      o.icon,
                      size: 15,
                      color: _type == o.id ? Colors.black : Colors.white70,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      o.label,
                      style: TextStyle(
                        color: _type == o.id ? Colors.black : Colors.white70,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            _topBar(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  _identityRow(),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _sectionHeader('POST TYPE'),
                  ),
                  _typeChips(),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionHeader('CONTENT'),
                        _contentField(),
                        ..._typeSpecific(),
                        _sectionHeader('MEDIA (OPTIONAL)'),
                        _mediaSection(),
                        const SizedBox(height: 10),
                        _composerPills(),
                        _sectionHeader('POST SETTINGS'),
                        _settingsCard(),
                        const SizedBox(height: 16),
                        const Center(
                          child: Text(
                            'Official posts are reviewed before publishing.\n'
                            'Visible to Public',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _grey,
                              fontSize: 11.5,
                              height: 1.4,
                            ),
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
      ),
    );
  }
}

class _ReviewSheet extends StatelessWidget {
  const _ReviewSheet({required this.data, required this.typeLabel});

  final OfficialPostData data;
  final String typeLabel;

  Widget _row(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              k,
              style: const TextStyle(color: _grey, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              v,
              style: const TextStyle(color: Colors.white, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    rows.add(_row('Type', typeLabel));
    if (data.link != null) rows.add(_row('Link', data.link!));
    if (data.cta != null) rows.add(_row('CTA', data.cta!));
    if (data.objective != null) {
      rows.add(_row('Objective', data.objective!));
    }
    if (data.duration != null) rows.add(_row('Duration', data.duration!));
    if (data.targetGame != null) rows.add(_row('Game', data.targetGame!));
    if (data.targetApp != null) rows.add(_row('App', data.targetApp!));
    if (data.targetCountry != null) {
      rows.add(_row('Country', data.targetCountry!));
    }
    if (data.pinned) rows.add(_row('Pinned', 'Yes'));
    if (data.giveawayWinners != null) {
      rows.add(_row('Winners', '${data.giveawayWinners}'));
    }
    if (data.giveawayRules != null && data.giveawayRules!.isNotEmpty) {
      rows.add(_row('Rules', data.giveawayRules!.join(', ')));
    }
    if (data.giveawayEndsAt != null) {
      rows.add(_row('Ends', _fmtDate(data.giveawayEndsAt!)));
    }
    if (data.releaseAt != null) {
      rows.add(_row('Release', _fmtDate(data.releaseAt!)));
    }
    if (data.eventAt != null) rows.add(_row('Event', _fmtDate(data.eventAt!)));
    if (data.eventPrize != null) rows.add(_row('Prize', data.eventPrize!));
    if (data.pollOptions != null) {
      rows.add(_row('Options', data.pollOptions!.join(' • ')));
    }
    if (data.expiry != null) {
      rows.add(
        _row('Expires', data.expiry == 'never' ? 'Never' : data.expiry!),
      );
    }
    if (data.mediaPath != null) {
      rows.add(_row('Media', data.mediaIsVideo ? 'Video' : 'Photo'));
    }
    if (data.gameTags.isNotEmpty) {
      rows.add(_row('Games', data.gameTags.join(', ')));
    }
    if (data.audioName.isNotEmpty) {
      rows.add(_row('Music', data.audioName));
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF3A3A3A),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Submit for review?',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'V reviews official posts before they go live.',
              style: TextStyle(color: _grey, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: rows,
                ),
              ),
            ),
            if (data.type == 'sponsored') ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF111216),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF262B3A)),
                ),
                child: const Text(
                  'Payment will be requested after approval.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: _border),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Submit',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OfficialCatalogSheet extends StatefulWidget {
  const _OfficialCatalogSheet({
    required this.title,
    required this.hint,
    required this.items,
    required this.current,
  });

  final String title;
  final String hint;
  final List<String> items;
  final String current;

  @override
  State<_OfficialCatalogSheet> createState() =>
      _OfficialCatalogSheetState();
}

class _OfficialCatalogSheetState extends State<_OfficialCatalogSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.items
        : widget.items.where((e) => e.toLowerCase().contains(q)).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.65,
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF33333A),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    if (widget.current.isNotEmpty)
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(''),
                        child: const Text(
                          'Clear',
                          style: TextStyle(color: _grey, fontSize: 12.5),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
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
                          controller: _searchCtrl,
                          autofocus: true,
                          onChanged: (v) => setState(() => _query = v),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            hintText: widget.hint,
                            hintStyle: const TextStyle(
                              color: _grey,
                              fontSize: 13.5,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                      if (_query.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                          child: const Icon(
                            Icons.close,
                            color: _grey,
                            size: 17,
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
                          'No matches found.',
                          style: TextStyle(color: _grey, fontSize: 13),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final item = filtered[i];
                          final on = item == widget.current;
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => Navigator.of(context).pop(item),
                            child: Container(
                              height: 44,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              margin: const EdgeInsets.only(bottom: 4),
                              decoration: BoxDecoration(
                                color: on
                                    ? Colors.white.withAlpha(20)
                                    : const Color(0xFF16161A),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: on ? Colors.white : _border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item,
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
                                    const Icon(
                                      Icons.check,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}