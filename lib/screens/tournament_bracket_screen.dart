import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'tournament_create_sheet.dart';

const _bg = Color(0xFF000000);
const _card = Color(0xFF121212);
const _cardBorder = Color(0xFF1F1F1F);
const _line = Color(0xFF3A3A3A);
const _muted = Color(0xFF8A8A8A);
const _pillActive = Color(0xFF8AB4F8);

class TournamentBracketScreen extends StatefulWidget {
  const TournamentBracketScreen({
    super.key,
    required this.ownerType,
    required this.ownerId,
    this.tournamentId,
  });

  final String ownerType; // 'community' or 'group'
  final String ownerId;
  final String? tournamentId;

  @override
  State<TournamentBracketScreen> createState() =>
      _TournamentBracketScreenState();
}

class _TournamentBracketScreenState extends State<TournamentBracketScreen> {
  final _sb = Supabase.instance.client;
  final _scroll = ScrollController();

  bool _loading = true;
  String? _tid;
  Map<String, dynamic>? _tournament;
  List<Map<String, dynamic>> _matches = [];
  StreamSubscription<dynamic>? _sub;

  static const _roundMeta = {
    'R16': 'Round of 16',
    'QF': 'Quarter-finals',
    'SF': 'Semi-finals',
    'F': 'Final',
  };

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    setState(() => _loading = true);
    try {
      String? tid = widget.tournamentId;
      if (tid == null || tid.isEmpty) {
        final col =
            widget.ownerType == 'community' ? 'community_id' : 'group_id';
        final row = await _sb
            .from('tournaments')
            .select()
            .eq(col, widget.ownerId)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
        if (row == null) {
          if (mounted) {
            setState(() {
              _tid = null;
              _tournament = null;
              _matches = [];
              _loading = false;
            });
          }
          return;
        }
        _tournament = Map<String, dynamic>.from(row as Map);
        tid = row['id'].toString();
      } else {
        final row = await _sb
            .from('tournaments')
            .select()
            .eq('id', tid)
            .maybeSingle();
        if (row != null) {
          _tournament = Map<String, dynamic>.from(row as Map);
        }
      }

      _tid = tid;
      await _loadMatches(tid!);

      await _sub?.cancel();
      _sub = _sb
          .from('tournament_matches')
          .stream(primaryKey: ['id'])
          .eq('tournament_id', tid)
          .listen((rows) {
        final list = [
          for (final r in rows) Map<String, dynamic>.from(r as Map)
        ];
        list.sort((a, b) {
          final ri = (a['round_index'] as num? ?? 0)
              .compareTo(b['round_index'] as num? ?? 0);
          if (ri != 0) return ri;
          return (a['sort_order'] as num? ?? 0)
              .compareTo(b['sort_order'] as num? ?? 0);
        });
        if (!mounted) return;
        setState(() => _matches = list);
      }, onError: (_) {});
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMatches(String tid) async {
    final rows = await _sb
        .from('tournament_matches')
        .select()
        .eq('tournament_id', tid)
        .order('round_index')
        .order('sort_order');
    final list = [for (final r in rows) Map<String, dynamic>.from(r as Map)];
    list.sort((a, b) {
      final ri =
          (a['round_index'] as num? ?? 0).compareTo(b['round_index'] as num? ?? 0);
      if (ri != 0) return ri;
      return (a['sort_order'] as num? ?? 0)
          .compareTo(b['sort_order'] as num? ?? 0);
    });
    if (!mounted) return;
    setState(() {
      _matches = list;
      _loading = false;
    });
  }

  Future<void> _createNew() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => TournamentCreateSheet(
        ownerType: widget.ownerType,
        ownerId: widget.ownerId,
      ),
    );
    if (!mounted) return;
    if (id != null && id.isNotEmpty) {
      _tid = id;
      await _boot();
    }
  }

  List<String> get _roundKeys {
    final keys = <String>{for (final m in _matches) m['round_key'].toString()};
    const order = ['R16', 'QF', 'SF', 'F'];
    return [for (final k in order) if (keys.contains(k)) k];
  }

  void _jumpToRound(int index) {
    if (!_scroll.hasClients) return;
    const colW = 230.0;
    final target = (index * colW).clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  Future<void> _share() async {
    final link =
        'v://tournament/${_tid ?? ''}?type=${widget.ownerType}&id=${widget.ownerId}';
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Tournament link copied'),
        backgroundColor: Color(0xFF1A1A1A),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keys = _roundKeys;
    final title = (_tournament?['title'] ?? 'Tournament Table').toString();

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          title,
          style: const TextStyle(color: Colors.white, fontSize: 17),
        ),
        actions: [
          IconButton(
            onPressed: _createNew,
            icon: const Icon(Icons.add_circle_outline, color: Colors.white),
            tooltip: 'New tournament',
          ),
          if (_tid != null)
            IconButton(
              onPressed: _share,
              icon: const Icon(Icons.share_outlined, color: Colors.white),
            ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : keys.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'No tournament table yet.',
                        style: TextStyle(color: _muted, fontSize: 14),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _pillActive,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: _createNew,
                        icon: const Icon(Icons.add),
                        label: const Text('Create Tournament'),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 40,
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        scrollDirection: Axis.horizontal,
                        itemCount: keys.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final k = keys[i];
                          final label = _roundMeta[k] ?? k;
                          return GestureDetector(
                            onTap: () => _jumpToRound(i),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: _pillActive,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                label,
                                style: const TextStyle(
                                  color: Colors.black,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scroll,
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(14, 8, 28, 24),
                        child: _bracketTree(keys),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _bracketTree(List<String> keys) {
    const colWidth = 214.0;
    const connWidth = 28.0;
    const topHeader = 34.0;
    const totalHeight = 860.0;

    final firstCount = _matches
        .where((m) => m['round_key'].toString() == keys.first)
        .length
        .clamp(1, 8);
    final baseSlotHeight = totalHeight / firstCount;

    final children = <Widget>[];
    for (var i = 0; i < keys.length; i++) {
      final key = keys[i];
      final list = _matches
          .where((m) => m['round_key'].toString() == key)
          .toList()
        ..sort((a, b) => (a['sort_order'] as num? ?? 0)
            .compareTo(b['sort_order'] as num? ?? 0));

      final slotHeight =
          baseSlotHeight * (firstCount / list.length.clamp(1, 8));

      children.add(
        SizedBox(
          width: colWidth,
          child: Column(
            children: [
              SizedBox(
                height: topHeader,
                child: Center(
                  child: Text(
                    _roundMeta[key] ?? key,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                ),
              ),
              SizedBox(
                height: totalHeight,
                child: Column(
                  children: [
                    for (final m in list)
                      SizedBox(
                        height: slotHeight,
                        child: Center(child: _matchCard(m)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

      if (i < keys.length - 1) {
        final nextList = _matches
            .where((m) => m['round_key'].toString() == keys[i + 1])
            .toList();
        final nextCount = nextList.length.clamp(1, 8);
        final nextSlotHeight = baseSlotHeight * (firstCount / nextCount);

        children.add(
          SizedBox(
            width: connWidth,
            child: Column(
              children: [
                const SizedBox(height: topHeader),
                SizedBox(
                  height: totalHeight,
                  child: CustomPaint(
                    painter: _ElbowPainter(
                      parentCount: nextCount,
                      slotHeight: nextSlotHeight,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  Widget _matchCard(Map<String, dynamic> m) {
    final code = (m['match_code'] ?? '').toString();
    final a = (m['slot_a'] ?? '').toString();
    final b = (m['slot_b'] ?? '').toString();
    final status = (m['status'] ?? 'Upcoming').toString();

    return Container(
      width: 190,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                code,
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1B1B),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  status == 'upcoming'
                      ? 'Upcoming'
                      : status[0].toUpperCase() + status.substring(1),
                  style: const TextStyle(color: Colors.white70, fontSize: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            a,
            style: const TextStyle(color: Colors.white, fontSize: 13.5),
          ),
          const SizedBox(height: 5),
          Text(
            b,
            style: const TextStyle(color: Colors.white, fontSize: 13.5),
          ),
        ],
      ),
    );
  }
}

class _ElbowPainter extends CustomPainter {
  _ElbowPainter({required this.parentCount, required this.slotHeight});

  final int parentCount;
  final double slotHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final totalH = size.height;
    final childCount = parentCount * 2;
    final childSlot = totalH / childCount;
    final midX = size.width / 2;

    for (var i = 0; i < parentCount; i++) {
      final c1Y = childSlot * (i * 2) + childSlot / 2;
      final c2Y = childSlot * (i * 2 + 1) + childSlot / 2;
      final pY = (c1Y + c2Y) / 2;

      canvas.drawLine(Offset(midX, c1Y), Offset(midX, c2Y), paint);
      canvas.drawLine(Offset(0, c1Y), Offset(midX, c1Y), paint);
      canvas.drawLine(Offset(0, c2Y), Offset(midX, c2Y), paint);
      canvas.drawLine(Offset(midX, pY), Offset(size.width, pY), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ElbowPainter oldDelegate) {
    return oldDelegate.parentCount != parentCount ||
        oldDelegate.slotHeight != slotHeight;
  }
}