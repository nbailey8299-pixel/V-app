import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_media_fast.dart';
import 'home_widgets.dart' show VAvatar;

const _bg = Color(0xFF050608);
const _card = Color(0xFF12141B);
const _panel = Color(0xFF14171F);
const _border = Color(0xFF262A35);
const _grey = Color(0xFF8A8A8A);
const _accent = Color(0xFF8AB4F8);
const _gold = Color(0xFFE0A24A);
const _red = Color(0xFFF43F5E);
const _green = Color(0xFF3DDC84);
const _epic = Color(0xFFC56BFF);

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
    with TickerProviderStateMixin {
  final _sb = Supabase.instance.client;
  late final AnimationController _spinCtrl;
  late final AnimationController _pointerCtrl;
  late final AnimationController _confettiCtrl;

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
  bool _isAnimating = false;
  bool _spinRequestPending = false;
  double _rotation = 0;
  int? _highlightIndex;
  String? _resultBanner;
  Map<String, dynamic>? _winnerOverlay;

  Timer? _turnTimer;
  int _turnSecondsLeft = 0;
  bool _autoSkipTriggered = false;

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
    _pointerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    );
    _confettiCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    );
    _boot();
  }

  @override
  void dispose() {
    _turnTimer?.cancel();
    _boardSub?.cancel();
    _sliceSub?.cancel();
    _queueSub?.cancel();
    _eventSub?.cancel();
    _spinCtrl.dispose();
    _pointerCtrl.dispose();
    _confettiCtrl.dispose();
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

  Future<void> _selectBoard(Map<String, dynamic> b) async {
    _turnTimer?.cancel();
    _boardSub?.cancel();
    _sliceSub?.cancel();
    _queueSub?.cancel();
    _eventSub?.cancel();
    final bid = b['id'].toString();
    _lastAnimatedEventId = null;
    _winnerOverlay = null;
    _resultBanner = null;
    _highlightIndex = null;
    _isAnimating = false;
    _spinRequestPending = false;
    _rotation = 0;

    setState(() {
      _board = b;
      _slices = [];
      _queue = [];
      _events = [];
    });

    try {
      final sRows = await _sb
          .from('spin_slices')
          .select()
          .eq('board_id', bid)
          .order('sort_order');
      final slices =
          [for (final r in sRows) Map<String, dynamic>.from(r as Map)];

      final qRows = await _sb
          .from('spin_queue')
          .select()
          .eq('board_id', bid)
          .order('position');
      final queue = [for (final r in qRows) Map<String, dynamic>.from(r as Map)];

      final eRows = await _sb
          .from('spin_events')
          .select()
          .eq('board_id', bid)
          .order('created_at', ascending: false)
          .limit(12);
      final events =
          [for (final r in eRows) Map<String, dynamic>.from(r as Map)];

      if (!mounted) return;
      setState(() {
        _slices = slices;
        _queue = queue;
        _events = events;
      });

      await _loadProfiles({
        for (final q in queue) q['user_id'].toString(),
        if (b['current_turn_user_id'] != null)
          b['current_turn_user_id'].toString(),
        for (final e in events) e['spinner_id'].toString(),
        for (final s in slices)
          if (s['claimed_by'] != null) s['claimed_by'].toString(),
      });

      if (events.isNotEmpty) {
        _lastAnimatedEventId = events.first['id'].toString();
        _resultBanner = _eventBanner(events.first, slices);
      }
      _restartTurnTimer(b);
    } catch (_) {}

    _boardSub = _sb
        .from('spin_boards')
        .stream(primaryKey: ['id'])
        .eq('id', bid)
        .listen((rows) {
      if (!mounted || rows.isEmpty) return;
      final updated = Map<String, dynamic>.from(rows.first as Map);
      final oldTurn = _board?['current_turn_user_id']?.toString();
      final newTurn = updated['current_turn_user_id']?.toString();
      setState(() => _board = updated);
      if (oldTurn != newTurn) _restartTurnTimer(updated);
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
      _loadProfiles({
        for (final s in list)
          if (s['claimed_by'] != null) s['claimed_by'].toString(),
      });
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
      _loadProfiles(list.map((e) => e['user_id'].toString()));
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
      setState(() => _events = list.take(12).toList());
      final latest = list.first;
      _loadProfiles({latest['spinner_id'].toString()});
      final evId = latest['id'].toString();
      if (evId != _lastAnimatedEventId) {
        _lastAnimatedEventId = evId;
        _handleNewEvent(latest);
      }
    }, onError: (_) {});
  }

  void _restartTurnTimer(Map<String, dynamic> b) {
    _turnTimer?.cancel();
    _autoSkipTriggered = false;
    final secs = (b['turn_timer_sec'] as num? ?? 0).toInt();
    if (b['is_live'] != true || b['status'] != 'active' || secs <= 0) {
      if (mounted) setState(() => _turnSecondsLeft = 0);
      return;
    }
    setState(() => _turnSecondsLeft = secs);
    _turnTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_board?['status'] != 'active' ||
          _board?['is_live'] != true ||
          _board?['current_turn_user_id'] == null) {
        t.cancel();
        return;
      }
      if (_turnSecondsLeft > 1) {
        setState(() => _turnSecondsLeft--);
      } else {
        setState(() => _turnSecondsLeft = 0);
        t.cancel();
        if (!_autoSkipTriggered && (_isAdmin || _board?['created_by'] == _me)) {
          _autoSkipTriggered = true;
          _skipTurn();
        }
      }
    });
  }

  Future<void> _loadProfiles(Iterable<String> ids) async {
    final missing = ids
        .where((i) => i.isNotEmpty && !_profiles.containsKey(i))
        .toSet();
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

  String _nameOf(String? id) {
    if (id == null || id.isEmpty) return 'Player';
    final p = _profiles[id];
    return (p?['display_name'] ?? p?['username'] ?? 'Player').toString();
  }

  String _eventBanner(
      Map<String, dynamic> ev, List<Map<String, dynamic>> slices) {
    final sid = ev['slice_id']?.toString();
    final slice = slices.where((s) => s['id'].toString() == sid).toList();
    final title = slice.isNotEmpty
        ? (slice.first['title'] ?? 'Prize').toString()
        : 'Prize';
    final name = _nameOf(ev['spinner_id']?.toString());
    return '🎉 $name won: $title';
  }

  Color _rarityColor(String r) {
    switch (r) {
      case 'legendary':
        return _gold;
      case 'epic':
        return _epic;
      case 'rare':
        return _accent;
      default:
        return const Color(0xFF9CA3AF);
    }
  }

  double _segmentSweep(int index, List<Map<String, dynamic>> slices) {
    final total = slices.fold<double>(
        0, (a, s) => a + ((s['weight'] as num?)?.toDouble() ?? 10).clamp(1, 100));
    final w =
        ((slices[index]['weight'] as num?)?.toDouble() ?? 10).clamp(1, 100);
    return (w / total) * math.pi * 2;
  }

  double _segmentStart(int index, List<Map<String, dynamic>> slices) {
    double cur = -math.pi / 2;
    for (var i = 0; i < index; i++) {
      cur += _segmentSweep(i, slices);
    }
    return cur;
  }

  double _segmentMidAngle(int index, List<Map<String, dynamic>> slices) {
    return _segmentStart(index, slices) +
        _segmentSweep(index, slices) / 2;
  }

  int _pointerSliceIndex(double rotation, List<Map<String, dynamic>> slices) {
    if (slices.isEmpty) return 0;
    final pointerAngle =
        ((-math.pi / 2 - rotation) % (2 * math.pi) + 2 * math.pi) %
            (2 * math.pi);
    double cur = 0;
    for (var i = 0; i < slices.length; i++) {
      final sweep = _segmentSweep(i, slices);
      if (pointerAngle >= cur && pointerAngle < cur + sweep) return i;
      cur += sweep;
    }
    return slices.length - 1;
  }

  Future<void> _handleNewEvent(Map<String, dynamic> ev) async {
    final targetIndex = (ev['target_index'] as num? ?? 0).toInt();
    final durationMs = (ev['duration_ms'] as num? ?? 4200).toInt();
    final banner = _eventBanner(ev, _slices);

    if (_slices.isEmpty) {
      if (mounted) {
        setState(() {
          _resultBanner = banner;
          _winnerOverlay = ev;
        });
      }
      return;
    }

    setState(() {
      _isAnimating = true;
      _spinRequestPending = false;
      _resultBanner = null;
      _winnerOverlay = null;
    });

    final shape = (_board?['shape'] ?? 'circle').toString();

    if (shape == 'circle') {
      final safe = targetIndex.clamp(0, _slices.length - 1);
      final targetMid = _segmentMidAngle(safe, _slices);
      final baseFinal = -math.pi / 2 - targetMid;
      final currentMod = _rotation % (2 * math.pi);
      var delta = (baseFinal - currentMod) % (2 * math.pi);
      if (delta < 0) delta += 2 * math.pi;
      final finalRotation = _rotation + 5 * 2 * math.pi + delta;

      _spinCtrl.duration = Duration(milliseconds: durationMs);
      _spinCtrl.reset();
      final anim = Tween<double>(begin: _rotation, end: finalRotation).animate(
        CurvedAnimation(parent: _spinCtrl, curve: Curves.easeOutQuart),
      );
      var lastSeg = _pointerSliceIndex(_rotation, _slices);

      void listener() {
        if (!mounted) return;
        setState(() => _rotation = anim.value);
        final seg = _pointerSliceIndex(anim.value, _slices);
        if (seg != lastSeg) {
          lastSeg = seg;
          _pointerCtrl.forward(from: 0);
          unawaited(HapticFeedback.selectionClick());
        }
      }

      anim.addListener(listener);
      await _spinCtrl.forward();
      anim.removeListener(listener);
      _rotation = finalRotation % (2 * math.pi);
    } else {
      final count = _slices.length;
      final safe = targetIndex.clamp(0, count - 1);
      final totalSteps = count * 5 + safe;
      for (var i = 0; i <= totalSteps; i++) {
        if (!mounted) break;
        setState(() => _highlightIndex = i % count);
        unawaited(HapticFeedback.selectionClick());
        final t = i / totalSteps;
        final delay = 35 + (t * t * 260).round();
        await Future.delayed(Duration(milliseconds: delay));
      }
      if (mounted) setState(() => _highlightIndex = safe);
    }

    if (!mounted) return;
    setState(() {
      _isAnimating = false;
      _resultBanner = banner;
      _winnerOverlay = ev;
    });
    _confettiCtrl.forward(from: 0);
  }

  Future<void> _spinNow() async {
    final b = _board;
    if (b == null || _spinRequestPending || _isAnimating) return;
    setState(() => _spinRequestPending = true);
    try {
      await _sb.rpc('spin_board_execute', params: {'p_board': b['id']});
    } catch (e) {
      if (mounted) setState(() => _spinRequestPending = false);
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

  Future<void> _resetClaims() async {
    final b = _board;
    if (b == null) return;
    try {
      await _sb.from('spin_slices').update({
        'is_claimed': false,
        'claimed_by': null,
        'claimed_at': null,
      }).eq('board_id', b['id']);
      _toast('Claims reset');
    } catch (e) {
      _toast('Could not reset: $e');
    }
  }

  // =========================================================================
  // PRESETS
  // =========================================================================
  List<Map<String, dynamic>> _preset(String key) {
    switch (key) {
      case 'codm':
        return [
          {
            'title': 'Legendary M4 - Overdrive',
            'icon': '🔫',
            'rarity': 'legendary',
            'weight': 1,
            'accent': true,
            'image_url': null
          },
          {
            'title': 'Ghost - Tactical',
            'icon': '🪖',
            'rarity': 'epic',
            'weight': 3,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Epic Backpack - Recon',
            'icon': '🎒',
            'rarity': 'epic',
            'weight': 4,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Victory Salute',
            'icon': '🫡',
            'rarity': 'rare',
            'weight': 8,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Combat Knife - Cyber',
            'icon': '🔪',
            'rarity': 'rare',
            'weight': 8,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Tactical Vehicle',
            'icon': '🚙',
            'rarity': 'rare',
            'weight': 8,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Frag Grenade - Hazard',
            'icon': '💣',
            'rarity': 'common',
            'weight': 16,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Weapon XP Card',
            'icon': '🎫',
            'rarity': 'common',
            'weight': 20,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Calling Card',
            'icon': '🖼️',
            'rarity': 'common',
            'weight': 16,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Charm - Golden Skull',
            'icon': '💀',
            'rarity': 'epic',
            'weight': 3,
            'accent': false,
            'image_url': null
          },
        ];
      case 'tournament':
        return [
          {
            'title': 'Seed #1 - Alpha',
            'icon': '1️⃣',
            'rarity': 'legendary',
            'weight': 1,
            'accent': true,
            'image_url': null
          },
          {
            'title': 'Seed #2 - Vex',
            'icon': '2️⃣',
            'rarity': 'common',
            'weight': 1,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Seed #3 - Kairo',
            'icon': '3️⃣',
            'rarity': 'common',
            'weight': 1,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Seed #4 - Nova',
            'icon': '4️⃣',
            'rarity': 'rare',
            'weight': 1,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Seed #5 - Orbit',
            'icon': '5️⃣',
            'rarity': 'common',
            'weight': 1,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Seed #6 - Dusk',
            'icon': '6️⃣',
            'rarity': 'common',
            'weight': 1,
            'accent': false,
            'image_url': null
          },
        ];
      case 'daily':
        return [
          {
            'title': '+500 XP',
            'icon': '⚡',
            'rarity': 'common',
            'weight': 3,
            'accent': false,
            'image_url': null
          },
          {
            'title': '100 Gems',
            'icon': '💎',
            'rarity': 'legendary',
            'weight': 1,
            'accent': true,
            'image_url': null
          },
          {
            'title': 'Streak Shield',
            'icon': '🛡️',
            'rarity': 'rare',
            'weight': 2,
            'accent': false,
            'image_url': null
          },
          {
            'title': '250 Coins',
            'icon': '🪙',
            'rarity': 'common',
            'weight': 3,
            'accent': false,
            'image_url': null
          },
          {
            'title': '2x Multiplier',
            'icon': '🔥',
            'rarity': 'epic',
            'weight': 1,
            'accent': true,
            'image_url': null
          },
        ];
      case 'blank':
        return [
          {
            'title': 'Prize 1',
            'icon': '🎁',
            'rarity': 'common',
            'weight': 10,
            'accent': false,
            'image_url': null
          }
        ];
      case 'giveaway':
      default:
        return [
          {
            'title': 'Studio Headphones',
            'icon': '🎧',
            'rarity': 'legendary',
            'weight': 1,
            'accent': true,
            'image_url': null
          },
          {
            'title': '\$50 Gift Card',
            'icon': '💳',
            'rarity': 'epic',
            'weight': 2,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Mechanical Keyboard',
            'icon': '⌨️',
            'rarity': 'rare',
            'weight': 2,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'VIP Pass',
            'icon': '🎟️',
            'rarity': 'legendary',
            'weight': 1,
            'accent': true,
            'image_url': null
          },
          {
            'title': 'Matte Mug',
            'icon': '☕',
            'rarity': 'common',
            'weight': 3,
            'accent': false,
            'image_url': null
          },
          {
            'title': 'Bonus Spin',
            'icon': '🔄',
            'rarity': 'rare',
            'weight': 2,
            'accent': false,
            'image_url': null
          },
        ];
    }
  }

  Future<String?> _uploadSliceImage(Uint8List bytes) async {
    try {
      final localPath = await VMediaCache.saveBytes(bytes, ext: 'jpg');
      final path =
          '${widget.ownerId}/${DateTime.now().millisecondsSinceEpoch}_${math.Random().nextInt(9999)}.jpg';
      await _sb.storage.from('spin-media').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );
      final url = _sb.storage.from('spin-media').getPublicUrl(path);
      await VMediaCache.register(url, localPath);
      return url;
    } catch (e) {
      if (mounted) _toast('Image upload failed: $e');
      return null;
    }
  }

  // =========================================================================
  // SLICE EDITOR
  // =========================================================================
  Future<Map<String, dynamic>?> _openSliceEditor(
    BuildContext ctx, {
    Map<String, dynamic>? initial,
  }) async {
    final titleCtrl =
        TextEditingController(text: (initial?['title'] ?? '').toString());
    final iconCtrl =
        TextEditingController(text: (initial?['icon'] ?? '🎁').toString());
    String rarity = (initial?['rarity'] ?? 'common').toString();
    int weight = ((initial?['weight'] as num?)?.toInt() ?? 10).clamp(1, 100);
    String? imageUrl = initial?['image_url']?.toString();
    Uint8List? pickedBytes;
    bool uploading = false;

    final saved = await showModalBottomSheet<bool>(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF101116),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (s) => StatefulBuilder(
        builder: (sctx, setL) {
          Future<void> pickImg() async {
            try {
              final x = await ImagePicker().pickImage(
                source: ImageSource.gallery,
                maxWidth: 600,
                imageQuality: 78,
              );
              if (x == null) return;
              final bytes = await x.readAsBytes();
              if (!mounted) return;
              setL(() {
                pickedBytes = bytes;
                uploading = true;
              });
              final url = await _uploadSliceImage(bytes);
              if (!sctx.mounted) return;
              setL(() {
                uploading = false;
                if (url != null) imageUrl = url;
              });
            } catch (e) {
              setL(() => uploading = false);
              if (mounted) _toast('Could not pick image');
            }
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 14,
              bottom: MediaQuery.of(sctx).viewInsets.bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        initial == null ? 'Add Slice' : 'Edit Slice',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.pop(sctx, false),
                        icon: const Icon(Icons.close,
                            color: Colors.white70, size: 20),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: const Color(0xFF171A22),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _rarityColor(rarity).withAlpha(170),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: pickedBytes != null
                              ? Image.memory(pickedBytes!, fit: BoxFit.cover)
                              : (imageUrl != null && imageUrl!.isNotEmpty
                                  ? VMediaImage(imageUrl!, fit: BoxFit.cover)
                                  : Center(
                                      child: Text(
                                        iconCtrl.text.isEmpty
                                            ? '🎁'
                                            : iconCtrl.text,
                                        style: const TextStyle(fontSize: 32),
                                      ),
                                    )),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            OutlinedButton.icon(
                              onPressed: uploading ? null : pickImg,
                              icon: uploading
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Icon(Icons.image_outlined, size: 16),
                              label: Text(imageUrl == null && pickedBytes == null
                                  ? 'Add picture'
                                  : 'Change picture'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: _border),
                              ),
                            ),
                            if (imageUrl != null || pickedBytes != null)
                              TextButton(
                                onPressed: () => setL(() {
                                  imageUrl = null;
                                  pickedBytes = null;
                                }),
                                child: const Text('Remove picture',
                                    style: TextStyle(
                                        color: _red, fontSize: 12)),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleCtrl,
                    onChanged: (_) => setL(() {}),
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Prize / Slice title',
                      hintStyle: const TextStyle(color: Colors.white38),
                      filled: true,
                      fillColor: const Color(0xFF1C1F24),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      SizedBox(
                        width: 82,
                        child: TextField(
                          controller: iconCtrl,
                          maxLength: 4,
                          textAlign: TextAlign.center,
                          onChanged: (_) => setL(() {}),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 16),
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: '🎁',
                            hintStyle: const TextStyle(color: Colors.white38),
                            filled: true,
                            fillColor: const Color(0xFF1C1F24),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Emoji/icon shown if no picture is added.',
                          style: TextStyle(color: _grey, fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('Rarity',
                      style: TextStyle(color: _grey, fontSize: 12)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final r in [
                        'common',
                        'rare',
                        'epic',
                        'legendary'
                      ])
                        ChoiceChip(
                          label: Text(r[0].toUpperCase() + r.substring(1)),
                          selected: rarity == r,
                          selectedColor: _rarityColor(r),
                          backgroundColor: const Color(0xFF1A1D24),
                          labelStyle: TextStyle(
                            color:
                                rarity == r ? Colors.black : Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                          onSelected: (_) => setL(() => rarity = r),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text('Weight / Odds: $weight',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13)),
                      const Spacer(),
                      const Text('Higher = more common',
                          style: TextStyle(color: _grey, fontSize: 11)),
                    ],
                  ),
                  Slider(
                    value: weight.toDouble(),
                    min: 1,
                    max: 100,
                    divisions: 99,
                    activeColor: _rarityColor(rarity),
                    label: '$weight',
                    onChanged: (v) => setL(() => weight = v.round()),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: titleCtrl.text.trim().isEmpty
                          ? null
                          : () => Navigator.pop(sctx, true),
                      child: const Text('Save Slice',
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

    final title = titleCtrl.text.trim();
    final icon = iconCtrl.text.trim();
    titleCtrl.dispose();
    iconCtrl.dispose();
    if (saved != true || title.isEmpty) return null;

    return <String, dynamic>{
      if (initial?['id'] != null) 'id': initial!['id'],
      'title': title,
      'icon': icon.isEmpty ? '🎁' : icon,
      'rarity': rarity,
      'weight': weight,
      'image_url': imageUrl,
      'accent': rarity == 'legendary' || initial?['accent'] == true,
      'is_claimed': initial?['is_claimed'] == true,
      'claimed_by': initial?['claimed_by'],
      'claimed_at': initial?['claimed_at'],
    };
  }

  // =========================================================================
  // BOARD EDITOR
  // =========================================================================
  Future<void> _openBoardEditor({bool editing = false}) async {
    final existing = editing ? _board : null;
    final titleCtrl =
        TextEditingController(text: (existing?['title'] ?? '').toString());
    String shape = (existing?['shape'] ?? 'circle').toString();
    bool isLive = existing?['is_live'] == true || !editing;
    int timerSec = (existing?['turn_timer_sec'] as num? ?? 0).toInt();

    final List<Map<String, dynamic>> tempSlices = editing
        ? [for (final s in _slices) Map<String, dynamic>.from(s)]
        : _preset('codm');
    final List<String> pickedQueue = editing
        ? [
            for (final q in _queue)
              if (q['has_spun'] != true) q['user_id'].toString()
          ]
        : [];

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
            if (tempSlices.length >= 12) {
              _toast('Max 12 slices');
              return;
            }
            final s = await _openSliceEditor(ctx);
            if (s != null) set(() => tempSlices.add(s));
          }

          Future<void> editSlice(int i) async {
            final s = await _openSliceEditor(ctx, initial: tempSlices[i]);
            if (s != null) set(() => tempSlices[i] = s);
          }

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 12,
              ),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.88,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          editing ? 'Edit Spin Board' : 'New Spin Board',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          icon: const Icon(Icons.close,
                              color: Colors.white70, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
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
                          borderSide: BorderSide.none,
                        ),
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
                            label: Text(
                              s == 'circle'
                                  ? 'Circle Wheel'
                                  : (s == 'square'
                                      ? 'Square Grid'
                                      : 'Rectangle'),
                            ),
                            selected: shape == s,
                            selectedColor: _gold,
                            backgroundColor: const Color(0xFF1A1D24),
                            labelStyle: TextStyle(
                              color: shape == s ? Colors.black : Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) => set(() => shape = s),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Live mode (everyone watches + turn queue)',
                            style: TextStyle(color: Colors.white, fontSize: 13),
                          ),
                        ),
                        Switch(
                          value: isLive,
                          activeThumbColor: Colors.white,
                          activeTrackColor: _gold,
                          onChanged: (v) => set(() => isLive = v),
                        ),
                      ],
                    ),
                    if (isLive) ...[
                      const Text('Auto-skip turn timer',
                          style: TextStyle(color: _grey, fontSize: 12)),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final t in [0, 30, 60])
                            ChoiceChip(
                              label: Text(t == 0 ? 'Off' : '${t}s'),
                              selected: timerSec == t,
                              selectedColor: _gold,
                              backgroundColor: const Color(0xFF1A1D24),
                              labelStyle: TextStyle(
                                color:
                                    timerSec == t ? Colors.black : Colors.white,
                                fontSize: 12,
                              ),
                              onSelected: (_) => set(() => timerSec = t),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text('Slices (${tempSlices.length}/12)',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            )),
                        const Spacer(),
                        PopupMenuButton<String>(
                          color: const Color(0xFF1A1D24),
                          icon: const Icon(Icons.auto_awesome,
                              color: _gold, size: 18),
                          tooltip: 'Load preset',
                          onSelected: (k) => set(() => tempSlices
                            ..clear()
                            ..addAll(_preset(k))),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'codm',
                                child: Text('CODM Lucky Draw',
                                    style: TextStyle(color: Colors.white))),
                            PopupMenuItem(
                                value: 'giveaway',
                                child: Text('Giveaway',
                                    style: TextStyle(color: Colors.white))),
                            PopupMenuItem(
                                value: 'tournament',
                                child: Text('Tournament Seed',
                                    style: TextStyle(color: Colors.white))),
                            PopupMenuItem(
                                value: 'daily',
                                child: Text('Daily Bonus',
                                    style: TextStyle(color: Colors.white))),
                            PopupMenuItem(
                                value: 'blank',
                                child: Text('Blank',
                                    style: TextStyle(color: Colors.white))),
                          ],
                        ),
                        TextButton.icon(
                          onPressed: addSlice,
                          icon: const Icon(Icons.add, size: 16, color: _gold),
                          label: const Text('Add',
                              style:
                                  TextStyle(color: _gold, fontSize: 12.5)),
                        ),
                      ],
                    ),
                    Expanded(
                      child: tempSlices.isEmpty
                          ? const Center(
                              child: Text('No slices yet. Tap Add or a preset.',
                                  style:
                                      TextStyle(color: _grey, fontSize: 12)))
                          : ListView.builder(
                              itemCount: tempSlices.length,
                              itemBuilder: (_, i) {
                                final s = tempSlices[i];
                                final rar = (s['rarity'] ?? 'common').toString();
                                final claimed = s['is_claimed'] == true;
                                return GestureDetector(
                                  onTap: () => editSlice(i),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 6),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF101116),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: _rarityColor(rar)
                                            .withAlpha(claimed ? 50 : 130),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 36,
                                          height: 36,
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(7),
                                            child: (s['image_url'] != null &&
                                                    s['image_url']
                                                        .toString()
                                                        .isNotEmpty)
                                                ? VMediaImage(
                                                    s['image_url'].toString(),
                                                    fit: BoxFit.cover,
                                                  )
                                                : Container(
                                                    color: _rarityColor(rar)
                                                        .withAlpha(35),
                                                    alignment: Alignment.center,
                                                    child: Text(
                                                      (s['icon'] ?? '🎁')
                                                          .toString(),
                                                      style: const TextStyle(
                                                          fontSize: 18),
                                                    ),
                                                  ),
                                          ),
                                        ),
                                        const SizedBox(width: 9),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                (s['title'] ?? '').toString(),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: claimed
                                                      ? _grey
                                                      : Colors.white,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              Text(
                                                '${rar.toUpperCase()} • w${s['weight']}${claimed ? ' • CLAIMED' : ''}',
                                                style: TextStyle(
                                                  color: claimed
                                                      ? _red
                                                      : _rarityColor(rar),
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          visualDensity:
                                              VisualDensity.compact,
                                          icon: const Icon(Icons.edit_outlined,
                                              size: 16, color: _accent),
                                          onPressed: () => editSlice(i),
                                        ),
                                        IconButton(
                                          visualDensity:
                                              VisualDensity.compact,
                                          icon: const Icon(Icons.arrow_upward,
                                              size: 16, color: _grey),
                                          onPressed: i == 0
                                              ? null
                                              : () => set(() {
                                                    final t = tempSlices[i - 1];
                                                    tempSlices[i - 1] =
                                                        tempSlices[i];
                                                    tempSlices[i] = t;
                                                  }),
                                        ),
                                        IconButton(
                                          visualDensity:
                                              VisualDensity.compact,
                                          icon: const Icon(
                                              Icons.arrow_downward,
                                              size: 16,
                                              color: _grey),
                                          onPressed: i == tempSlices.length - 1
                                              ? null
                                              : () => set(() {
                                                    final t = tempSlices[i + 1];
                                                    tempSlices[i + 1] =
                                                        tempSlices[i];
                                                    tempSlices[i] = t;
                                                  }),
                                        ),
                                        IconButton(
                                          visualDensity:
                                              VisualDensity.compact,
                                          icon: const Icon(Icons.close,
                                              size: 17, color: _red),
                                          onPressed: () {
                                            if (claimed) {
                                              _toast(
                                                  'Claimed slice cannot be removed');
                                              return;
                                            }
                                            set(() => tempSlices.removeAt(i));
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    if (isLive) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Text('Turn Queue (tap to add)',
                              style: TextStyle(color: _grey, fontSize: 12)),
                          const Spacer(),
                          Text('${pickedQueue.length} selected',
                              style: const TextStyle(
                                  color: _grey, fontSize: 11)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 34,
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
                                          : Colors.white,
                                    ),
                                  ),
                                  selected: pickedQueue
                                      .contains(m['user_id'].toString()),
                                  selectedColor: _gold,
                                  backgroundColor: const Color(0xFF1A1D24),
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
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _gold,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(
                          editing ? 'Save Board Changes' : 'Create Spin Board',
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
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
      if (!editing) {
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
            'icon': s['icon'],
            'image_url': s['image_url'],
            'rarity': s['rarity'],
            'weight': s['weight'],
            'accent': s['accent'] == true,
          });
        }
        if (isLive && pickedQueue.isNotEmpty) {
          for (var i = 0; i < pickedQueue.length; i++) {
            await _sb.from('spin_queue').upsert({
              'board_id': bid,
              'user_id': pickedQueue[i],
              'position': i,
              'has_spun': false,
            }, onConflict: 'board_id,user_id');
          }
        }
        await _loadBoards();
        if (mounted) await _selectBoard(Map<String, dynamic>.from(row as Map));
      } else {
        final bid = _board!['id'].toString();
        await _sb.from('spin_boards').update({
          'title': title,
          'shape': shape,
          'is_live': isLive,
          'turn_timer_sec': timerSec,
        }).eq('id', bid);

        final existingIds = {for (final s in _slices) s['id'].toString()};
        final keptIds = {
          for (final s in tempSlices)
            if (s['id'] != null) s['id'].toString()
        };
        for (final old in _slices) {
          final oid = old['id'].toString();
          if (!keptIds.contains(oid)) {
            if (old['is_claimed'] == true) continue;
            await _sb.from('spin_slices').delete().eq('id', oid);
          }
        }
        for (var i = 0; i < tempSlices.length; i++) {
          final s = tempSlices[i];
          final payload = {
            'board_id': bid,
            'sort_order': i,
            'title': s['title'],
            'icon': s['icon'],
            'image_url': s['image_url'],
            'rarity': s['rarity'],
            'weight': s['weight'],
            'accent': s['accent'] == true,
          };
          if (s['id'] != null && existingIds.contains(s['id'].toString())) {
            await _sb.from('spin_slices').update(payload).eq('id', s['id']);
          } else {
            await _sb.from('spin_slices').insert(payload);
          }
        }

        if (isLive) {
          final existingQueue = _queue;
          final spunMap = {
            for (final q in existingQueue)
              q['user_id'].toString(): q['has_spun'] == true
          };
          if (_board?['status'] == 'draft') {
            await _sb.from('spin_queue').delete().eq('board_id', bid);
            for (var i = 0; i < pickedQueue.length; i++) {
              await _sb.from('spin_queue').insert({
                'board_id': bid,
                'user_id': pickedQueue[i],
                'position': i,
                'has_spun': false,
              });
            }
          } else {
            final keepSet = pickedQueue.toSet();
            for (final q in existingQueue) {
              final uid = q['user_id'].toString();
              if (!keepSet.contains(uid) && q['has_spun'] != true) {
                await _sb.from('spin_queue').delete().eq('id', q['id']);
              }
            }
            for (var i = 0; i < pickedQueue.length; i++) {
              final uid = pickedQueue[i];
              await _sb.from('spin_queue').upsert({
                'board_id': bid,
                'user_id': uid,
                'position': i,
                'has_spun': spunMap[uid] == true,
              }, onConflict: 'board_id,user_id');
            }
          }
        }
        _toast('Board updated');
        final refreshed = await _sb
            .from('spin_boards')
            .select()
            .eq('id', bid)
            .single();
        if (mounted) {
          await _selectBoard(Map<String, dynamic>.from(refreshed as Map));
        }
      }
    } catch (e) {
      _toast('Could not save board: $e');
    }
  }

  // =========================================================================
  // BUILD
  // =========================================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(_board == null ? 'Spin Board' : 'Lucky Draw',
            style: const TextStyle(color: Colors.white, fontSize: 17)),
        actions: [
          if (_isAdmin && _board != null)
            IconButton(
              onPressed: () => _openBoardEditor(editing: true),
              icon: const Icon(Icons.edit_outlined, color: Colors.white),
              tooltip: 'Edit slices & board',
            ),
          if (_isAdmin && _board == null)
            IconButton(
              onPressed: () => _openBoardEditor(editing: false),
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
                    backgroundColor: _gold, foregroundColor: Colors.black),
                onPressed: () => _openBoardEditor(editing: false),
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
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: _gold.withAlpha(30),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _gold.withAlpha(120)),
                  ),
                  child: Icon(
                    b['shape'] == 'circle'
                        ? Icons.donut_large
                        : (b['shape'] == 'square'
                            ? Icons.grid_view_rounded
                            : Icons.view_agenda_outlined),
                    color: _gold,
                    size: 20,
                  ),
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
        ? turnUser == _me &&
            status == 'active' &&
            !_isAnimating &&
            !_spinRequestPending
        : b['created_by'].toString() == _me &&
            status == 'active' &&
            !_isAnimating;
    final shape = (b['shape'] ?? 'circle').toString();

    return Stack(
      children: [
        Positioned.fill(child: CustomPaint(painter: _TechBackdropPainter())),
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _board = null),
                    child: const Icon(Icons.arrow_back,
                        color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (b['title'] ?? 'Lucky Draw').toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (_isAdmin)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _openBoardEditor(editing: true),
                      icon: const Icon(Icons.edit_outlined,
                          color: Colors.white70, size: 18),
                      tooltip: 'Edit board',
                    ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: status == 'active'
                          ? _green.withAlpha(35)
                          : const Color(0xFF1B1F27),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: status == 'active'
                              ? _green.withAlpha(120)
                              : _border),
                    ),
                    child: Text(
                      status.toUpperCase(),
                      style: TextStyle(
                        color: status == 'active' ? _green : _accent,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (isLive && status == 'active' && turnUser != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: myTurn
                      ? const Color(0xFF1B2A3F)
                      : const Color(0xFF12141D),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: myTurn ? _accent : _border,
                      width: myTurn ? 1.4 : 1),
                ),
                child: Row(
                  children: [
                    VAvatar(
                        url: _profiles[turnUser]?['avatar_url']?.toString(),
                        size: 26),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            myTurn
                                ? 'Your turn! Tap SPIN'
                                : "${_nameOf(turnUser)}'s turn",
                            style: TextStyle(
                              color: myTurn ? _accent : Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (_turnSecondsLeft > 0)
                            Text(
                              'Auto-skip in ${_turnSecondsLeft}s',
                              style: const TextStyle(
                                  color: _gold, fontSize: 10.5),
                            ),
                        ],
                      ),
                    ),
                    if (_isAdmin && !myTurn)
                      TextButton(
                        onPressed: _skipTurn,
                        child: const Text('Skip',
                            style: TextStyle(color: _gold, fontSize: 12)),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: shape == 'circle'
                    ? _circleBoard(myTurn, status, isLive)
                    : _gridBoard(
                        isWide: shape == 'rectangle',
                        myTurn: myTurn,
                        status: status,
                        isLive: isLive,
                      ),
              ),
            ),
            if (_resultBanner != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: GestureDetector(
                  onTap: () {
                    if (_events.isNotEmpty) {
                      setState(() => _winnerOverlay = _events.first);
                      _confettiCtrl.forward(from: 0);
                    }
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: _gold.withAlpha(25),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _gold.withAlpha(180)),
                    ),
                    child: Text(
                      _resultBanner!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _gold,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            _bottomControls(myTurn: myTurn, status: status, isLive: isLive),
          ],
        ),
        AnimatedBuilder(
          animation: _confettiCtrl,
          builder: (_, __) {
            if (_confettiCtrl.value <= 0 || _confettiCtrl.value >= 1) {
              return const SizedBox.shrink();
            }
            return IgnorePointer(
              child: CustomPaint(
                size: MediaQuery.of(context).size,
                painter: _ConfettiPainter(_confettiCtrl.value),
              ),
            );
          },
        ),
        if (_winnerOverlay != null) _winnerModalOverlay(_winnerOverlay!),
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
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        child: Row(
          children: [
            if (status == 'draft' && _isAdmin)
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _gold,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: _startBoard,
                  child: const Text('START DRAW',
                      style: TextStyle(
                          fontWeight: FontWeight.w900, letterSpacing: 0.6)),
                ),
              )
            else if (status == 'active')
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        myTurn ? _green : const Color(0xFF1B1F27),
                    foregroundColor: myTurn ? Colors.black : _grey,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: myTurn ? _spinNow : null,
                  child: Text(
                    _isAnimating || _spinRequestPending
                        ? 'SPINNING...'
                        : (myTurn
                            ? (isLive ? 'SPIN NOW' : 'DRAW')
                            : 'Waiting for turn...'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, letterSpacing: 0.5),
                  ),
                ),
              )
            else
              Expanded(
                child: Text(
                  'Board ${status.toUpperCase()}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _grey, fontSize: 13),
                ),
              ),
            if (_isAdmin && !isLive && status != 'closed') ...[
              const SizedBox(width: 6),
              IconButton(
                onPressed: _resetClaims,
                icon: const Icon(Icons.restart_alt, color: _accent),
                tooltip: 'Reset claims',
              ),
            ],
            if (_isAdmin && status != 'closed') ...[
              const SizedBox(width: 4),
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

  // =========================================================================
  // CIRCLE WHEEL (WIDGET SLICES + TECH BEZEL)
  // =========================================================================
  Widget _circleBoard(bool myTurn, String status, bool isLive) {
    if (_slices.isEmpty) {
      return const Center(
        child: Text('No slices on this board.',
            style: TextStyle(color: _grey)),
      );
    }
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = math.min(constraints.maxWidth, constraints.maxHeight);
            final radius = size / 2;
            return SizedBox(
              width: size,
              height: size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Outer metallic bezel + wedge backgrounds
                  CustomPaint(
                    size: Size.square(size),
                    painter: _WheelBackgroundPainter(
                      slices: _slices,
                      rarityColor: _rarityColor,
                    ),
                  ),
                  // Rotating slice contents (widgets with VMediaImage)
                  Transform.rotate(
                    angle: _rotation,
                    child: SizedBox(
                      width: size,
                      height: size,
                      child: Stack(
                        children: [
                          for (var i = 0; i < _slices.length; i++)
                            _wheelSliceWidget(i, size, radius),
                        ],
                      ),
                    ),
                  ),
                  // Pointer
                  Positioned(
                    top: 2,
                    child: AnimatedBuilder(
                      animation: _pointerCtrl,
                      builder: (_, __) {
                        final angle =
                            math.sin(_pointerCtrl.value * math.pi) * -0.45;
                        return Transform.rotate(
                          angle: angle,
                          alignment: Alignment.topCenter,
                          child: _PointerWidget(),
                        );
                      },
                    ),
                  ),
                  // Center hub
                  _centerHub(
                    size: size,
                    myTurn: myTurn,
                    status: status,
                    isLive: isLive,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _wheelSliceWidget(int i, double size, double radius) {
    final slices = _slices;
    if (slices.isEmpty) return const SizedBox.shrink();
    final sweep = _segmentSweep(i, slices);
    final mid = _segmentMidAngle(i, slices);
    final s = slices[i];
    final rar = (s['rarity'] ?? 'common').toString();
    final color = _rarityColor(rar);
    final claimed = s['is_claimed'] == true;
    final imageUrl = s['image_url']?.toString();
    final count = slices.length;

    // Distance from center for content card
    final dist = radius * 0.56;
    final dx = math.cos(mid) * dist;
    final dy = math.sin(mid) * dist;
    // Radial orientation: top of card points outward
    final rot = mid + math.pi / 2;

    // Compactness based on slice sweep
    final compact = sweep < 0.55 || count > 8;
    final veryCompact = sweep < 0.36 || count > 10;
    final imgSize = veryCompact
        ? 24.0
        : (compact ? 32.0 : math.min(radius * 0.24, 48.0));
    final cardW = compact ? math.min(radius * 0.62, 88.0) : math.min(radius * 0.52, 112.0);

    return Positioned(
      left: size / 2 + dx - cardW / 2,
      top: size / 2 + dy - 42,
      child: Transform.rotate(
        angle: rot,
        child: SizedBox(
          width: cardW,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Image or emoji
              Container(
                width: imgSize,
                height: imgSize,
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha(110),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: color.withAlpha(claimed ? 50 : 200),
                    width: 1.2,
                  ),
                  boxShadow: claimed
                      ? null
                      : [
                          BoxShadow(
                            color: color.withAlpha(80),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                        ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: (imageUrl != null &&
                          imageUrl.isNotEmpty &&
                          !claimed)
                      ? VMediaImage(
                          imageUrl,
                          fit: BoxFit.contain,
                          backgroundColor: Colors.transparent,
                        )
                      : Center(
                          child: Text(
                            claimed ? '🔒' : (s['icon'] ?? '🎁').toString(),
                            style: TextStyle(fontSize: imgSize * 0.55),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 3),
              // Label
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha(150),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  (s['title'] ?? '').toString(),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: claimed ? Colors.white38 : Colors.white,
                    fontSize: veryCompact ? 7.5 : (compact ? 8.5 : 10),
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    shadows: const [
                      Shadow(color: Colors.black, blurRadius: 3),
                    ],
                  ),
                ),
              ),
              if (claimed) ...[
                const SizedBox(height: 2),
                Transform.rotate(
                  angle: -0.18,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xDD000000),
                      border: Border.all(color: _red, width: 1),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: const Text(
                      'CLAIMED',
                      style: TextStyle(
                        color: _red,
                        fontSize: 7,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _centerHub({
    required double size,
    required bool myTurn,
    required String status,
    required bool isLive,
  }) {
    return GestureDetector(
      onTap: myTurn ? _spinNow : null,
      child: Container(
        width: size * 0.27,
        height: size * 0.27,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: myTurn
                ? const [Color(0xFF4A3714), Color(0xFF171008)]
                : const [Color(0xFF262A35), Color(0xFF0D0F14)],
          ),
          border: Border.all(
            color: myTurn ? _gold : const Color(0xFF4A5160),
            width: 2.6,
          ),
          boxShadow: [
            BoxShadow(
              color: myTurn
                  ? _gold.withAlpha(140)
                  : Colors.black.withAlpha(220),
              blurRadius: 18,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.keyboard_double_arrow_down_rounded,
                color: myTurn ? _gold : _grey, size: size * 0.04),
            Text(
              'LUCKY',
              style: TextStyle(
                color: myTurn ? _gold : Colors.white70,
                fontSize: 8.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
              ),
            ),
            Text(
              'DRAW',
              style: TextStyle(
                color: myTurn ? Colors.white : Colors.white70,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: myTurn ? _gold : const Color(0xFF1B1F27),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _isAnimating
                    ? '...'
                    : (myTurn
                        ? (isLive ? 'SPIN' : 'DRAW')
                        : (status == 'draft' ? 'READY' : 'WAIT')),
                style: TextStyle(
                  color: myTurn ? Colors.black : _grey,
                  fontSize: 8,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // CODM GRID
  // =========================================================================
  Widget _gridBoard({
    required bool isWide,
    required bool myTurn,
    required String status,
    required bool isLive,
  }) {
    if (_slices.isEmpty) {
      return const Center(
        child: Text('No slices on this board.',
            style: TextStyle(color: _grey)),
      );
    }

    final useRing = !isWide && _slices.length <= 8;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF353A46), width: 1.6),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF12151C), Color(0xFF07080B)],
        ),
        boxShadow: const [
          BoxShadow(color: Colors.black, blurRadius: 18, spreadRadius: 2),
        ],
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          // Header banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: const LinearGradient(
                colors: [Color(0xFF2A2112), Color(0xFF120E08)],
              ),
              border: Border.all(color: _gold.withAlpha(150)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.emoji_events_rounded, color: _gold, size: 16),
                const SizedBox(width: 6),
                Text(
                  'LUCKY DRAW',
                  style: TextStyle(
                    color: _gold,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.emoji_events_rounded, color: _gold, size: 16),
              ],
            ),
          ),
          Expanded(
            child: useRing
                ? _buildRingGrid(myTurn, status, isLive)
                : _buildFullGrid(myTurn, status, isLive, isWide),
          ),
        ],
      ),
    );
  }

  Widget _buildRingGrid(bool myTurn, String status, bool isLive) {
    final ringPositions = <int, int>{
      0: 0,
      1: 1,
      2: 2,
      3: 5,
      4: 8,
      5: 7,
      6: 6,
      7: 3,
    };
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 7,
        mainAxisSpacing: 7,
      ),
      itemCount: 9,
      itemBuilder: (_, cell) {
        if (cell == 4) {
          return _centerDrawPanel(myTurn, status, isLive);
        }
        int? sliceIndex;
        ringPositions.forEach((k, v) {
          if (v == cell && k < _slices.length) sliceIndex = k;
        });
        if (sliceIndex == null) {
          return Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0B0D12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF1B1E26)),
            ),
          );
        }
        return _gridTile(sliceIndex!);
      },
    );
  }

  Widget _buildFullGrid(
      bool myTurn, String status, bool isLive, bool isWide) {
    return Column(
      children: [
        Expanded(
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: isWide ? 4 : 3,
              crossAxisSpacing: 7,
              mainAxisSpacing: 7,
              childAspectRatio: isWide ? 1.15 : 0.9,
            ),
            itemCount: _slices.length,
            itemBuilder: (_, i) => _gridTile(i),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 46,
          child: _centerDrawPanel(myTurn, status, isLive, wide: true),
        ),
      ],
    );
  }

  Widget _centerDrawPanel(
    bool myTurn,
    String status,
    bool isLive, {
    bool wide = false,
  }) {
    return GestureDetector(
      onTap: myTurn ? _spinNow : null,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: RadialGradient(
            colors: myTurn
                ? const [Color(0xFF4A3714), Color(0xFF151008)]
                : const [Color(0xFF1B1E26), Color(0xFF0B0D12)],
          ),
          border: Border.all(
            color: myTurn ? _gold : const Color(0xFF353A46),
            width: 1.8,
          ),
          boxShadow: myTurn
              ? [
                  BoxShadow(
                    color: _gold.withAlpha(110),
                    blurRadius: 14,
                    spreadRadius: 1,
                  )
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.keyboard_double_arrow_up_rounded,
                color: myTurn ? _gold : _grey, size: wide ? 18 : 16),
            Text(
              'LUCKY DRAW',
              style: TextStyle(
                color: myTurn ? _gold : Colors.white70,
                fontSize: wide ? 11 : 8.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: myTurn ? _gold : const Color(0xFF1B1F27),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _isAnimating
                    ? '...'
                    : (myTurn
                        ? (isLive ? 'DRAW / SPIN' : 'DRAW')
                        : (status == 'draft' ? 'READY' : 'WAIT')),
                style: TextStyle(
                  color: myTurn ? Colors.black : _grey,
                  fontSize: wide ? 9.5 : 7.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Icon(Icons.keyboard_double_arrow_down_rounded,
                color: myTurn ? _gold : _grey, size: wide ? 18 : 16),
          ],
        ),
      ),
    );
  }

  Widget _gridTile(int i) {
    final s = _slices[i];
    final rar = (s['rarity'] ?? 'common').toString();
    final claimed = s['is_claimed'] == true;
    final active = _highlightIndex == i;
    final color = _rarityColor(rar);
    final imageUrl = s['image_url']?.toString();
    final claimedBy = s['claimed_by']?.toString();

    return AnimatedScale(
      scale: active ? 1.04 : 1.0,
      duration: const Duration(milliseconds: 90),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(11),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: claimed
                ? const [Color(0xFF0C0E12), Color(0xFF07080B)]
                : [
                    color.withAlpha(active ? 110 : 55),
                    const Color(0xFF0E1016),
                  ],
          ),
          border: Border.all(
            color: active ? _gold : color.withAlpha(claimed ? 45 : 190),
            width: active ? 2.2 : 1.2,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: _gold.withAlpha(120),
                    blurRadius: 12,
                    spreadRadius: 1,
                  )
                ]
              : null,
        ),
        child: Stack(
          children: [
            Column(
              children: [
                // Header strip
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: color.withAlpha(claimed ? 20 : 45),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(10),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.diamond_outlined, color: color, size: 10),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          rar.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: color,
                            fontSize: 7.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Main image
                Expanded(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(5),
                    child: Center(
                      child: (imageUrl != null &&
                              imageUrl.isNotEmpty &&
                              !claimed)
                          ? VMediaImage(
                              imageUrl,
                              fit: BoxFit.contain,
                              backgroundColor: Colors.transparent,
                            )
                          : Text(
                              claimed ? '🔒' : (s['icon'] ?? '🎁').toString(),
                              style: const TextStyle(fontSize: 28),
                            ),
                    ),
                  ),
                ),
                // Title bar
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                  decoration: const BoxDecoration(
                    color: Color(0xAA000000),
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(10),
                    ),
                  ),
                  child: Text(
                    (s['title'] ?? '').toString(),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: claimed ? _grey : Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                    ),
                  ),
                ),
              ],
            ),
            if (claimed)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(120),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Center(
                    child: Transform.rotate(
                      angle: -0.2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: const Color(0xDD000000),
                          border: Border.all(color: _red, width: 1.5),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'CLAIMED',
                              style: TextStyle(
                                color: _red,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                              ),
                            ),
                            if (claimedBy != null)
                              Text(
                                _nameOf(claimedBy),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 7.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // WINNER MODAL
  // =========================================================================
  Widget _winnerModalOverlay(Map<String, dynamic> ev) {
    final sid = ev['slice_id']?.toString();
    final slice = _slices.where((s) => s['id'].toString() == sid).toList();
    final title =
        slice.isNotEmpty ? (slice.first['title'] ?? 'Prize').toString() : 'Prize';
    final rar =
        slice.isNotEmpty ? (slice.first['rarity'] ?? 'common').toString() : 'common';
    final imageUrl =
        slice.isNotEmpty ? slice.first['image_url']?.toString() : null;
    final icon =
        slice.isNotEmpty ? (slice.first['icon'] ?? '🏆').toString() : '🏆';
    final spinnerId = ev['spinner_id']?.toString();
    final spinnerName = _nameOf(spinnerId);
    final color = _rarityColor(rar);

    return Positioned.fill(
      child: Container(
        color: Colors.black.withAlpha(210),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(22),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF0F1117),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: color.withAlpha(200), width: 1.8),
            boxShadow: [
              BoxShadow(
                color: color.withAlpha(90),
                blurRadius: 26,
                spreadRadius: 2,
              )
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withAlpha(30),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withAlpha(150)),
                ),
                child: Text(
                  '${rar.toUpperCase()} PRIZE',
                  style: TextStyle(
                    color: color,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  color: color.withAlpha(25),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: color.withAlpha(180), width: 1.4),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: (imageUrl != null && imageUrl.isNotEmpty)
                      ? VMediaImage(
                          imageUrl,
                          fit: BoxFit.contain,
                          backgroundColor: Colors.transparent,
                        )
                      : Center(
                          child: Text(icon,
                              style: const TextStyle(fontSize: 54)),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  VAvatar(
                      url: _profiles[spinnerId]?['avatar_url']?.toString(),
                      size: 22),
                  const SizedBox(width: 6),
                  Text(
                    'Won by $spinnerName',
                    style: const TextStyle(
                      color: _gold,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _gold,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => setState(() => _winnerOverlay = null),
                  child: const Text(
                    'AWESOME',
                    style: TextStyle(
                        fontWeight: FontWeight.w900, letterSpacing: 0.6),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// POINTER WIDGET
// ============================================================================
class _PointerWidget extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: _gold,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.black, width: 2),
            boxShadow: const [
              BoxShadow(
                color: Color(0xAAE0A24A),
                blurRadius: 10,
                spreadRadius: 1,
              )
            ],
          ),
          child: const Icon(Icons.keyboard_arrow_down_rounded,
              color: Colors.black, size: 18),
        ),
        CustomPaint(
          size: const Size(18, 16),
          painter: _PointerTrianglePainter(),
        ),
      ],
    );
  }
}

class _PointerTrianglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = _gold
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ============================================================================
// WHEEL BACKGROUND (METALLIC BEZEL + WEDGES)
// ============================================================================
class _WheelBackgroundPainter extends CustomPainter {
  _WheelBackgroundPainter({
    required this.slices,
    required this.rarityColor,
  });

  final List<Map<String, dynamic>> slices;
  final Color Function(String) rarityColor;

  @override
  void paint(Canvas canvas, Size size) {
    final count = slices.length;
    if (count == 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final outerR = math.min(size.width, size.height) / 2;
    final wheelR = outerR * 0.9;

    // Outer metallic bezel
    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFF2A2F3B), Color(0xFF0B0D12)],
        ).createShader(Rect.fromCircle(center: center, radius: outerR)),
    );
    canvas.drawCircle(
      center,
      outerR - 4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF4B5263),
    );
    canvas.drawCircle(
      center,
      wheelR + 4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x33FFFFFF),
    );

    // Amber tech ticks around bezel
    final tickPaint = Paint()
      ..color = _gold.withAlpha(180)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 24; i++) {
      final a = (i / 24) * math.pi * 2;
      final p1 = Offset(
        center.dx + math.cos(a) * (outerR - 8),
        center.dy + math.sin(a) * (outerR - 8),
      );
      final p2 = Offset(
        center.dx + math.cos(a) * (outerR - 2),
        center.dy + math.sin(a) * (outerR - 2),
      );
      canvas.drawLine(p1, p2, tickPaint);
    }

    // Wedge backgrounds
    final weights = [
      for (final s in slices)
        ((s['weight'] as num?)?.toDouble() ?? 10).clamp(1, 100)
    ];
    final totalW = weights.fold<double>(0, (a, b) => a + b);
    final rect = Rect.fromCircle(center: center, radius: wheelR);
    var cursor = -math.pi / 2;

    for (var i = 0; i < count; i++) {
      final s = slices[i];
      final sweep = (weights[i] / totalW) * math.pi * 2;
      final start = cursor;
      final end = cursor + sweep;
      final rar = (s['rarity'] ?? 'common').toString();
      final color = rarityColor(rar);
      final claimed = s['is_claimed'] == true;

      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(rect, start, sweep, false)
        ..close();

      final fill = Paint()
        ..shader = RadialGradient(
          colors: claimed
              ? const [Color(0xFF15171D), Color(0xFF08090C)]
              : [
                  color.withAlpha(i.isEven ? 120 : 80),
                  const Color(0xFF0D0F14),
                ],
          stops: const [0.0, 0.92],
        ).createShader(rect);
      canvas.drawPath(path, fill);

      // Inner dark vignette near center so content pops
      canvas.drawPath(
        path,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.black.withAlpha(180),
              Colors.transparent,
            ],
            stops: const [0.0, 0.55],
          ).createShader(rect),
      );

      final border = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = color.withAlpha(claimed ? 50 : 190);
      canvas.drawPath(path, border);

      if ((s['accent'] == true || rar == 'legendary') && !claimed) {
        canvas.drawArc(
          rect.deflate(4),
          start + 0.015,
          sweep - 0.03,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = _gold.withAlpha(200),
        );
      }

      cursor = end;
    }

    // Inner hub ring
    canvas.drawCircle(
      center,
      wheelR * 0.27 + 6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFF2C313D),
    );
    canvas.drawCircle(
      center,
      wheelR * 0.27 + 8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _gold.withAlpha(140),
    );
  }

  @override
  bool shouldRepaint(covariant _WheelBackgroundPainter old) => true;
}

// ============================================================================
// TECH BACKDROP (GRID + AMBER CORNERS)
// ============================================================================
class _TechBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // subtle radial spotlight
    final bg = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -0.2),
        colors: [
          const Color(0xFF12151D),
          const Color(0xFF050608),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bg);

    // grid lines
    final grid = Paint()
      ..color = Colors.white.withAlpha(8)
      ..strokeWidth = 1;
    const step = 34.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // corner brackets
    final corner = Paint()
      ..color = _gold.withAlpha(130)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    const len = 22.0;
    const pad = 10.0;
    // top-left
    canvas.drawLine(
        const Offset(pad, pad + len), const Offset(pad, pad), corner);
    canvas.drawLine(
        const Offset(pad, pad), const Offset(pad + len, pad), corner);
    // top-right
    canvas.drawLine(Offset(size.width - pad, pad),
        Offset(size.width - pad - len, pad), corner);
    canvas.drawLine(Offset(size.width - pad, pad),
        Offset(size.width - pad, pad + len), corner);
    // bottom-left
    canvas.drawLine(Offset(pad, size.height - pad - len),
        Offset(pad, size.height - pad), corner);
    canvas.drawLine(Offset(pad, size.height - pad),
        Offset(pad + len, size.height - pad), corner);
    // bottom-right
    canvas.drawLine(Offset(size.width - pad, size.height - pad - len),
        Offset(size.width - pad, size.height - pad), corner);
    canvas.drawLine(Offset(size.width - pad, size.height - pad),
        Offset(size.width - pad - len, size.height - pad), corner);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ============================================================================
// CONFETTI PAINTER
// ============================================================================
class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(42);
    final colors = [
      Colors.white,
      _gold,
      _epic,
      _accent,
      _green,
      _red,
    ];
    final cx = size.width / 2;
    final cy = size.height * 0.42;

    for (var i = 0; i < 90; i++) {
      final angle = rng.nextDouble() * math.pi * 2;
      final speed = 140 + rng.nextDouble() * 260;
      final vx = math.cos(angle) * speed;
      final vy = math.sin(angle) * speed - 120;
      final gravity = 420;
      final x = cx + vx * t;
      final y = cy + vy * t + 0.5 * gravity * t * t;
      final life = (1 - t) * (0.5 + rng.nextDouble() * 0.5);
      if (life <= 0.05) continue;

      final color = colors[i % colors.length];
      final w = 4 + rng.nextDouble() * 5;
      final h = 3 + rng.nextDouble() * 4;
      final rot =
          rng.nextDouble() * math.pi * 2 + t * 8 * (rng.nextBool() ? 1 : -1);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(rot);
      final p = Paint()..color = color.withAlpha((life * 255).round());
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: w, height: h),
          const Radius.circular(1.2),
        ),
        p,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => old.t != t;
}