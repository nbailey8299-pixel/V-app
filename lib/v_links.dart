import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/community_screen.dart';
import 'screens/group_chat_screen.dart';
import 'screens/post_view_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/status_viewer_screen.dart';

/// Removes zero-width / invisible characters that break link parsing.
String vClean(String s) => s
    .replaceAll(RegExp(r'[\u200B-\u200D\uFEFF\u00A0\u202A-\u202E]'), '')
    .trim();

enum VLinkKind { post, profile, community, group, status }

class VLink {
  const VLink(this.kind, this.id);

  final VLinkKind kind;
  final String id;

  String get scheme {
    switch (kind) {
      case VLinkKind.post:
        return 'v://post/$id';
      case VLinkKind.profile:
        return 'v://profile/$id';
      case VLinkKind.community:
        return 'v://community/$id';
      case VLinkKind.group:
        return 'v://group/$id';
      case VLinkKind.status:
        return 'v://status/$id';
    }
  }

  static final _exact = RegExp(
    r'^(?:v://|https?://[^/\s]+/)(post|profile|community|group|status)/([A-Za-z0-9_\-]+)(?:[/?#].*)?$',
    caseSensitive: false,
  );

  static final _inText = RegExp(
    r'(?:v://|https?://[^/\s]+/)(?:post|profile|community|group|status)/[A-Za-z0-9_\-]+',
    caseSensitive: false,
  );

  static VLink? parse(String raw) {
    final s = vClean(raw);
    if (s.isEmpty) return null;
    final m = _exact.firstMatch(s);
    if (m == null) return null;
    final kind = switch (m.group(1)!.toLowerCase()) {
      'post' => VLinkKind.post,
      'profile' => VLinkKind.profile,
      'community' => VLinkKind.community,
      'group' => VLinkKind.group,
      'status' => VLinkKind.status,
      _ => VLinkKind.post,
    };
    return VLink(kind, m.group(2)!);
  }

  static VLink? fromText(String text) {
    final clean = vClean(text);
    final m = _inText.firstMatch(clean);
    return m == null ? null : parse(m.group(0)!);
  }
}

String vPostLink(String id) => VLink(VLinkKind.post, id).scheme;
String vProfileLink(String id) => VLink(VLinkKind.profile, id).scheme;
String vCommunityLink(String id) => VLink(VLinkKind.community, id).scheme;
String vGroupLink(String id) => VLink(VLinkKind.group, id).scheme;
String vStatusLink(String id) => VLink(VLinkKind.status, id).scheme;

void vLinkToast(BuildContext context, String msg) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: const Color(0xFF1A1A1A),
      duration: const Duration(seconds: 2),
    ));
}

Future<void> vCopyLink(BuildContext context, String link) async {
  await Clipboard.setData(ClipboardData(text: link));
  if (context.mounted) vLinkToast(context, 'Link copied');
}

Future<void> vShareLink(BuildContext context, String link,
    {String? subject}) async {
  try {
    final box = context.findRenderObject() as RenderBox?;
    await Share.share(
      link,
      subject: subject,
      sharePositionOrigin: box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size,
    );
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: link));
    if (context.mounted) vLinkToast(context, 'Link copied');
  }
}

/// Opens any v:// link inside the app.
Future<void> openVLink(
  BuildContext context,
  String raw, {
  void Function(BuildContext context, String id)? onGroup,
}) async {
  final link = VLink.parse(raw);
  if (link == null) {
    vLinkToast(context, 'Invalid V link');
    return;
  }

  switch (link.kind) {
    case VLinkKind.post:
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PostViewScreen(postId: link.id),
      ));
      break;

    case VLinkKind.profile:
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ProfileScreen(userId: link.id),
      ));
      break;

    case VLinkKind.community:
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CommunityScreen(communityId: link.id),
      ));
      break;

    case VLinkKind.group:
      if (onGroup != null) {
        onGroup(context, link.id);
      } else {
        final sb = Supabase.instance.client;
        try {
          final conv = await sb
              .from('conversations')
              .select('id, name')
              .eq('id', link.id)
              .maybeSingle();
          if (!context.mounted) return;
          if (conv == null) {
            vLinkToast(context, 'Group not found');
            return;
          }
          final name = (conv['name'] ?? 'Group').toString();
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                GroupChatScreen(conversationId: link.id, name: name),
          ));
        } catch (_) {
          if (context.mounted) vLinkToast(context, 'Could not open group');
        }
      }
      break;

    case VLinkKind.status:
      final sb = Supabase.instance.client;
      Map<String, dynamic>? p;
      try {
        p = await sb
            .from('profiles')
            .select('display_name, username, avatar_url')
            .eq('id', link.id)
            .maybeSingle();
      } catch (_) {}

      if (!context.mounted) return;
      final name =
          (p?['display_name'] ?? p?['username'] ?? 'V user').toString();
      final avatar = p?['avatar_url']?.toString();
      final mine = sb.auth.currentUser?.id == link.id;

      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => StatusViewerScreen(
          authorId: link.id,
          name: name,
          avatarUrl: avatar,
          mine: mine,
        ),
      ));
      break;
  }
}

/// Clean tappable card for a v:// link inside chat bubbles.
class VLinkCard extends StatelessWidget {
  const VLinkCard({super.key, required this.link, this.onGroup});

  final VLink link;
  final void Function(BuildContext context, String id)? onGroup;

  IconData get _icon {
    switch (link.kind) {
      case VLinkKind.post:
        return Icons.article_outlined;
      case VLinkKind.profile:
        return Icons.person_outline;
      case VLinkKind.community:
        return Icons.groups_2_outlined;
      case VLinkKind.group:
        return Icons.forum_outlined;
      case VLinkKind.status:
        return Icons.circle_outlined;
    }
  }

  String get _label {
    switch (link.kind) {
      case VLinkKind.post:
        return 'View post';
      case VLinkKind.profile:
        return 'View profile';
      case VLinkKind.community:
        return 'Open community';
      case VLinkKind.group:
        return 'Open group';
      case VLinkKind.status:
        return 'View status';
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => openVLink(context, link.scheme, onGroup: onGroup),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFF14151A),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF262A33)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_icon, size: 18, color: const Color(0xFFD5DAE3)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded,
                size: 18, color: Color(0xFF8E96A5)),
          ],
        ),
      ),
    );
  }
}