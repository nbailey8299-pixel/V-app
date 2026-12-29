import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/v_rich_text.dart';
import '../widgets/v_skeleton.dart';
import '../widgets/v_tag_autocomplete.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _soft = Color(0xFFD5DAE3);
const _bg = Color(0xFF0B0B0B);
const _fill = Color(0xFF161616);
const _red = Color(0xFFFF3B4F);

Future<void> showCommentsSheet(BuildContext context, String postId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: _bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheet) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(sheet).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(sheet).size.height * 0.8,
        child: _CommentsBody(postId: postId),
      ),
    ),
  );
}

String _ago(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  return '${d.inDays}d';
}

class _Av extends StatelessWidget {
  const _Av(this.url, this.size);
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final has = url != null && url!.isNotEmpty;
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: const Color(0xFF1C1C1C),
        child: has
            ? Image.network(url!,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) =>
                    Icon(Icons.person, color: _grey, size: size * 0.55))
            : Icon(Icons.person, color: _grey, size: size * 0.55),
      ),
    );
  }
}

class _CommentsBody extends StatefulWidget {
  const _CommentsBody({required this.postId});
  final String postId;

  @override
  State<_CommentsBody> createState() => _CommentsBodyState();
}

class _CommentsBodyState extends State<_CommentsBody> {
  final _sb = Supabase.instance.client;
  final _input = VTagController();
  final _picker = ImagePicker();
  List<Map<String, dynamic>> _all = [];
  Set<String> _myLikes = {};
  Map<String, int> _likeCounts = {};
  final Map<String, int> _shownReplies = {};
  bool _loading = true;
  bool _sending = false;
  String? _error;
  Map<String, dynamic>? _replyTo;
  String? _postAuthorId;
  XFile? _pendingImage;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
      ));
  }

  Future<void> _load() async {
    try {
      try {
        final p = await _sb
            .from('posts')
            .select('author_id')
            .eq('id', widget.postId)
            .maybeSingle();
        _postAuthorId = p?['author_id']?.toString();
      } catch (_) {}

      final rows = await _sb
          .from('comments')
          .select(
              'id, parent_id, author_id, body, image_url, image_ratio, created_at, profiles!author_id(username, display_name, avatar_url, is_verified, account_type, paid_verified_until)')
          .eq('post_id', widget.postId)
          .order('created_at', ascending: true)
          .limit(300);
      final list = List<Map<String, dynamic>>.from(rows);
      final ids = [for (final c in list) c['id'].toString()];
      final me = _sb.auth.currentUser?.id;
      final mine = <String>{};
      final counts = <String, int>{};
      if (ids.isNotEmpty) {
        final likes = await _sb
            .from('comment_likes')
            .select('comment_id, user_id')
            .inFilter('comment_id', ids);
        for (final l in likes) {
          final cid = l['comment_id'].toString();
          counts[cid] = (counts[cid] ?? 0) + 1;
          if (l['user_id'] == me) mine.add(cid);
        }
      }
      if (!mounted) return;
      setState(() {
        _all = list;
        _myLikes = mine;
        _likeCounts = counts;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not load comments.\n\n$e';
        });
      }
    }
  }

  String _nameOf(Map<String, dynamic> c) {
    final p = c['profiles'] as Map?;
    return (p?['username'] ?? p?['display_name'] ?? 'user').toString();
  }

  Future<void> _pickImage() async {
    try {
      final f = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1080,
        imageQuality: 75,
      );
      if (f == null) return;
      setState(() => _pendingImage = f);
    } catch (_) {
      _toast('Could not open photos.');
    }
  }

  Future<String?> _uploadPending() async {
    final f = _pendingImage;
    if (f == null) return null;
    setState(() => _uploading = true);
    try {
      final me = _sb.auth.currentUser!.id;
      final bytes = await f.readAsBytes();
      final path =
          'comments/$me/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await _sb.storage.from('post-images').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      return _sb.storage.from('post-images').getPublicUrl(path);
    } catch (_) {
      _toast('Could not upload image.');
      return null;
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _send() async {
    var text = _input.text.trim();
    if ((text.isEmpty && _pendingImage == null) || _sending) return;

    String? parentId;
    final r = _replyTo;
    if (r != null) {
      parentId = (r['parent_id'] ?? r['id']).toString();
      if (r['parent_id'] != null) text = '@${_nameOf(r)} $text';
    }

    setState(() => _sending = true);
    try {
      String? imageUrl;
      if (_pendingImage != null) {
        imageUrl = await _uploadPending();
        if (imageUrl == null) {
          setState(() => _sending = false);
          return;
        }
      }
      await _sb.from('comments').insert({
        'post_id': widget.postId,
        'author_id': _sb.auth.currentUser!.id,
        'body': text,
        'parent_id': parentId,
        if (imageUrl != null) 'image_url': imageUrl,
      });
      _input.clear();
      _replyTo = null;
      if (mounted) setState(() => _pendingImage = null);
      await _load();
    } on PostgrestException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not send your comment.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _setCount(String id, int by) {
    final n = (_likeCounts[id] ?? 0) + by;
    _likeCounts[id] = n < 0 ? 0 : n;
  }

  Future<void> _toggleLike(String id) async {
    final has = _myLikes.contains(id);
    setState(() {
      if (has) {
        _myLikes.remove(id);
        _setCount(id, -1);
      } else {
        _myLikes.add(id);
        _setCount(id, 1);
      }
    });
    try {
      if (has) {
        await _sb
            .from('comment_likes')
            .delete()
            .eq('comment_id', id)
            .eq('user_id', _sb.auth.currentUser!.id);
      } else {
        await _sb.from('comment_likes').insert({
          'comment_id': id,
          'user_id': _sb.auth.currentUser!.id,
        });
      }
    } on PostgrestException catch (e) {
      if (e.code != '23505') _undoLike(id, has);
    } catch (_) {
      _undoLike(id, has);
    }
  }

  void _undoLike(String id, bool had) {
    if (!mounted) return;
    setState(() {
      if (had) {
        _myLikes.add(id);
        _setCount(id, 1);
      } else {
        _myLikes.remove(id);
        _setCount(id, -1);
      }
    });
    _toast('Could not update your like.');
  }

  Future<void> _delete(Map<String, dynamic> c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title: const Text('Delete this comment?',
            style: TextStyle(color: Colors.white)),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(d).pop(false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.of(d).pop(true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _sb.from('comments').delete().eq('id', c['id']);
      await _load();
    } catch (_) {
      _toast('Could not delete the comment.');
    }
  }

  Widget _imageComment(String url) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: GestureDetector(
        onTap: () {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => Scaffold(
              backgroundColor: Colors.black,
              appBar: AppBar(backgroundColor: Colors.black),
              body: Center(
                child: InteractiveViewer(
                  child: Image.network(url, fit: BoxFit.contain),
                ),
              ),
            ),
          ));
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            url,
            width: 190,
            height: 190,
            fit: BoxFit.cover,
            errorBuilder: (c, e, s) => Container(
              width: 190,
              height: 190,
              color: const Color(0xFF1C1C1C),
              child: const Icon(Icons.broken_image_outlined, color: _grey),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(Map<String, dynamic> c, {required bool reply}) {
    final p = c['profiles'] as Map?;
    final name = (p?['display_name'] ?? p?['username'] ?? 'V user').toString();
    final id = c['id'].toString();
    final liked = _myLikes.contains(id);
    final likes = _likeCounts[id] ?? 0;
    final mine = c['author_id'] == _sb.auth.currentUser?.id;
    final badge = verifiedBadgeFor(p, size: 14);
    final isCreator = _postAuthorId != null &&
        c['author_id']?.toString() == _postAuthorId;
    final imgUrl = (c['image_url'] ?? '').toString();

    return GestureDetector(
      onLongPress: mine ? () => _delete(c) : null,
      onDoubleTap: () => _toggleLike(id),
      child: Padding(
        padding: EdgeInsets.fromLTRB(reply ? 58 : 16, 10, 8, 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Av(p?['avatar_url']?.toString(), reply ? 28 : 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: isCreator ? _soft : Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                  ),
                  if (isCreator)
                    Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1B1F27),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF2E3440)),
                      ),
                      child: const Text(
                        'CREATOR',
                        style: TextStyle(
                          color: _soft,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  if (badge != null) ...[
                    const SizedBox(width: 4),
                    badge,
                  ],
                  const SizedBox(width: 8),
                  Text(_ago((c['created_at'] ?? '').toString()),
                      style: const TextStyle(color: _grey, fontSize: 12)),
                ]),
                const SizedBox(height: 2),
                VRichText(
                  (c['body'] ?? '').toString(),
                  style: const TextStyle(
                      color: Colors.white, fontSize: 15, height: 1.3),
                ),
                if (imgUrl.isNotEmpty) _imageComment(imgUrl),
                GestureDetector(
                  onTap: () => setState(() => _replyTo = c),
                  behavior: HitTestBehavior.opaque,
                  child: const Padding(
                    padding: EdgeInsets.only(top: 6, bottom: 2),
                    child: Text('Reply',
                        style: TextStyle(color: _grey, fontSize: 13)),
                  ),
                ),
              ],
            ),
          ),
          Column(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => _toggleLike(id),
              icon: Icon(liked ? Icons.favorite : Icons.favorite_border,
                  size: 20, color: liked ? _red : _grey),
            ),
            if (likes > 0)
              Text('$likes',
                  style: const TextStyle(color: _grey, fontSize: 12)),
          ]),
        ]),
      ),
    );
  }

  Widget _list() {
    if (_loading) {
      return const SingleChildScrollView(
        child: Column(
          children: [VSkeletonRow(), VSkeletonRow(), VSkeletonRow()],
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _grey, fontSize: 12)),
        ),
      );
    }
    final top = [
      for (final c in _all)
        if (c['parent_id'] == null) c,
    ];
    if (top.isEmpty) {
      return const Center(
        child: Text('No comments yet. Start the conversation.',
            style: TextStyle(color: _grey)),
      );
    }
    final children = <Widget>[];
    for (final c in top) {
      final cid = c['id'].toString();
      final replies = _all
          .where((r) =>
              r['parent_id'] != null && r['parent_id'].toString() == cid)
          .toList();
      children.add(_tile(c, reply: false));

      if (replies.length <= 2) {
        for (final r in replies) {
          children.add(_tile(r, reply: true));
        }
      } else {
        final shown = _shownReplies[cid] ?? 0;
        if (shown == 0) {
          children.add(Padding(
            padding: const EdgeInsets.fromLTRB(58, 4, 16, 8),
            child: GestureDetector(
              onTap: () => setState(() {
                _shownReplies[cid] = 5.clamp(0, replies.length).toInt();
              }),
              child: Text(
                'View ${replies.length} replies',
                style: const TextStyle(
                    color: _grey,
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
              ),
            ),
          ));
        } else {
          final visible = replies.take(shown).toList();
          for (final r in visible) {
            children.add(_tile(r, reply: true));
          }
          if (shown < replies.length) {
            final remaining = replies.length - shown;
            children.add(Padding(
              padding: const EdgeInsets.fromLTRB(58, 4, 16, 4),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => setState(() {
                      _shownReplies[cid] =
                          (shown + 5).clamp(0, replies.length).toInt();
                    }),
                    child: Text(
                      'View $remaining more ${remaining == 1 ? 'reply' : 'replies'}',
                      style: const TextStyle(
                          color: _grey,
                          fontSize: 13,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => setState(() {
                      _shownReplies[cid] = 0;
                    }),
                    child: const Text(
                      'Hide',
                      style: TextStyle(
                          color: _grey,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ));
          } else {
            children.add(Padding(
              padding: const EdgeInsets.fromLTRB(58, 4, 16, 8),
              child: GestureDetector(
                onTap: () => setState(() {
                  _shownReplies[cid] = 0;
                }),
                child: const Text(
                  'Hide replies',
                  style: TextStyle(
                      color: _grey,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500),
                ),
              ),
            ));
          }
        }
      }
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 10),
      children: children,
    );
  }

  @override
  Widget build(BuildContext context) {
    final canSend = (_input.text.trim().isNotEmpty || _pendingImage != null) &&
        !_sending;
    return Column(children: [
      const SizedBox(height: 10),
      Container(
        width: 42,
        height: 4,
        decoration: BoxDecoration(
          color: const Color(0xFF3A3A3A),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Text('Comments',
            style: TextStyle(
                color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      Expanded(child: _list()),
      if (_replyTo != null)
        Container(
          width: double.infinity,
          color: _fill,
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(children: [
            Expanded(
              child: Text('Replying to @${_nameOf(_replyTo!)}',
                  style: const TextStyle(color: _grey, fontSize: 13)),
            ),
            GestureDetector(
              onTap: () => setState(() => _replyTo = null),
              child: const Padding(
                padding: EdgeInsets.all(6),
                child: Icon(Icons.close, size: 18, color: _grey),
              ),
            ),
          ]),
        ),
      if (_pendingImage != null)
        Container(
          width: double.infinity,
          color: _fill,
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: FutureBuilder<dynamic>(
                future: _pendingImage!.readAsBytes(),
                builder: (context, snap) {
                  if (snap.data == null) {
                    return Container(
                      width: 42,
                      height: 42,
                      color: const Color(0xFF1C1C1C),
                    );
                  }
                  return Image.memory(
                    snap.data as dynamic,
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('Image attached',
                  style: TextStyle(color: Colors.white70, fontSize: 13)),
            ),
            IconButton(
              onPressed: () => setState(() => _pendingImage = null),
              icon: const Icon(Icons.close, color: _grey, size: 18),
            ),
          ]),
        ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                onPressed: _sending || _uploading ? null : _pickImage,
                icon: const Icon(Icons.image_outlined, color: Colors.white70),
              ),
              Expanded(
                child: VTagInput(
                  controller: _input,
                  stripPlacement: VTagStripPlacement.above,
                  onChanged: (_) => setState(() {}),
                  maxLength: 1000,
                  minLines: 1,
                  maxLines: 4,
                  cursorColor: Colors.white,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                  buildCounter: (context,
                          {required currentLength,
                          required isFocused,
                          maxLength}) =>
                      null,
                  decoration: const InputDecoration(
                    filled: true,
                    fillColor: _fill,
                    border: InputBorder.none,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(26)),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(26)),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    hintText: 'Add a comment...',
                    hintStyle: TextStyle(color: _grey),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: canSend ? _send : null,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: canSend ? Colors.white : _fill,
                    shape: BoxShape.circle,
                  ),
                  child: _sending
                      ? const Padding(
                          padding: EdgeInsets.all(13),
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.black),
                        )
                      : Icon(Icons.arrow_upward,
                          color: canSend ? Colors.black : _grey),
                ),
              ),
            ],
          ),
        ),
      ),
    ]);
  }
}