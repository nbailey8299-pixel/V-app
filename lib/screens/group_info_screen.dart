import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_screen.dart' show ChatAvatar;

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1E1E1E);
const _blue = Color(0xFF4F8FE8);
const _redSoft = Color(0xFFFF6B6B);

/// Group info: the member list, and for admins the controls:
/// - lock the group (only admins and chosen members can talk)
/// - mute a member (they can read but not send)
/// - allow a member to talk while the group is locked
class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  final _sb = Supabase.instance.client;

  Map<String, dynamic>? _state;
  List<Map<String, dynamic>> _members = [];
  bool _loading = true;
  String? _error;

  String get _me => _sb.auth.currentUser?.id ?? '';
  bool get _isAdmin => _state?['my_role'] == 'admin';
  bool get _locked => _state?['locked'] == true;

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
    try {
      final s = await _sb
          .rpc('group_state', params: {'p_cid': widget.conversationId});
      final m = await _sb
          .rpc('group_members', params: {'p_cid': widget.conversationId});

      final stateList = s as List;
      if (!mounted) return;

      setState(() {
        _state = stateList.isEmpty
            ? null
            : Map<String, dynamic>.from(stateList.first as Map);
        _members = [
          for (final r in (m as List)) Map<String, dynamic>.from(r as Map),
        ];
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _call(String fn, Map<String, dynamic> params) async {
    try {
      await _sb.rpc(fn, params: params);
      await _load();
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Something went wrong. Try again.');
    }
  }

  String _status(Map<String, dynamic> m) {
    if (m['role'] == 'admin') return 'Admin';
    if (m['muted'] == true) return 'Muted';
    if (m['can_speak'] == true) return 'Can talk when locked';
    return 'Member';
  }

  Widget _memberRow(Map<String, dynamic> m) {
    final id = m['user_id'].toString();
    final name =
        (m['display_name'] ?? m['username'] ?? 'V user').toString();
    final muted = m['muted'] == true;
    final admin = m['role'] == 'admin';
    final canSpeak = m['can_speak'] == true;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          ChatAvatar(url: m['avatar_url']?.toString(), size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  id == _me ? '$name (You)' : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _status(m),
                  style: TextStyle(
                    color: muted
                        ? _redSoft
                        : (admin || canSpeak)
                            ? _blue
                            : _grey,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (_isAdmin && !admin)
            PopupMenuButton<String>(
              color: const Color(0xFF1A1A1A),
              icon: const Icon(Icons.more_vert, color: Colors.white, size: 20),
              onSelected: (v) {
                if (v == 'mute') {
                  _call('group_set_muted', {
                    'p_cid': widget.conversationId,
                    'p_user': id,
                    'p_muted': !muted,
                  });
                } else if (v == 'speak') {
                  _call('group_set_can_speak', {
                    'p_cid': widget.conversationId,
                    'p_user': id,
                    'p_can': !canSpeak,
                  });
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'mute',
                  child: Text(
                    muted ? 'Unmute' : 'Mute',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                PopupMenuItem(
                  value: 'speak',
                  child: Text(
                    canSpeak
                        ? 'Remove permission to talk'
                        : 'Allow to talk when locked',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = (_state?['name'] ?? 'Group').toString();
    final count = int.tryParse('${_state?['member_count']}') ?? _members.length;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Group info',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      'Could not load the group.\n\n$_error',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _grey, fontSize: 12),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 30),
                  children: [
                    const SizedBox(height: 10),
                    Center(
                      child: Container(
                        width: 78,
                        height: 78,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF1C1C1C),
                        ),
                        child: const Icon(
                          Icons.groups_rounded,
                          color: _grey,
                          size: 38,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Text(
                        name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Center(
                      child: Text(
                        '$count ${count == 1 ? 'member' : 'members'}',
                        style: const TextStyle(color: _grey, fontSize: 13),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(height: 1, color: _line),
                    if (_isAdmin)
                      SwitchListTile(
                        value: _locked,
                        activeColor: Colors.white,
                        activeTrackColor: _blue,
                        inactiveTrackColor: const Color(0xFF2A2A2A),
                        title: const Text(
                          'Lock group',
                          style: TextStyle(color: Colors.white, fontSize: 15),
                        ),
                        subtitle: const Padding(
                          padding: EdgeInsets.only(top: 3),
                          child: Text(
                            'Only admins and the members you allow below '
                            'can send messages. Everyone else can read.',
                            style: TextStyle(
                              color: _grey,
                              fontSize: 12,
                              height: 1.3,
                            ),
                          ),
                        ),
                        onChanged: (v) => _call('group_set_locked', {
                          'p_cid': widget.conversationId,
                          'p_locked': v,
                        }),
                      )
                    else if (_locked)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
                        child: Row(
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 16,
                              color: _grey,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'This group is locked. Only admins and chosen '
                                'members can send messages.',
                                style: TextStyle(
                                  color: _grey,
                                  fontSize: 12.5,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Container(height: 1, color: _line),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 18, 16, 6),
                      child: Text(
                        'MEMBERS',
                        style: TextStyle(
                          color: _grey,
                          fontSize: 12,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    for (final m in _members) _memberRow(m),
                  ],
                ),
    );
  }
}
