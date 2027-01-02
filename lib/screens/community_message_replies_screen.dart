// community_message_replies_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show VAvatar, vToast;
import 'verified_badge.dart';

const _bg = Color(0xFF000000);
const _grey = Color(0xFF8A8A8A);
const _soft = Color(0xFFD5DAE3);

class CommunityMessageRepliesScreen extends StatefulWidget {
  const CommunityMessageRepliesScreen({
    super.key,
    required this.communityId,
    required this.messageId,
    required this.message,
    required this.communityName,
    this.senderName,
    this.senderAvatar,
  });

  final String communityId;
  final String messageId;
  final Map<String, dynamic> message;
  final String communityName;
  final String? senderName;
  final String? senderAvatar;

  @override
  State<CommunityMessageRepliesScreen> createState() =>
      _CommunityMessageRepliesScreenState();
}

class _CommunityMessageRepliesScreenState
    extends State<CommunityMessageRepliesScreen> {
  final _sb = Supabase.instance.client;
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();

  List<Map<String, dynamic>> _replies = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  Timer? _poll;

  String get _me => _sb.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      _load(silent: true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _previewOf(Map<String, dynamic> m) {
    final body = (m['body'] ?? '').toString().trim();
    if (body.isNotEmpty) return body;
    final type = (m['attachment_type'] ?? '').toString();
    if (type == 'sticker') return 'Sticker';
    if ((m['attachment_url'] ?? '').toString().isNotEmpty) {
      if (type == 'image') return 'Photo';
      if (type == 'video') return 'Video';
    }
    if ((m['audio_url'] ?? '').toString().isNotEmpty) return 'Voice message';
    return 'Message';
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final rows = await _sb.rpc(
        'community_get_replies',
        params: {'p_message_id': widget.messageId},
      );
      final list = [
        for (final r in (rows as List)) Map<String, dynamic>.from(r as Map)
      ];
      if (!mounted) return;
      final changed = list.length != _replies.length;
      setState(() {
        _replies = list;
        _loading = false;
        _error = null;
      });
      if (changed && _scroll.hasClients) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_scroll.hasClients) return;
          _scroll.animateTo(
            _scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _sb.rpc('community_post_reply', params: {
        'p_message_id': widget.messageId,
        'p_body': text,
      });
      _ctrl.clear();
      await _load(silent: true);
    } on PostgrestException catch (e) {
      vToast(context, e.message);
    } catch (_) {
      vToast(context, 'Could not send reply.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _ago(String? iso) {
    final t = DateTime.tryParse(iso ?? '')?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    if (d.inHours < 24) return '${d.inHours}h';
    return '${d.inDays}d';
  }

  Widget _parentCard() {
    final name = (widget.senderName ?? 'Member').toString();
    final body = _previewOf(widget.message);
    final ts = widget.message['created_at']?.toString();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF333333), width: 0.9),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VAvatar(url: widget.senderAvatar, size: 28),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _ago(ts),
                      style: const TextStyle(color: _grey, fontSize: 10.5),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _replyBubble(Map<String, dynamic> r) {
    final uid = r['user_id'].toString();
    final mine = uid == _me;
    final name = (r['display_name'] ?? r['username'] ?? 'V user').toString();
    final body = (r['body'] ?? '').toString();
    final avatar = r['avatar_url']?.toString();
    final verified = r['is_verified'] == true;
    final ts = r['created_at']?.toString();

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VAvatar(url: avatar, size: 28),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (verified) ...[
                      const SizedBox(width: 4),
                      const VerifiedBadge(size: 12),
                    ],
                    const Spacer(),
                    Text(
                      _ago(ts),
                      style: const TextStyle(color: _grey, fontSize: 10.5),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: mine
                        ? const Color(0xFF2E2E2E)
                        : const Color(0xFF232323),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: const Color(0xFF3A3A3A),
                      width: 0.9,
                    ),
                  ),
                  child: Text(
                    body,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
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
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Replies',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              widget.communityName,
              style: const TextStyle(color: _grey, fontSize: 11.5),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          _parentCard(),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Could not load replies.\n$_error',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: _grey),
                          ),
                        ),
                      )
                    : _replies.isEmpty
                        ? const Center(
                            child: Text(
                              'No replies yet. Be the first to reply.',
                              style: TextStyle(color: _grey, fontSize: 13),
                            ),
                          )
                        : ListView.builder(
                            controller: _scroll,
                            padding: const EdgeInsets.only(top: 6, bottom: 20),
                            itemCount: _replies.length,
                            itemBuilder: (_, i) => _replyBubble(_replies[i]),
                          ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              decoration: const BoxDecoration(
                color: Color(0xFF0B0D10),
                border: Border(top: BorderSide(color: Color(0xFF1C2127))),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF121215),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFF26262B)),
                      ),
                      child: TextField(
                        controller: _ctrl,
                        minLines: 1,
                        maxLines: 4,
                        cursorColor: Colors.white,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15),
                        decoration: const InputDecoration(
                          hintText: 'Write a reply...',
                          hintStyle: TextStyle(color: _grey),
                          contentPadding: EdgeInsets.fromLTRB(16, 11, 8, 11),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _sending ? null : _send,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: _sending
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            )
                          : const Icon(
                              Icons.arrow_upward_rounded,
                              color: Colors.black,
                              size: 21,
                            ),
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
}