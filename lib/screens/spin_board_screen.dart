import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  final Map<String, ui.Image> _imgCache = {};
  final Set<String> _imgLoading = {};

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
    for (final img in _imgCache.values) {
      img.dispose();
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

  Future<void> _ensureImageLoaded(String? url) async {
    if (url == null || url.isEmpty) return;
    if (_imgCache.containsKey(url) || _imgLoading.contains(url)) return;
    _imgLoading.add(url);
    try {
      Uint8List? bytes;
      final local = VMediaCache.localPath(url);
      if (local != null && File(local).existsSync()) {
        bytes = await File(local).readAsBytes();
      } else if (url.startsWith('http')) {
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 12);
        try {
          final req = await client.getUrl(Uri.parse(url));
          final res = await req.close();
          if (res.statusCode == 200) {
            final bb = BytesBuilder(copy: false);
            var total = 0;
            await for (final chunk in res) {
              total += chunk.length;
              if (total > 6 * 1024 * 1024) break;
              bb.add(chunk);
            }
            bytes = bb.takeBytes();
          }
        } finally {
          client.close(force: true);
        }
      }
      if (bytes != null && bytes.isNotEmpty) {
        final codec = await ui.instantiateImageCodec(
          bytes,
          targetWidth: 256,
          targetHeight: 256,
        );
        final frame = await codec.getNextFrame();
        if (mounted) {
          setState(() => _imgCache[url] = frame.image);
        } else {
          _imgCache[url] = frame.image;
        }
      }
    } catch (_) {
    } finally {
      _imgLoading.remove(url);
    }
  }

  void _ensureSliceImages() {
    for (final s in _slices) {
      final u = s['image_url']?.toString();
      if (u != null && u.isNotEmpty) {
        unawaited(_ensureImageLoaded(u));
      }
    }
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

    // Initial sequential load so we know slices before events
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
      _ensureSliceImages();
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
      if (oldTurn != newTurn) {
        _restartTurnTimer(updated);
      }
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
      _ensureSliceImages();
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
        return const Color(0xFFC56BFF);
      case 'rare':
        return _accent;
      default:
        return const Color(0xFF9CA3AF);
    }
  }

  double _segmentSweep(int index, List<Map<String, dynamic>> slices) {
    final total = slices.fold<double>(
        0, (a, s) => a + ((s['weight'] as num?)?.toDouble() ?? 10).clamp(1, 100));
    final w = ((slices[index]['weight'] as num?)?.toDouble() ?? 10).clamp(1, 100);
    return (w / total) * math.pi * 2;
  }

  double _segmentMidAngle(int index, List<Map<String, dynamic>> slices) {
    double cur = -math.pi / 2;
    for (var i = 0; i < index; i++) {
      cur += _segmentSweep(i, slices);
    }
    return cur + _segmentSweep(index, slices) / 2;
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
      // Want (-pi/2 - finalRotation) ≡ targetMid (mod 2pi)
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
      await _sb
          .from('spin_slices')
          .update({
            'is_claimed': false,
            'claimed_by': null,
            'claimed_at': null,
          })
          .eq('board_id', b['id']);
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
      final path =
          '${widget.ownerId}/${DateTime.now().millisecondsSinceEpoch}_${math.Random().nextInt(9999)}.jpg';
      await _sb.storage.from('spin-media').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      return _sb.storage.from('spin-media').getPublicUrl(path);
    } catch (e) {
      if (mounted) _toast('Image upload failed: $e');
      return null;
    }
  }

  // =========================================================================
  // SLICE EDITOR SHEET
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
                      Expanded(
                        child: Text(
                          'Optional icon/emoji shown if no picture.',
                          style: TextStyle(
                              color: _grey.withAlpha(200), fontSize: 11.5),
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
                      Text('Higher = more common',
                          style: TextStyle(
                              color: _grey.withAlpha(180), fontSize: 11)),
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

    final out = <String, dynamic>{
      if (initial?['id'] != null) 'id': initial!['id'],
      'title': title,
      'icon': icon,
      'rarity': rarity,
      'weight': weight,
      'image_url': imageUrl,
      'accent': rarity == 'legendary' || initial?['accent'] == true,
      'is_claimed': initial?['is_claimed'] == true,
      'claimed_by': initial?['claimed_by'],
      'claimed_at': initial?['claimed_at'],
    };
    return out;
  }

  // =========================================================================
  // CREATE / EDIT BOARD SHEET
  // =========================================================================
  Future<void> _openBoardEditor({
    bool editing = false,
  }) async {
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
                            selectedColor: _accent,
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
                          activeTrackColor: _accent,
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
                              selectedColor: _accent,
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
                          onSelected: (k) =>
                              set(() => tempSlices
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
                          icon: const Icon(Icons.add, size: 16, color: _accent),
                          label: const Text('Add',
                              style:
                                  TextStyle(color: _accent, fontSize: 12.5)),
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
                                            child: s['image_url'] != null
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
                                  selectedColor: _accent,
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
                          backgroundColor: _accent,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(
                          editing ? 'Save Board Changes' : 'Create Spin Board',
                          style: const TextStyle(fontWeight: FontWeight.w800),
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
        // delete removed unclaimed slices
        for (final old in _slices) {
          final oid = old['id'].toString();
          if (!keptIds.contains(oid)) {
            if (old['is_claimed'] == true) continue;
            await _sb.from('spin_slices').delete().eq('id', oid);
          }
        }
        // update or insert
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
            await _sb
                .from('spin_slices')
                .update(payload)
                .eq('id', s['id']);
          } else {
            await _sb.from('spin_slices').insert(payload);
          }
        }

        // queue update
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
            // active: keep spun status for existing users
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
        // refresh board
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
  // UI BUILD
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
                    backgroundColor: _accent, foregroundColor: Colors.black),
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
        ? turnUser == _me && status == 'active' && !_isAnimating && !_spinRequestPending
        : b['created_by'].toString() == _me && status == 'active' && !_isAnimating;
    final shape = (b['shape'] ?? 'circle').toString();

    return Stack(
      children: [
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
                  gradient: myTurn
                      ? const LinearGradient(
                          colors: [Color(0xFF1B2A3F), Color(0xFF162133)])
                      : null,
                  color: myTurn ? null : const Color(0xFF12141D),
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

        // Confetti overlay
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

        // Winner Modal overlay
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
  // CIRCLE WHEEL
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
            return Stack(
              alignment: Alignment.center,
              children: [
                // Outer glow rim
                Container(
                  width: size * 0.96,
                  height: size * 0.96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(
                      colors: [Color(0xFF1A1D24), Color(0xFF0A0A0C)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(200),
                        blurRadius: 24,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                ),
                Transform.rotate(
                  angle: _rotation,
                  child: CustomPaint(
                    size: Size.square(size * 0.9),
                    painter: _WheelPainter(
                      slices: _slices,
                      images: _imgCache,
                      rarityColor: _rarityColor,
                      claimedName: (uid) => _nameOf(uid),
                    ),
                  ),
                ),
                // Pointer with bounce
                Positioned(
                  top: 0,
                  child: AnimatedBuilder(
                    animation: _pointerCtrl,
                    builder: (_, __) {
                      final angle =
                          math.sin(_pointerCtrl.value * math.pi) * -0.45;
                      return Transform.rotate(
                        angle: angle,
                        alignment: Alignment.topCenter,
                        child: Container(
                          width: 26,
                          height: 34,
                          decoration: const BoxDecoration(
                            color: _gold,
                            borderRadius: BorderRadius.only(
                              bottomLeft: Radius.circular(14),
                              bottomRight: Radius.circular(14),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x88000000),
                                blurRadius: 8,
                                offset: Offset(0, 3),
                              )
                            ],
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.black,
                            size: 20,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                // Center SPIN / LUCKY DRAW hub
                GestureDetector(
                  onTap: myTurn ? _spinNow : null,
                  child: Container(
                    width: size * 0.23,
                    height: size * 0.23,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: myTurn
                            ? const [
                                Color(0xFF3A2B12),
                                Color(0xFF14100A),
                              ]
                            : const [
                                Color(0xFF22252E),
                                Color(0xFF0E0F13),
                              ],
                      ),
                      border: Border.all(
                        color: myTurn ? _gold : const Color(0xFF3A3F4B),
                        width: 2.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: myTurn
                              ? _gold.withAlpha(120)
                              : Colors.black.withAlpha(180),
                          blurRadius: 16,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.casino_rounded,
                          color: myTurn ? _gold : _grey,
                          size: size * 0.075,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isAnimating
                              ? '...'
                              : (myTurn
                                  ? (isLive ? 'SPIN' : 'DRAW')
                                  : (status == 'draft'
                                      ? 'READY'
                                      : 'WAIT')),
                          style: TextStyle(
                            color: myTurn ? _gold : _grey,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // =========================================================================
  // SQUARE / RECTANGLE CODM GRID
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

    // Square with <=8 slices: CODM 3x3 ring with center SPIN cell
    final useCenterRing = !isWide && _slices.length <= 8;

    if (useCenterRing) {
      final ringPositions = <int, int>{
        0: 0, // top-left
        1: 1, // top-center
        2: 2, // top-right
        3: 5, // mid-right
        4: 8, // bottom-right
        5: 7, // bottom-center
        6: 6, // bottom-left
        7: 3, // mid-left
      };
      return Center(
        child: AspectRatio(
          aspectRatio: 1,
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 7,
              mainAxisSpacing: 7,
            ),
            itemCount: 9,
            itemBuilder: (_, cell) {
              if (cell == 4) {
                return _centerDrawTile(myTurn, status, isLive);
              }
              int? sliceIndex;
              ringPositions.forEach((k, v) {
                if (v == cell && k < _slices.length) sliceIndex = k;
              });
              if (sliceIndex == null) {
                return Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E1014),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1B1E26)),
                  ),
                );
              }
              return _gridTile(sliceIndex!);
            },
          ),
        ),
      );
    }

    // 3x4 grid + bottom golden Draw button
    return Column(
      children: [
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.symmetric(vertical: 4),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 7,
              mainAxisSpacing: 7,
              childAspectRatio: 0.92,
            ),
            itemCount: _slices.length,
            itemBuilder: (_, i) => _gridTile(i),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _centerDrawTile(myTurn, status, isLive, wide: true),
        ),
      ],
    );
  }

  Widget _centerDrawTile(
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
                ? const [Color(0xFF3B2B10), Color(0xFF120E08)]
                : const [Color(0xFF1B1E26), Color(0xFF0C0D10)],
          ),
          border: Border.all(
            color: myTurn ? _gold : const Color(0xFF2A2F3B),
            width: 1.5,
          ),
          boxShadow: myTurn
              ? [
                  BoxShadow(
                    color: _gold.withAlpha(90),
                    blurRadius: 14,
                    spreadRadius: 1,
                  )
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.casino_rounded,
                color: myTurn ? _gold : _grey, size: wide ? 20 : 22),
            const SizedBox(height: 2),
            Text(
              _isAnimating
                  ? '...'
                  : (myTurn
                      ? (isLive ? 'SPIN' : 'DRAW')
                      : (status == 'draft' ? 'READY' : 'WAIT')),
              style: TextStyle(
                color: myTurn ? _gold : _grey,
                fontSize: wide ? 11 : 9,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
              ),
            ),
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
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: claimed
              ? const Color(0xFF0D0F14)
              : (active
                  ? color.withAlpha(65)
                  : const Color(0xFF12151C)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? _gold : color.withAlpha(claimed ? 45 : 150),
            width: active ? 2 : 1.1,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: _gold.withAlpha(120),
                    blurRadius: 10,
                    spreadRadius: 1,
                  )
                ]
              : null,
        ),
        child: Stack(
          children: [
            Column(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withAlpha(35),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    rar.toUpperCase(),
                    style: TextStyle(
                      color: color,
                      fontSize: 7.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: imageUrl != null && imageUrl.isNotEmpty
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: VMediaImage(
                              imageUrl,
                              width: 56,
                              height: 56,
                              fit: BoxFit.contain,
                              backgroundColor: Colors.transparent,
                            ),
                          )
                        : Text(
                            (s['icon'] ?? '🎁').toString(),
                            style: const TextStyle(fontSize: 24),
                          ),
                  ),
                ),
                Text(
                  (s['title'] ?? '').toString(),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: claimed ? _grey : Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
              ],
            ),
            if (claimed)
              Positioned.fill(
                child: Center(
                  child: Transform.rotate(
                    angle: -0.22,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xDD000000),
                        border: Border.all(color: _red, width: 1.4),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'CLAIMED',
                            style: TextStyle(
                              color: _red,
                              fontSize: 8,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                          if (claimedBy != null)
                            Text(
                              _nameOf(claimedBy),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 7,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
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
  // WINNER MODAL OVERLAY
  // =========================================================================
  Widget _winnerModalOverlay(Map<String, dynamic> ev) {
    final sid = ev['slice_id']?.toString();
    final slice = _slices.where((s) => s['id'].toString() == sid).toList();
    final title =
        slice.isNotEmpty ? (slice.first['title'] ?? 'Prize').toString() : 'Prize';
    final rar =
        slice.isNotEmpty ? (slice.first['rarity'] ?? 'common').toString() : 'common';
    final imageUrl = slice.isNotEmpty
        ? slice.first['image_url']?.toString()
        : null;
    final icon = slice.isNotEmpty
        ? (slice.first['icon'] ?? '🏆').toString()
        : '🏆';
    final spinnerId = ev['spinner_id']?.toString();
    final spinnerName = _nameOf(spinnerId);
    final color = _rarityColor(rar);

    return Positioned.fill(
      child: Container(
        color: Colors.black.withAlpha(205),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(22),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF111319),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: color.withAlpha(190), width: 1.6),
            boxShadow: [
              BoxShadow(
                color: color.withAlpha(80),
                blurRadius: 24,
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
                  border: Border.all(color: color.withAlpha(140)),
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
              if (imageUrl != null && imageUrl.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: VMediaImage(
                    imageUrl,
                    width: 110,
                    height: 110,
                    fit: BoxFit.contain,
                    backgroundColor: Colors.transparent,
                  ),
                )
              else
                Text(icon, style: const TextStyle(fontSize: 56)),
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
                    backgroundColor: Colors.white,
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
                        fontWeight: FontWeight.w800, letterSpacing: 0.5),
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
// WHEEL PAINTER (IMAGES + CLAIMED STAMPS + RARITY)
// ============================================================================
class _WheelPainter extends CustomPainter {
  _WheelPainter({
    required this.slices,
    required this.images,
    required this.rarityColor,
    required this.claimedName,
  });

  final List<Map<String, dynamic>> slices;
  final Map<String, ui.Image> images;
  final Color Function(String) rarityColor;
  final String Function(String?) claimedName;

  @override
  void paint(Canvas canvas, Size size) {
    final count = slices.length;
    if (count == 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final weights = [
      for (final s in slices)
        ((s['weight'] as num?)?.toDouble() ?? 10).clamp(1, 100)
    ];
    final totalW = weights.fold<double>(0, (a, b) => a + b);

    var cursor = -math.pi / 2;

    for (var i = 0; i < count; i++) {
      final s = slices[i];
      final sweep = (weights[i] / totalW) * math.pi * 2;
      final start = cursor;
      final end = cursor + sweep;
      final mid = start + sweep / 2;
      final rar = (s['rarity'] ?? 'common').toString();
      final base = rarityColor(rar);
      final claimed = s['is_claimed'] == true;
      final accent = s['accent'] == true || rar == 'legendary';

      // Fill slice
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(rect, start, sweep, false)
        ..close();

      final fill = Paint()
        ..style = PaintingStyle.fill
        ..color = claimed
            ? const Color(0xFF13151A)
            : (accent
                ? base.withAlpha(i.isEven ? 95 : 60)
                : (i.isEven
                    ? const Color(0xFF17191F)
                    : const Color(0xFF111318)));
      canvas.drawPath(path, fill);

      // Hairline border
      final border = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..color = base.withAlpha(claimed ? 40 : 150);
      canvas.drawPath(path, border);

      // Accent outer rim
      if (accent && !claimed) {
        final arcPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = base.withAlpha(190);
        canvas.drawArc(rect.deflate(3), start + 0.015, sweep - 0.03, false,
            arcPaint);
      }

      // Slice content (image/icon + label) drawn radially
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(mid);
      final flip = math.cos(mid) < 0;
      if (flip) canvas.rotate(math.pi);

      final dir = flip ? -1.0 : 1.0;

      // Image if available
      final imgUrl = s['image_url']?.toString();
      final uiImg = (imgUrl != null && imgUrl.isNotEmpty)
          ? images[imgUrl]
          : null;
      final imgSize = math.min(radius * 0.27, 44.0);

      if (uiImg != null && !claimed) {
        final dst = Rect.fromCenter(
          center: Offset(dir * radius * 0.56, 0),
          width: imgSize,
          height: imgSize,
        );
        final src = Rect.fromLTWH(
          0,
          0,
          uiImg.width.toDouble(),
          uiImg.height.toDouble(),
        );
        canvas.save();
        final clipRRect = RRect.fromRectAndRadius(
          dst,
          Radius.circular(imgSize * 0.18),
        );
        canvas.clipRRect(clipRRect);
        canvas.drawImageRect(
          uiImg,
          src,
          dst,
          Paint()..filterQuality = FilterQuality.medium,
        );
        canvas.restore();
        // Subtle border around image
        canvas.drawRRect(
          RRect.fromRectAndRadius(dst, Radius.circular(imgSize * 0.18)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = base.withAlpha(170),
        );
      } else if (claimed) {
        // claimed stamp
        final tp = TextPainter(
          text: TextSpan(
            text: 'CLAIMED',
            style: const TextStyle(
              color: Color(0xFFF43F5E),
              fontSize: 9,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        canvas.save();
        canvas.translate(dir * radius * 0.54, 0);
        canvas.rotate(-0.18 * dir);
        final box = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: tp.width + 10,
            height: tp.height + 6,
          ),
          const Radius.circular(3),
        );
        canvas.drawRRect(box, Paint()..color = const Color(0xCC000000));
        canvas.drawRRect(
          box,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0xFFF43F5E),
        );
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
      } else {
        // icon fallback
        final icon = (s['icon'] ?? '🎁').toString();
        final ip = TextPainter(
          text: TextSpan(
            text: icon,
            style: TextStyle(fontSize: math.min(radius * 0.16, 24)),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        ip.paint(
          canvas,
          Offset(dir * radius * 0.56 - ip.width / 2, -ip.height / 2),
        );
      }

      // Label
      final label = (s['title'] ?? '').toString().trim();
      final labelPainter = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: claimed ? Colors.white38 : Colors.white,
            fontSize: count > 8 ? 8.5 : 10.0,
            fontWeight: FontWeight.w700,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: math.min(radius * 0.42, 82));

      final labelY = radius * 0.78;
      labelPainter.paint(
        canvas,
        Offset(dir * labelY - labelPainter.width / 2, -labelPainter.height - 2),
      );

      // Claimed winner tiny name
      if (claimed) {
        final uid = s['claimed_by']?.toString();
        final wn = claimedName(uid);
        final wp = TextPainter(
          text: TextSpan(
            text: wn,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 7.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 60);
        wp.paint(
          canvas,
          Offset(dir * radius * 0.52 - wp.width / 2, radius * 0.10),
        );
      }

      canvas.restore();

      cursor = end;
    }

    // Metallic outer rim
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = const Color(0xFF23262F),
    );
    canvas.drawCircle(
      center,
      radius - 2.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x55FFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant _WheelPainter old) => true;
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
      const Color(0xFFFFFFFF),
      const Color(0xFFE0A24A),
      const Color(0xFFC56BFF),
      const Color(0xFF8AB4F8),
      const Color(0xFF3DDC84),
      const Color(0xFFF43F5E),
    ];
    final cx = size.width / 2;
    final cy = size.height * 0.42;

    for (var i = 0; i < 85; i++) {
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
      final rot = rng.nextDouble() * math.pi * 2 + t * 8 * (rng.nextBool() ? 1 : -1);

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