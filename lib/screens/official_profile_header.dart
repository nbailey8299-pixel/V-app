import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show VAvatar, vToast;
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1B1D24);
const _ring = Color(0xFF8F95A3);
const _linkBlue = Color(0xFF4F8FE8);

String _fmt(int n) {
  if (n >= 1000000) {
    final v = (n / 1000000).toStringAsFixed(1);
    return '${v.endsWith('.0') ? v.substring(0, v.length - 2) : v}M';
  }
  if (n >= 1000) {
    final v = (n / 1000).toStringAsFixed(1);
    return '${v.endsWith('.0') ? v.substring(0, v.length - 2) : v}K';
  }
  return '$n';
}

/// The top of an Official account's profile. Simple on purpose: picture on
/// the left with the Follow button, then the name with the green badge and
/// the followers, the @handle, the bio and one Posts tab. No game tags, no
/// Reposts, no Connect.
class OfficialProfileHeader extends StatefulWidget {
  const OfficialProfileHeader({
    super.key,
    required this.userId,
    required this.profile,
    required this.isMe,
    this.onEdit,
    this.onFollowers,
    this.onCommunity,
    this.onMessage,
  });

  final String userId;
  final Map<String, dynamic> profile;
  final bool isMe;
  final VoidCallback? onEdit;
  final VoidCallback? onFollowers;

  /// Null = no Community button.
  final VoidCallback? onCommunity;

  /// Only given when this account unlocked messages. Null = no Message button.
  final VoidCallback? onMessage;

  @override
  State<OfficialProfileHeader> createState() => _OfficialProfileHeaderState();
}

class _OfficialProfileHeaderState extends State<OfficialProfileHeader> {
  final _sb = Supabase.instance.client;

  int _followers = 0;
  bool _following = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadFollow();
  }

  Future<void> _loadFollow() async {
    try {
      final r = await _sb
          .rpc('official_follow_info', params: {'p_user': widget.userId});
      final list = r as List;
      if (list.isEmpty || !mounted) return;

      final row = list.first as Map;
      setState(() {
        _followers = (row['follower_count'] as num?)?.toInt() ?? 0;
        _following = row['i_follow'] == true;
      });
    } catch (_) {}
  }

  Future<void> _toggle() async {
    if (_busy) return;

    final want = !_following;

    setState(() {
      _busy = true;
      _following = want;
      _followers = (_followers + (want ? 1 : -1)).clamp(0, 1 << 31);
    });

    void undo() {
      if (!mounted) return;
      setState(() {
        _following = !want;
        _followers = (_followers + (want ? -1 : 1)).clamp(0, 1 << 31);
      });
    }

    try {
      await _sb.rpc('follow_official', params: {
        'p_user': widget.userId,
        'p_follow': want,
      });
    } on PostgrestException catch (e) {
      undo();
      if (mounted) vToast(context, e.message);
    } catch (_) {
      undo();
      if (mounted) vToast(context, 'Could not update. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _button() {
    if (widget.isMe) {
      return GestureDetector(
        onTap: widget.onEdit,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF3A3A3A)),
          ),
          child: const Text(
            'Edit profile',
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: _toggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 26),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _following ? Colors.transparent : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: _following
              ? Border.all(color: const Color(0xFF3A3A3A))
              : null,
        ),
        child: Text(
          _following ? 'Following' : 'Follow',
          style: TextStyle(
            color: _following ? Colors.white : Colors.black,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _pill(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF3A3A3A)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: Colors.white),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final name = (p['display_name'] ?? p['username'] ?? 'V user').toString();
    final username = (p['username'] ?? '').toString();
    final bio = (p['bio'] ?? '').toString().trim();
    final site = (p['website'] ?? '').toString().trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: _ring, width: 2),
                    ),
                    child: VAvatar(url: p['avatar_url']?.toString(), size: 82),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: _button(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  const VerifiedBadge(size: 20),
                  const Spacer(),
                  // tap the number to see who follows
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onFollowers,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: _fmt(_followers),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextSpan(
                              text: _followers == 1
                                  ? ' Follower'
                                  : ' Followers',
                              style: const TextStyle(color: _grey),
                            ),
                          ],
                        ),
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                  ),
                ],
              ),
              if (username.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  '@$username',
                  style: const TextStyle(color: _grey, fontSize: 15),
                ),
              ],
              if (bio.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  bio,
                  style: const TextStyle(
                    color: Color(0xFFE8E8E8),
                    fontSize: 15,
                    height: 1.4,
                  ),
                ),
              ],
              if (site.isNotEmpty) ...[
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: site));
                    if (context.mounted) vToast(context, 'Link copied');
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.link_rounded,
                          color: _linkBlue, size: 18),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          site,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _linkBlue,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (widget.onCommunity != null || widget.onMessage != null) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (widget.onCommunity != null)
                      _pill(Icons.groups_rounded, 'Community',
                          widget.onCommunity!),
                    if (widget.onCommunity != null && widget.onMessage != null)
                      const SizedBox(width: 10),
                    if (widget.onMessage != null)
                      _pill(Icons.chat_bubble_outline_rounded, 'Message',
                          widget.onMessage!),
                  ],
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
        // the one and only tab
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _line)),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'Posts',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Container(width: 54, height: 2, color: Colors.white),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
