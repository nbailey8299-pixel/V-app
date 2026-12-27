import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_links.dart';
import '../widgets/v_logo.dart';
import 'home_widgets.dart' show vToast;
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1B1D24);
const _linkBlue = Color(0xFF4F8FE8);
const _followBlue = Color(0xFF3B82F6);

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

class OfficialProfileHeader extends StatefulWidget {
  const OfficialProfileHeader({
    super.key,
    required this.userId,
    required this.profile,
    required this.isMe,
    this.onFollowers,
    this.onCommunity,
    this.onMessage,
    this.onEdit,
  });

  final String userId;
  final Map<String, dynamic> profile;
  final bool isMe;
  final VoidCallback? onFollowers;
  final VoidCallback? onCommunity;
  final VoidCallback? onMessage;
  final VoidCallback? onEdit;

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

  void _shareProfile() {
    vShareLink(
      context,
      vProfileLink(widget.userId),
      subject: 'Check this V profile',
    );
  }

  Widget _followButton() {
    return GestureDetector(
      onTap: _toggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _following ? Colors.transparent : _followBlue,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _following ? const Color(0xFF34343A) : _followBlue,
          ),
        ),
        child: Text(
          _following ? 'Following' : 'Follow',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _editButton() {
    return GestureDetector(
      onTap: widget.onEdit,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF34343A)),
        ),
        child: const Text(
          'Edit profile',
          style: TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _plainIcon(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Icon(icon, color: Colors.white, size: 23),
      ),
    );
  }

  Widget _topAvatar(String url) {
    if (url.isNotEmpty) {
      return ClipOval(
        child: Image.network(
          url,
          width: 64,
          height: 64,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const VLogo(width: 62),
        ),
      );
    }
    return const VLogo(width: 62);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final name = (p['display_name'] ?? p['username'] ?? 'V user').toString();
    final username = (p['username'] ?? '').toString();
    final bio = (p['bio'] ?? '').toString().trim();
    final site = (p['website'] ?? '').toString().trim();
    final avatar = (p['avatar_url'] ?? '').toString().trim();

    final top = MediaQuery.of(context).padding.top;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: top + 68),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const VerifiedBadge(size: 19),
                      ],
                    ),
                    if (username.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '@$username',
                        style: const TextStyle(color: _grey, fontSize: 14),
                      ),
                    ],
                    const SizedBox(height: 14),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onFollowers,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.people_alt_rounded,
                              color: Colors.white,
                              size: 17,
                            ),
                            const SizedBox(width: 6),
                            Text.rich(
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
                                    style:
                                        const TextStyle(color: Colors.white70),
                                  ),
                                ],
                              ),
                              style: const TextStyle(fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (widget.isMe)
                          _editButton()
                        else ...[
                          _followButton(),
                          const SizedBox(width: 10),
                        ],
                        if (!widget.isMe && widget.onMessage != null)
                          _plainIcon(
                            Icons.mail_outline_rounded,
                            widget.onMessage!,
                          ),
                        _plainIcon(Icons.share_outlined, _shareProfile),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: _topAvatar(avatar),
              ),
            ],
          ),
        ),
        if (bio.isNotEmpty) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              bio,
              textAlign: TextAlign.left,
              style: const TextStyle(
                color: Color(0xFFE8E8E8),
                fontSize: 14.5,
                height: 1.38,
              ),
            ),
          ),
        ],
        if (site.isNotEmpty) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GestureDetector(
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: site));
                if (context.mounted) vToast(context, 'Link copied');
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.link_rounded, color: _linkBlue, size: 18),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      site,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _linkBlue, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Posts',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Container(width: 48, height: 2, color: Colors.white),
                  ],
                ),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (widget.onCommunity != null) {
                      widget.onCommunity!();
                    } else {
                      vToast(context, 'Community is coming soon');
                    }
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: Text(
                        'Community',
                        style: TextStyle(
                          color: _grey,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}