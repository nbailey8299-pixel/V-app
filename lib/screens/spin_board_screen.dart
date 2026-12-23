import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_media_fast.dart';
import '../widgets/auth_kit.dart' show showAuthError;
import 'home_widgets.dart' show VAvatar;

const _bg = Color(0xFF000000);
const _card = Color(0xFF121212);
const _panel = Color(0xFF14171B);
const _border = Color(0xFF26262B);
const _grey = Color(0xFF8A8A8A);
const _accent = Color(0xFF8AB4F8);
const _gold = Color(0xFFE0A24A);
const _red = Color(0xFFF43F5E);
const _green = Color(0xFF3DDC84);

class SpinBoardScreen extends StatefulWidget {
  const SpinBoardScreen({
    super.key,
    required this.ownerType,
    required this.ownerId,
  });

  final String ownerType; // 'community' | 'group'
  final String ownerId;

  @override
  State<SpinBoardScreen> createState() => _SpinBoardScreenState();
}

class _SpinBoardScreenState extends State<SpinBoardScreen>
    with SingleTickerProviderStateMixin {
  final _sb = Supabase.instance.client;
  late final AnimationController _spinCtrl;

  bool _loading = true;
  bool _isAdmin = false;
  List<Map<String, dynamic>> _boards = [];
  List<Map<String, dynamic>> _slices = [];
  List<Map<String, dynamic>> _queue = [];
  List<Map<String, dynamic>> _events = [];
  final Map<String, Map<String, dynamic>> _profiles = {};
  List<Map<String, dynamic>> _members = [];

  Map<String, dynamic>? _board;
  StreamSubscription<dynamic>? _boardSub;
  StreamSubscription<dynamic>? _sliceSub;
  StreamSubscription<dynamic>? _queueSub;
  StreamSubscription<dynamic>? _eventSub;

  String? _lastAnimatedEventId;
  double _rotation = 0;
  int? _highlightIndex;
  String? _resultBanner;

  String get _me => _sb.auth.currentUser?.id ?? '';
  String get _ownerCol =>
      widget.ownerType == 'community' ? 'community_id' : 'group_id';

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    );
    _boot();
  }

  @override
  void dispose() {
    _boardSub?.cancel();
    _sliceSub?.cancel();
    _queueSub?.cancel();
    _eventSub?.cancel();
    _spinCtrl.dispose();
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

  Future<void> _boot() async {
    setState(() => _loading = true);
    try {
      if (widget.ownerType == 'community') {
        final m = await _sb
            .from('community_members')
            .select('role')
            .eq('community_id', widget.ownerId)
            .eq('user_id', _me)
            .maybeSingle();
        final role = (m?['role'] ?? 'member').toString();
        _isAdmin = role == 'owner' || role == 'admin';
      } else {
        try {
          final r =
              await _sb.rpc('group_state', params: {'p_cid': widget.ownerId});
          final list = r as List;
          _isAdmin = list.isNotEmpty &&
              Map<String, dynamic>.from(list.first as Map)['my_role'] ==
                  'admin';
        } catch (_) {
          _isAdmin = true;
        }
      }
      await _loadMembers();
      await _loadBoards();
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMembers() async {
    final list = <Map<String, dynamic>>[];
    try {
      if (widget.ownerType == 'community') {
        final rows = await _sb
            .from('community_members')
            .select(
                'user_id, profiles!user_id(username, display_name, avatar_url)')
            .eq('community_id', widget.ownerId)
            .eq('status', 'active');
        for (final r in rows) {
          final p = r['profiles'] as Map?;
          list.add({
            'user_id': r['user_id'].toString(),
            'username': p?['username'],
            'display_name': p?['display_name'],
            'avatar_url': p?['avatar_url'],
          });
        }
      } else {
        final gm =
            await _sb.rpc('group_members', params: {'p_cid': widget.ownerId});
        for (final r in (gm as List)) {
          list.add(Map<String, dynamic>.from(r as Map));
        }
      }
      if (mounted) setState(() => _members = list);
    } catch (_) {}
  }

  Future<void> _loadBoards() async {
    final rows = await _sb
        .from('spin_boards')
        .select()
        .eq(_ownerCol, widget.ownerId)
        .order('created_at', ascending: false);
    final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
    if (mounted) setState(() => _boards = list);
  }

  void _selectBoard(Map<String, dynamic> b) {
    _boardSub?.cancel();
    _sliceSub?.cancel();
    _queueSub?.cancel();
    _eventSub?.cancel();
    final bid = b['id'].toString();
    setState(() {
      _board = b;
      _slices = [];
      _queue = [];
      _events = [];
      _resultBanner = null;
      _highlightIndex = null;
    });

    _sb
        .from('spin_slices')
        .select()
        .eq('board_id', bid)
        .order('sort_order')
        .then((rows) {
      if (!mounted) return;
      setState(() {
        _slices = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      });
    });

    _sb
        .from('spin_queue')
        .select()
        .eq('board_id', bid)
        .order('position')
        .then((rows) {
      if (!mounted) return;
      setState(() {
        _queue = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
        _loadQueueProfiles();
      });
    });

    _sb
        .from('spin_events')
        .select()
        .eq('board_id', bid)
        .order('created_at', ascending: false)
        .limit(10)
        .then((rows) {
      if (!mounted) return;
      setState(() {
        _events = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
      });
      _loadEventProfiles();
    });

    _boardSub = _sb
        .from('spin_boards')
        .stream(primaryKey: ['id'])
        .eq('id', bid)
        .listen((rows) {
      if (!mounted || rows.isEmpty) return;
      setState(() => _board = Map<String, dynamic>.from(rows.first as Map));
    }, onError: (_) {});

    _sliceSub = _sb
        .from('spin_slices')
        .stream(primaryKey: ['id'])
        .eq('board_id', bid)
        .listen((rows) {
      final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)]
        ..sort((a, b) => (a['sort_order'] as num? ?? 0)
            .compareTo(b['sort_order'] as num? ?? 0));
      if (!mounted) return;
      setState(() => _slices = list);
    }, onError: (_) {});

    _queueSub = _sb
        .from('spin_queue')
        .stream(primaryKey: ['id'])
        .eq('board_id', bid)
        .listen((rows) {
      final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)]
        ..sort((a, b) =>
            (a['position'] as num? ?? 0).compareTo(b['position'] as num? ?? 0));
      if (!mounted) return;
      setState(() => _queue = list);
      _loadQueueProfiles();
    }, onError: (_) {});

    _eventSub = _sb
        .from('spin_events')
        .stream(primaryKey: ['id'])
        .eq('board_id', bid)
        .listen((rows) {
      final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)]
        ..sort((a, b) => (b['created_at'] ?? '')
            .toString()
            .compareTo((a['created_at'] ?? '').toString()));
      if (!mounted || list.isEmpty) return;
      final latest = list.first;
      setState(() => _events = list.take(10).toList());
      _loadEventProfiles();
      if (latest['id'].toString() != _lastAnimatedEventId) {
        _lastAnimatedEventId = latest['id'].toString();
        _playSpinAnimation(
          targetIndex: (latest['target_index'] as num? ?? 0).toInt(),
          durationMs: (latest['duration_ms'] as num? ?? 4200).toInt(),
          banner: _eventBanner(latest),
        );
      }
    }, onError: (_) {});
  }

  Future<void> _loadQueueProfiles() async {
    final ids = {
      for (final q in _queue) q['user_id'].toString(),
      if (_board?['current_turn_user_id'] != null)
        _board!['current_turn_user_id'].toString(),
    };
    await _loadProfiles(ids);
  }

  Future<void> _loadEventProfiles() async {
    final ids = {for (final e in _events) e['spinner_id'].toString()};
    await _loadProfiles(ids);
  }

  Future<void> _loadProfiles(Iterable<String> ids) async {
    final missing = ids.where((i) => !_profiles.containsKey(i)).toSet();
    if (missing.isEmpty) return;
    try {
      final rows = await _sb
          .from('profiles')
          .select('id, username, display_name, avatar_url')
          .or(missing.map((i) => 'id.eq.$i').join(','));
      if (!mounted) return;
      setState(() {
        for (final r in rows) {
          final m = Map<String, dynamic>.from(r as Map);
          _profiles[m['id'].toString()] = m;
        }
      });
    } catch (_) {}
  }

  String _nameOf(String id) {
    final p = _profiles[id];
    return (p?['display_name'] ?? p?['username'] ?? 'V user').toString();
  }

  String _eventBanner(Map<String, dynamic> ev) {
    final sid = ev['slice_id']?.toString();
    final slice = _slices.where((s) => s['id'].toString() == sid).toList();
    final title = slice.isNotEmpty
        ? (slice.first['title'] ?? 'Prize').toString()
        : 'Prize';
    final name = _nameOf(ev['spinner_id'].toString());
    return '🎉 $name won: $title';
  }

  void _playSpinAnimation({
    required int targetIndex,
    required int durationMs,
    required String banner,
  }) async {
    final count = _slices.length;
    if (count == 0) return;
    final safeTarget = targetIndex.clamp(0, count - 1);
    _spinCtrl.duration = Duration(milliseconds: durationMs);
    setState(() {
      _resultBanner = null;
      _highlightIndex = null;
    });

    if ((_board?['shape'] ?? 'circle') == 'circle') {
      final sliceAngle = 2 * math.pi / count;
      final targetAngle = -(safeTarget * sliceAngle) - sliceAngle / 2;
      final currentMod = _rotation % (2 * math.pi);
      var delta = (targetAngle - currentMod) % (2 * math.pi);
      if (delta < 0) delta += 2 * math.pi;
      final end = _rotation + (4 * 2 * math.pi) + delta;

      _spinCtrl.reset();
      final anim = Tween<double>(begin: _rotation, end: end).animate(
        CurvedAnimation(parent: _spinCtrl, curve: Curves.easeOutCubic),
      );
      void listener() {
        if (mounted) setState(() => _rotation = anim.value);
      }

      anim.addListener(listener);
      await _spinCtrl.forward();
      anim.removeListener(listener);
      _rotation = end % (2 * math.pi);
    } else {
      final totalSteps = count * 4 + safeTarget;
      for (var i = 0; i <= totalSteps; i++) {
        if (!mounted) break;
        setState(() => _highlightIndex = i % count);
        final progress = i / totalSteps;
        final delayMs = 45 + (progress * progress * 280).round();
        await Future.delayed(Duration(milliseconds: delayMs));
      }
      if (mounted) setState(() => _highlightIndex = safeTarget);
    }

    if (mounted) {
      setState(() {
        _resultBanner = banner;
        _highlightIndex = safeTarget;
      });
    }
  }

  Future<void> _spinNow() async {
    final b = _board;
    if (b == null) return;
    try {
      await _sb.rpc('spin_board_execute', params: {'p_board': b['id']});
    } catch (e) {
      _toast(e.toString().replaceFirst('PostgrestException: ', ''));
    }
  }

  Future<void> _startBoard() async {
    final b = _board;
    if (b == null) return;
    try {
      await _sb.rpc('spin_board_start', params: {'p_board': b['id']});
      _toast('Board started');
    } catch (e) {
      _toast('Could not start: $e');
    }
  }

  Future<void> _skipTurn() async {
    final b = _board;
    if (b == null) return;
    try {
      await _sb.rpc('spin_board_skip_turn', params: {'p_board': b['id']});
    } catch (e) {
      _toast('Could not skip: $e');
    }
  }

  Future<void> _closeBoard() async {
    final b = _board;
    if (b == null) return;
    await _sb.from('spin_boards').update({'status': 'closed'}).eq('id', b['id']);
  }

  Color _rarityColor(String r) {
    switch (r) {
      case 'legendary':
        return _gold;
      case 'epic':
        return const Color(0xFFC56BFF);
      case 'rare':
        return _accent;
      default:
        return _grey;
    }
  }

  Future<void> _openCreateBoard() async {
    final titleCtrl = TextEditingController();
    String shape = 'circle';
    bool isLive = true;
    int timerSec = 0;
    final tempSlices = <Map<String, dynamic>>[
      {
        'title': 'Grand Prize',
        'rarity': 'legendary',
        'weight': 1,
        'image_url': null
      },
      {
        'title': 'Common 1',
        'rarity': 'common',
        'weight': 25,
        'image_url': null
      },
      {
        'title': 'Rare 1',
        'rarity': 'rare',
        'weight': 10,
        'image_url': null
      },
    ];
    final pickedQueue = <String>[];

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (ctx, set) {
          Future<void> addSlice() async {
            if (tempSlices.length >= 12) return;
            final tCtrl = TextEditingController();
            String rarity = 'common';
            int weight = 10;
            Uint8List? imgBytes;
            String? imgUrl;

            final added = await showModalBottomSheet<bool>(
              context: ctx,
              isScrollControlled: true,
              backgroundColor: const Color(0xFF101116),
              builder: (s2) => StatefulBuilder(
                builder: (c2, set2) => Padding(
                  padding: EdgeInsets.only(
                    left: 16,
                    right: 16,
                    top: 16,
                    bottom: MediaQuery.of(c2).viewInsets.bottom + 16,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Add Slice',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      TextField(
                        controller: tCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Prize / Slice name',
                          hintStyle: const TextStyle(color: Colors.white38),
                          filled: true,
                          fillColor: const Color(0xFF1C1F24),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: () async {
                              final x = await ImagePicker().pickImage(
                                source: ImageSource.gallery,
                                maxWidth: 600,
                                imageQuality: 80,
                              );
                              if (x != null) {
                                final bytes = await x.readAsBytes();
                                set2(() => imgBytes = bytes);
                              }
                            },
                            icon: const Icon(Icons.image_outlined, size: 16),
                            label: Text(
                                imgBytes == null ? 'Picture' : 'Change'),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              rarity.toUpperCase(),
                              style: TextStyle(
                                  color: _rarityColor(rarity),
                                  fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final r in [
                            'common',
                            'rare',
                            'epic',
                            'legendary'
                          ])
                            ChoiceChip(
                              label:
                                  Text(r[0].toUpperCase() + r.substring(1)),
                              selected: rarity == r,
                              selectedColor: _rarityColor(r),
                              labelStyle: TextStyle(
                                  color: rarity == r
                                      ? Colors.black
                                      : Colors.white),
                              onSelected: (_) => set2(() => rarity = r),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Text('Weight (odds 1–100): ',
                              style: TextStyle(color: _grey, fontSize: 12.5)),
                          Expanded(
                            child: Slider(
                              value: weight.toDouble(),
                              min: 1,
                              max: 100,
                              divisions: 99,
                              activeColor: _accent,
                              label: '$weight',
                              onChanged: (v) =>
                                  set2(() => weight = v.round()),
                            ),
                          ),
                          Text('$weight',
                              style: const TextStyle(color: Colors.white)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: _accent,
                              foregroundColor: Colors.black),
                          onPressed: () => Navigator.pop(c2, true),
                          child: const Text('Add to Board'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );

            if (added == true && tCtrl.text.trim().isNotEmpty) {
              if (imgBytes != null) {
                final path =
                    '${widget.ownerId}/${DateTime.now().millisecondsSinceEpoch}.jpg';
                await _sb.storage.from('spin-media').uploadBinary(
                      path,
                      imgBytes!,
                      fileOptions: const FileOptions(contentType: 'image/jpeg'),
                    );
                imgUrl = _sb.storage.from('spin-media').getPublicUrl(path);
              }
              set(() {
                tempSlices.add({
                  'title': tCtrl.text.trim(),
                  'rarity': rarity,
                  'weight': weight,
                  'image_url': imgUrl,
                });
              });
            }
            tCtrl.dispose();
          }

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 14,
              ),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.86,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('New Spin Board',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: titleCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Board title (e.g. CODM Lucky Draw)',
                        hintStyle: const TextStyle(color: Colors.white38),
                        filled: true,
                        fillColor: const Color(0xFF1C1F24),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text('Shape',
                        style: TextStyle(color: _grey, fontSize: 12)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final s in ['circle', 'square', 'rectangle'])
                          ChoiceChip(
                            label: Text(s[0].toUpperCase() + s.substring(1)),
                            selected: shape == s,
                            selectedColor: _accent,
                            labelStyle: TextStyle(
                                color:
                                    shape == s ? Colors.black : Colors.white),
                            onSelected: (_) => set(() => shape = s),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Live (everyone sees + turn queue)',
                              style: TextStyle(
                                  color: Colors.white, fontSize: 13)),
                        ),
                        Switch(
                          value: isLive,
                          activeThumbColor: Colors.white,
                          activeTrackColor: _accent,
                          onChanged: (v) => set(() => isLive = v),
                        ),
                      ],
                    ),
                    if (isLive) ...[
                      const Text('Auto-skip turn timer',
                          style: TextStyle(color: _grey, fontSize: 12)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final t in [0, 30, 60])
                            ChoiceChip(
                              label: Text(t == 0 ? 'Off' : '${t}s'),
                              selected: timerSec == t,
                              selectedColor: _accent,
                              labelStyle: TextStyle(
                                  color: timerSec == t
                                      ? Colors.black
                                      : Colors.white),
                              onSelected: (_) => set(() => timerSec = t),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text('Slices (${tempSlices.length}/12)',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600)),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: tempSlices.length >= 12 ? null : addSlice,
                          icon: const Icon(Icons.add, size: 16, color: _accent),
                          label: const Text('Add',
                              style:
                                  TextStyle(color: _accent, fontSize: 12.5)),
                        ),
                      ],
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: tempSlices.length,
                        itemBuilder: (_, i) {
                          final s = tempSlices[i];
                          final rar = (s['rarity'] ?? 'common').toString();
                          return Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF101116),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: _rarityColor(rar).withAlpha(120)),
                            ),
                            child: Row(
                              children: [
                                if (s['image_url'] != null)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: VMediaImage(
                                          s['image_url'].toString(),
                                          width: 30,
                                          height: 30),
                                    ),
                                  ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text((s['title'] ?? '').toString(),
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600)),
                                      Text('$rar • weight ${s['weight']}',
                                          style: TextStyle(
                                              color: _rarityColor(rar),
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700)),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.close,
                                      color: _red, size: 17),
                                  onPressed: () =>
                                      set(() => tempSlices.removeAt(i)),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    if (isLive) ...[
                      const SizedBox(height: 6),
                      const Text('Turn Queue (tap to add in order)',
                          style: TextStyle(color: _grey, fontSize: 12)),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 36,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (final m in _members)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(
                                    (m['display_name'] ??
                                            m['username'] ??
                                            'Member')
                                        .toString(),
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        color: pickedQueue.contains(
                                                m['user_id'].toString())
                                            ? Colors.black
                                            : Colors.white),
                                  ),
                                  selected: pickedQueue
                                      .contains(m['user_id'].toString()),
                                  selectedColor: _accent,
                                  onSelected: (v) {
                                    set(() {
                                      final id = m['user_id'].toString();
                                      if (v) {
                                        pickedQueue.add(id);
                                      } else {
                                        pickedQueue.remove(id);
                                      }
                                    });
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: _accent,
                            foregroundColor: Colors.black),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Create Spin Board',
                            style: TextStyle(fontWeight: FontWeight.w700)),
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

    final title = titleCtrl.text.trim();
    titleCtrl.dispose();
    if (ok != true || title.isEmpty || tempSlices.isEmpty) return;

    try {
      final row = await _sb
          .from('spin_boards')
          .insert({
            'owner_type': widget.ownerType,
            _ownerCol: widget.ownerId,
            'title': title,
            'shape': shape,
            'is_live': isLive,
            'status': 'draft',
            'turn_timer_sec': timerSec,
            'created_by': _me,
          })
          .select()
          .single();
      final bid = row['id'].toString();
      for (var i = 0; i < tempSlices.length; i++) {
        final s = tempSlices[i];
        await _sb.from('spin_slices').insert({
          'board_id': bid,
          'sort_order': i,
          'title': s['title'],
          'image_url': s['image_url'],
          'rarity': s['rarity'],
          'weight': s['weight'],
        });
      }
      if (isLive && pickedQueue.isNotEmpty) {
        for (var i = 0; i < pickedQueue.length; i++) {
          await _sb.from('spin_queue').insert({
            'board_id': bid,
            'user_id': pickedQueue[i],
            'position': i,
          });
        }
      }
      await _loadBoards();
      if (mounted) _selectBoard(Map<String, dynamic>.from(row as Map));
    } catch (e) {
      _toast('Could not create board: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Spin Board',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        actions: [
          if (_isAdmin)
            IconButton(
              onPressed: _openCreateBoard,
              icon: const Icon(Icons.add_circle_outline, color: Colors.white),
              tooltip: 'New Spin Board',
            ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white))
          : _board == null
              ? _boardsList()
              : _boardView(),
    );
  }

  Widget _boardsList() {
    if (_boards.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No Spin Boards yet.',
                style: TextStyle(color: _grey, fontSize: 14)),
            const SizedBox(height: 12),
            if (_isAdmin)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: _accent, foregroundColor: Colors.black),
                onPressed: _openCreateBoard,
                icon: const Icon(Icons.add),
                label: const Text('Create Spin Board'),
              ),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: _boards.length,
      itemBuilder: (_, i) {
        final b = _boards[i];
        return GestureDetector(
          onTap: () => _selectBoard(b),
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                Icon(
                  b['shape'] == 'circle'
                      ? Icons.donut_large
                      : (b['shape'] == 'square'
                          ? Icons.grid_view_rounded
                          : Icons.view_agenda_outlined),
                  color: _accent,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text((b['title'] ?? 'Spin Board').toString(),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700)),
                      Text(
                        '${b['is_live'] == true ? 'Live' : 'Solo'} • ${b['status']}',
                        style: const TextStyle(color: _grey, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: _grey),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _boardView() {
    final b = _board!;
    final isLive = b['is_live'] == true;
    final status = (b['status'] ?? 'draft').toString();
    final turnUser = b['current_turn_user_id']?.toString();
    final myTurn = isLive
        ? turnUser == _me && status == 'active'
        : b['created_by'].toString() == _me && status == 'active';
    final shape = (b['shape'] ?? 'circle').toString();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
          child: Row(
            children: [
              GestureDetector(
                onTap: () => setState(() => _board = null),
                child:
                    const Icon(Icons.arrow_back, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text((b['title'] ?? '').toString(),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1F27),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(status.toUpperCase(),
                    style: const TextStyle(
                        color: _accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
        if (isLive && status == 'active' && turnUser != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: myTurn ? _accent.withAlpha(35) : const Color(0xFF12141D),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: myTurn ? _accent : _border),
            ),
            child: Row(
              children: [
                VAvatar(
                    url: _profiles[turnUser]?['avatar_url']?.toString(),
                    size: 22),
                const SizedBox(width: 8),
                Text(
                  myTurn ? "Your turn! Tap Spin" : "${_nameOf(turnUser)}'s turn",
                  style: TextStyle(
                      color: myTurn ? _accent : Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                if (_isAdmin && !myTurn)
                  TextButton(
                    onPressed: _skipTurn,
                    child: const Text('Skip',
                        style: TextStyle(color: _gold, fontSize: 11.5)),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: shape == 'circle'
              ? _circleBoard()
              : _gridBoard(isWide: shape == 'rectangle'),
        ),
        if (_resultBanner != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: _gold.withAlpha(30),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _gold),
              ),
              child: Text(_resultBanner!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: _gold,
                      fontSize: 13,
                      fontWeight: FontWeight.w800)),
            ),
          ),
        _bottomControls(myTurn: myTurn, status: status, isLive: isLive),
      ],
    );
  }

  Widget _bottomControls({
    required bool myTurn,
    required String status,
    required bool isLive,
  }) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
        child: Row(
          children: [
            if (status == 'draft' && _isAdmin)
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: _accent, foregroundColor: Colors.black),
                  onPressed: _startBoard,
                  child: const Text('Start Board',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              )
            else if (status == 'active')
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: myTurn ? _green : const Color(0xFF1B1F27),
                    foregroundColor: myTurn ? Colors.black : _grey,
                  ),
                  onPressed: myTurn ? _spinNow : null,
                  child: Text(
                    myTurn ? 'SPIN NOW' : 'Waiting...',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              )
            else
              Expanded(
                child: Text('Board ${status.toUpperCase()}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _grey, fontSize: 13)),
              ),
            if (_isAdmin && status != 'closed') ...[
              const SizedBox(width: 8),
              IconButton(
                onPressed: _closeBoard,
                icon: const Icon(Icons.close, color: _red),
                tooltip: 'Close board',
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _circleBoard() {
    final count = _slices.length;
    if (count == 0) {
      return const Center(
          child: Text('No slices on this board.',
              style: TextStyle(color: _grey)));
    }
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.rotate(
                angle: _rotation,
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _WheelPainter(
                    slices: _slices,
                    rarityColor: _rarityColor,
                  ),
                ),
              ),
              Positioned(
                top: -2,
                child: Container(
                  width: 18,
                  height: 26,
                  decoration: const BoxDecoration(
                    color: _gold,
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(12),
                      bottomRight: Radius.circular(12),
                    ),
                  ),
                ),
              ),
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: const Color(0xFF0B0C10),
                  shape: BoxShape.circle,
                  border: Border.all(color: _gold, width: 2),
                ),
                child: const Icon(Icons.casino_rounded, color: _gold, size: 26),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gridBoard({required bool isWide}) {
    final count = _slices.length;
    if (count == 0) {
      return const Center(
          child: Text('No slices on this board.',
              style: TextStyle(color: _grey)));
    }
    final crossAxisCount = isWide ? 4 : 3;
    return GridView.builder(
      padding: const EdgeInsets.all(14),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: isWide ? 1.25 : 0.95,
      ),
      itemCount: count,
      itemBuilder: (_, i) {
        final s = _slices[i];
        final rar = (s['rarity'] ?? 'common').toString();
        final claimed = s['is_claimed'] == true;
        final active = _highlightIndex == i;
        final color = _rarityColor(rar);
        return Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: claimed
                ? const Color(0xFF0F1218)
                : (active ? color.withAlpha(55) : const Color(0xFF14171F)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? color : color.withAlpha(claimed ? 40 : 130),
              width: active ? 2.2 : 1,
            ),
          ),
          child: Stack(
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (s['image_url'] != null)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: VMediaImage(s['image_url'].toString(),
                            fit: BoxFit.contain),
                      ),
                    ),
                  Text(
                    (s['title'] ?? '').toString(),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: claimed ? _grey : Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (claimed)
                Positioned.fill(
                  child: Center(
                    child: Transform.rotate(
                      angle: -0.2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xCC000000),
                          border: Border.all(color: _red, width: 1.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('CLAIMED',
                            style: TextStyle(
                                color: _red,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter({required this.slices, required this.rarityColor});

  final List<Map<String, dynamic>> slices;
  final Color Function(String) rarityColor;

  @override
  void paint(Canvas canvas, Size size) {
    final count = slices.length;
    if (count == 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    final sweep = 2 * math.pi / count;
    final rect = Rect.fromCircle(center: center, radius: radius);

    for (var i = 0; i < count; i++) {
      final s = slices[i];
      final rar = (s['rarity'] ?? 'common').toString();
      final base = rarityColor(rar);
      final claimed = s['is_claimed'] == true;

      final paint = Paint()
        ..style = PaintingStyle.fill
        ..color = claimed
            ? const Color(0xFF16181E)
            : base.withAlpha(i.isEven ? 70 : 35);

      final start = i * sweep - math.pi / 2;
      canvas.drawArc(rect, start, sweep, true, paint);

      final border = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = base.withAlpha(claimed ? 50 : 180);
      canvas.drawArc(rect, start, sweep, true, border);

      final mid = start + sweep / 2;
      final tx = center.dx + math.cos(mid) * radius * 0.66;
      final ty = center.dy + math.sin(mid) * radius * 0.66;

      final tp = TextPainter(
        text: TextSpan(
          text: (s['title'] ?? '').toString().split(' ').take(2).join(' '),
          style: TextStyle(
            color: claimed ? Colors.white30 : Colors.white,
            fontSize: count > 8 ? 8.5 : 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: radius * 0.55);

      canvas.save();
      canvas.translate(tx, ty);
      canvas.rotate(mid + math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();

      if (claimed) {
        final cp = TextPainter(
          text: const TextSpan(
            text: 'CLAIMED',
            style: TextStyle(
              color: Color(0xFFF43F5E),
              fontSize: 7.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        canvas.save();
        canvas.translate(tx, ty + 12);
        canvas.rotate(-0.15);
        cp.paint(canvas, Offset(-cp.width / 2, -cp.height / 2));
        canvas.restore();
      }
    }

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0xFF262A33),
    );
  }

  @override
  bool shouldRepaint(covariant _WheelPainter old) => true;
}