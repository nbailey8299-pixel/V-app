import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show VAvatar, vToast;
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
  });

  final String userId;
  final Map<String, dynamic> profile;
  final bool isMe;
  final VoidCallback? onFollowers;
  final VoidCallback? onCommunity;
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

  Widget _followButton() {
    return GestureDetector(
      onTap: _toggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _following ? Colors.transparent : _followBlue,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _following ? const Color(0xFF3A3A3A) : _followBlue,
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

  Widget _pill(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 15),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF34343A)),
          color: const Color(0xFF0E0E10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: Colors.white),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.2,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _defaultBanner() {
    return const ColoredBox(color: Color(0xFF111111));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final name = (p['display_name'] ?? p['username'] ?? 'V user').toString();
    final username = (p['username'] ?? '').toString();
    final bio = (p['bio'] ?? '').toString().trim();
    final site = (p['website'] ?? '').toString().trim();
    final banner = (p['banner_url'] ?? '').toString();

    final top = MediaQuery.of(context).padding.top;
    final bannerH = top + 122;
    const avatarSize = 78.0;
    const avatarBox = 88.0;

    return Column(
      children: [
        SizedBox(
          height: bannerH + avatarBox / 2,
          width: double.infinity,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: bannerH,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (banner.isEmpty)
                      _defaultBanner()
                    else
                      Image.network(
                        banner,
                        fit: BoxFit.cover,
                        errorBuilder: (c, e, s) => _defaultBanner(),
                      ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x55000000),
                            Color(0x00000000),
                            Color(0xFF000000),
                          ],
                          stops: [0.0, 0.52, 1.0],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: bannerH - avatarBox / 2,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(3.5),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF2A2C33),
                        width: 1.8,
                      ),
                    ),
                    child: VAvatar(
                        url: p['avatar_url']?.toString(), size: avatarSize),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              const VerifiedBadge(size: 18),
            ],
          ),
        ),
        if (username.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            '@$username',
            style: const TextStyle(color: _grey, fontSize: 13.5),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onFollowers,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.people_alt_rounded,
                        color: Colors.white, size: 18),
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
                            text: _followers == 1 ? ' Follower' : ' Followers',
                            style: const TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                      style: const TextStyle(fontSize: 14.5),
                    ),
                  ],
                ),
              ),
            ),
            // Edit button beside followers removed. Follow button only for others.
            if (!widget.isMe) ...[
              const SizedBox(width: 14),
              _followButton(),
            ],
          ],
        ),
        if (bio.isNotEmpty) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              bio,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFE8E8E8),
                fontSize: 14,
                height: 1.35,
              ),
            ),
          ),
        ],
        if (site.isNotEmpty) ...[
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: site));
              if (context.mounted) vToast(context, 'Link copied');
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.link_rounded, color: _linkBlue, size: 17),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      site,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _linkBlue, fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (widget.onCommunity != null || widget.onMessage != null) ...[
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.onCommunity != null)
                _pill(Icons.groups_rounded, 'Community', widget.onCommunity!),
              if (widget.onCommunity != null && widget.onMessage != null)
                const SizedBox(width: 8),
              if (widget.onMessage != null)
                _pill(Icons.chat_bubble_outline_rounded, 'Message',
                    widget.onMessage!),
            ],
          ),
        ],
        const SizedBox(height: 18),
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
                Container(width: 44, height: 2, color: Colors.white),
              ],
            ),
          ),
        ),
      ],
    );
  }
}