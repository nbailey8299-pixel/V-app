import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'profile_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);

const _showSuggestions = false;

class _Game {
  _Game(this.name, this.players);
  final String name;
  final int players;
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _sb = Supabase.instance.client;
  final _q = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;

  bool _homeLoading = true;
  List<Map<String, dynamic>> _suggested = [];
  List<_Game> _popular = [];
  List<String> _trending = [];

  bool _loading = false;
  List<Map<String, dynamic>> _people = [];
  List<String> _gamesFound = [];
  String? _exploring;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (mounted) setState(() {});
    });
    _loadHome();
    final init = widget.initialQuery?.trim();
    if (init != null && init.isNotEmpty) {
      _q.text = init;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run(init);
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ));
  }

  String _clean(String s) => s.trim().replaceAll(RegExp(r'[%,()*\\]'), '');

  Future<void> _loadHome() async {
    try {
      final me = _sb.auth.currentUser?.id;
      final people = await _sb
          .from('profiles')
          .select(
              'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until, game_tags')
          .limit(300);
      final all = List<Map<String, dynamic>>.from(people)
          .where((p) =>
              p['id'] != me && (p['username'] ?? '').toString().isNotEmpty)
          .toList();

      final counts = <String, int>{};
      for (final p in all) {
        for (final t in (p['game_tags'] as List? ?? const [])) {
          counts[t.toString()] = (counts[t.toString()] ?? 0) + 1;
        }
      }

      final verified = all.where((p) => p['is_verified'] == true).toList();
      final suggested = (verified.isNotEmpty ? verified : all).take(5).toList();

      final games = await _sb.from('games').select('name').order('name');
      final names = {
        for (final g in games) g['name'].toString(),
        ...counts.keys,
      };
      final popular = [for (final n in names) _Game(n, counts[n] ?? 0)];
      popular.sort((a, b) {
        final byPlayers = b.players.compareTo(a.players);
        return byPlayers != 0 ? byPlayers : a.name.compareTo(b.name);
      });

      final trending = counts.keys.toList()
        ..sort((a, b) => counts[b]!.compareTo(counts[a]!));

      if (!mounted) return;
      setState(() {
        _suggested = suggested;
        _popular = popular.take(6).toList();
        _trending = (trending.isNotEmpty
                ? trending
                : [for (final g in popular) g.name])
            .take(8)
            .toList();
        _homeLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _homeLoading = false);
    }
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    setState(() => _exploring = null);
    _debounce = Timer(const Duration(milliseconds: 300), () => _run(v));
  }

  Future<void> _run(String raw) async {
    final rawClean = _clean(raw);
    final q = rawClean.startsWith('#')
        ? rawClean.substring(1).trim()
        : rawClean;
    if (q.isEmpty) {
      if (mounted) {
        setState(() {
          _people = [];
          _gamesFound = [];
          _loading = false;
        });
      }
      return;
    }
    setState(() => _loading = true);
    try {
      final people = await _sb
          .from('profiles')
          .select(
              'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until, game_tags')
          .or('username.ilike.%$q%,display_name.ilike.%$q%,game_tags.cs.{${q.replaceAll('{', '').replaceAll('}', '')}}')
          .limit(20);
      final games =
          await _sb.from('games').select('name').ilike('name', '%$q%').limit(6);
      if (!mounted || q != _clean(_q.text).replaceAll('#', '')) return;
      setState(() {
        _people = List<Map<String, dynamic>>.from(people);
        _gamesFound = [for (final g in games) g['name'].toString()];
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        _toast('Search failed. Try again.');
      }
    }
  }

  Future<void> _explore(String game) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _exploring = game;
      _loading = true;
      _people = [];
    });
    try {
      final people = await _sb
          .from('profiles')
          .select(
              'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
          .contains('game_tags', [game])
          .limit(40);
      if (!mounted) return;
      setState(() {
        _people = List<Map<String, dynamic>>.from(people);
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        _toast('Could not load players.');
      }
    }
  }

  void _openProfile(String id) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ProfileScreen(userId: id),
    ));
  }

  Widget _avatar(String? url, double size) {
    final has = url != null && url.isNotEmpty;
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: const Color(0xFF1C1C1C),
        child: has
            ? Image.network(url,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) =>
                    Icon(Icons.person, color: _grey, size: size * 0.55))
            : Icon(Icons.person, color: _grey, size: size * 0.55),
      ),
    );
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 8),
        child: Text(t,
            style: const TextStyle(
                color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600)),
      );

  Widget _pill(String label, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF1C1C1C),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Text(label,
              style: const TextStyle(
                  color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500)),
        ),
      );

  Widget _personTile(Map<String, dynamic> p, {String? trailing}) {
    final name = (p['display_name'] ?? p['username'] ?? 'V user').toString();
    final username = (p['username'] ?? '').toString();
    final badge = verifiedBadgeFor(p, size: 16);
    return InkWell(
      onTap: () => _openProfile(p['id'].toString()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          _avatar(p['avatar_url']?.toString(), 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w600)),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 5),
                    badge,
                  ],
                ]),
                if (username.isNotEmpty)
                  Text('@$username',
                      style: const TextStyle(color: _grey, fontSize: 14)),
              ],
            ),
          ),
          if (trailing != null)
            _pill(trailing, () => _toast('Connect is coming soon')),
        ]),
      ),
    );
  }

  Widget _gameTile(String name, int? players) {
    return InkWell(
      onTap: () => _explore(name),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: _dark,
              borderRadius: BorderRadius.circular(14),
            ),
            child:
                const Icon(Icons.sports_esports, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w600)),
                if (players != null)
                  Text(players == 1 ? '1 player' : '$players players',
                      style: const TextStyle(color: _grey, fontSize: 14)),
              ],
            ),
          ),
          _pill('Explore', () => _explore(name)),
        ]),
      ),
    );
  }

  Widget _empty(String msg) => Padding(
        padding: const EdgeInsets.all(40),
        child: Center(
          child: Text(msg,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _grey)),
        ),
      );

  Widget _spinner() => const Padding(
        padding: EdgeInsets.all(40),
        child: Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
      );

  List<Widget> _content() {
    if (_exploring != null) {
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 16, 0),
          child: Row(children: [
            IconButton(
              onPressed: () => setState(() => _exploring = null),
              icon: const Icon(Icons.arrow_back_ios_new,
                  color: Colors.white, size: 20),
            ),
            Expanded(
              child: Text('Players of $_exploring',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
        if (_loading)
          _spinner()
        else if (_people.isEmpty)
          _empty('No one has picked this game yet.')
        else
          for (final p in _people) _personTile(p),
      ];
    }

    if (_clean(_q.text).isNotEmpty) {
      if (_loading && _people.isEmpty && _gamesFound.isEmpty) {
        return [_spinner()];
      }
      if (_people.isEmpty && _gamesFound.isEmpty) {
        return [_empty('No results for "${_q.text.trim()}".')];
      }
      return [
        if (_people.isNotEmpty) _title('People'),
        for (final p in _people) _personTile(p),
        if (_gamesFound.isNotEmpty) _title('Games'),
        for (final g in _gamesFound) _gameTile(g, null),
      ];
    }

    if (!_showSuggestions || !_focus.hasFocus) return [];

    if (_homeLoading) return [_spinner()];
    return [
      if (_suggested.isNotEmpty) _title('Suggested Accounts'),
      for (final p in _suggested) _personTile(p, trailing: 'Connect'),
      if (_popular.isNotEmpty) _title('Popular Games'),
      for (final g in _popular) _gameTile(g.name, g.players),
      if (_trending.isNotEmpty) _title('Trending Searches'),
      if (_trending.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 10, runSpacing: 10, children: [
            for (final t in _trending)
              GestureDetector(
                onTap: () {
                  _q.text = t;
                  _q.selection = TextSelection.collapsed(offset: t.length);
                  _onChanged(t);
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1C1C),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(t,
                      style: const TextStyle(color: Colors.white, fontSize: 15)),
                ),
              ),
          ]),
        ),
      if (_suggested.isEmpty && _popular.isEmpty && _trending.isEmpty)
        _empty('Nothing to show yet.'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black,
      child: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: _dark,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Row(children: [
                const Icon(Icons.search, color: _grey, size: 26),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _q,
                    focusNode: _focus,
                    onChanged: _onChanged,
                    cursorColor: Colors.white,
                    style: const TextStyle(color: Colors.white, fontSize: 17),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Search on V...',
                      hintStyle: TextStyle(color: _grey, fontSize: 17),
                    ),
                  ),
                ),
                if (_q.text.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      _q.clear();
                      _onChanged('');
                    },
                    child: const Icon(Icons.close, color: _grey, size: 22),
                  ),
              ]),
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => FocusScope.of(context).unfocus(),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 30),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: _content(),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}