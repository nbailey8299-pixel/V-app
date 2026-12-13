import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'community_screen.dart';
import 'community_widgets.dart';

const _grey = Color(0xFF8A8A8A);
const _card = Color(0xFF111418);
const _line = Color(0xFF242A30);

/// Drop this into the "Community" tab of Comms.
class CommunityTab extends StatefulWidget {
  const CommunityTab({super.key});

  @override
  State<CommunityTab> createState() => _CommunityTabState();
}

class _CommunityTabState extends State<CommunityTab> {
  final _sb = Supabase.instance.client;

  bool _loading = true;
  List<Map<String, dynamic>> _mine = [];
  List<Map<String, dynamic>> _discover = [];

  @override
  void initState() {
    super.initState();
    _load();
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

  Future<void> _load() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final mem = await _sb
          .from('community_members')
          .select('community_id')
          .eq('user_id', uid)
          .eq('status', 'active');
      final ids = {for (final r in mem) r['community_id'].toString()};

      final all = await _sb
          .from('community_overview')
          .select('id, name, avatar_url, is_verified, member_count')
          .order('member_count', ascending: false)
          .limit(60);

      final list = [for (final r in all) Map<String, dynamic>.from(r as Map)];
      if (!mounted) return;
      setState(() {
        _mine = list.where((c) => ids.contains(c['id'].toString())).toList();
        _discover =
            list.where((c) => !ids.contains(c['id'].toString())).toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Could not load communities: $e'),
          backgroundColor: const Color(0xFF1A1A1A),
          duration: const Duration(seconds: 10),
        ));
      }
    }
  }

  Future<void> _open(String id) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CommunityScreen(communityId: id),
    ));
    if (mounted) _load();
  }

  Future<void> _join(Map<String, dynamic> c) async {
    try {
      await _sb.rpc('join_community', params: {'cid': c['id']});
      _open(c['id'].toString());
    } catch (e) {
      _toast(e.toString().contains('removed')
          ? 'You can\'t join this community.'
          : 'Could not join. Try again.');
    }
  }

  Future<void> _create() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: const Text('New community',
            style: TextStyle(color: Colors.white, fontSize: 18)),
        content: TextField(
          controller: ctrl,
          maxLength: 40,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Community name',
            hintStyle: TextStyle(color: _grey),
            counterStyle: TextStyle(color: _grey),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Create', style: TextStyle(color: kCommAccent)),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty) return;

    try {
      final id = await _sb.rpc('create_community', params: {'p_name': name});
      if (mounted) _open(id.toString());
    } catch (_) {
      _toast('Could not create community.');
    }
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
        child: Text(t,
            style: const TextStyle(
                color: _grey,
                fontSize: 13.5,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w600)),
      );

  Widget _pill(String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF1C2127),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _line),
        ),
        child: Text(label,
            style: const TextStyle(color: Colors.white, fontSize: 14.5)),
      );

  Widget _tile(Map<String, dynamic> c, {required bool joined}) {
    final count = (c['member_count'] ?? 0) as int;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: _card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: _line),
        ),
        child: InkWell(
          onTap: () => joined ? _open(c['id'].toString()) : _join(c),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              CommunityAvatar(url: c['avatar_url']?.toString(), size: 58),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text(c['name'].toString(),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w600)),
                      ),
                      if (c['is_verified'] == true) ...[
                        const SizedBox(width: 6),
                        const VerifiedBadge(size: 17),
                      ],
                    ]),
                    const SizedBox(height: 2),
                    Text(count == 1 ? '1 member' : '$count members',
                        style: const TextStyle(color: _grey, fontSize: 14)),
                  ],
                ),
              ),
              _pill(joined ? 'Enter' : 'Join'),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 90),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onTap: _create,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: kCommAccentSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.add, color: kCommAccent, size: 20),
                    SizedBox(width: 6),
                    Text('Create community',
                        style: TextStyle(
                            color: kCommAccent, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ),
          ),
          if (_mine.isNotEmpty) _label('YOUR COMMUNITIES'),
          for (final c in _mine) _tile(c, joined: true),
          if (_discover.isNotEmpty) _label('DISCOVER'),
          for (final c in _discover) _tile(c, joined: false),
          if (_mine.isEmpty && _discover.isEmpty)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(
                child: Text('No communities yet.',
                    style: TextStyle(color: _grey)),
              ),
            ),
        ],
      ),
    );
  }
}
