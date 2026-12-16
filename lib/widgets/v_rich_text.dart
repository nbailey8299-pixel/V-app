import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/profile_screen.dart';
import '../screens/search_screen.dart';

const _linkBlue = Color(0xFF3FA9F5);

final _tagPattern = RegExp(r'(@[A-Za-z0-9_.]+|#[A-Za-z0-9_]+)');

/// Text with tappable @username and #tag spans.
class VRichText extends StatelessWidget {
  const VRichText({
    super.key,
    required this.text,
    this.style,
    this.maxLines,
    this.overflow = TextOverflow.clip,
    this.textAlign = TextAlign.start,
    this.linkStyle,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign textAlign;
  final TextStyle? linkStyle;

  Future<void> _openMention(BuildContext context, String username) async {
    final sb = Supabase.instance.client;
    try {
      final row = await sb
          .from('profiles')
          .select('id')
          .ilike('username', username)
          .maybeSingle();
      if (row == null) return;
      if (!context.mounted) return;
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ProfileScreen(userId: row['id'].toString()),
      ));
    } catch (_) {}
  }

  void _openTag(BuildContext context, String tag) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SearchScreen(initialQuery: tag),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final base = style ?? const TextStyle(color: Colors.white, fontSize: 15);
    final ls = linkStyle ??
        base.copyWith(
          color: _linkBlue,
          fontWeight: FontWeight.w500,
        );

    final spans = <InlineSpan>[];
    var i = 0;
    for (final m in _tagPattern.allMatches(text)) {
      if (m.start > i) spans.add(TextSpan(text: text.substring(i, m.start)));
      final token = m.group(0)!;
      if (token.startsWith('@')) {
        final username = token.substring(1);
        spans.add(TextSpan(
          text: token,
          style: ls,
          recognizer: TapGestureRecognizer()
            ..onTap = () => _openMention(context, username),
        ));
      } else {
        final tag = token.substring(1);
        spans.add(TextSpan(
          text: token,
          style: ls,
          recognizer: TapGestureRecognizer()..onTap = () => _openTag(context, tag),
        ));
      }
      i = m.end;
    }
    if (i < text.length) spans.add(TextSpan(text: text.substring(i)));

    return Text.rich(
      TextSpan(style: base, children: spans),
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}

/// Collapses long text to [maxLines] with a "Read more" toggle below it.
class VExpandableRichText extends StatefulWidget {
  const VExpandableRichText({
    super.key,
    required this.text,
    this.style,
    this.maxLines = 2,
    this.readMoreLabel = 'Read more',
    this.showLessLabel = 'Show less',
  });

  final String text;
  final TextStyle? style;
  final int maxLines;
  final String readMoreLabel;
  final String showLessLabel;

  @override
  State<VExpandableRichText> createState() => _VExpandableRichTextState();
}

class _VExpandableRichTextState extends State<VExpandableRichText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final style = widget.style ??
        const TextStyle(color: Colors.white, fontSize: 15, height: 1.35);
    final tp = TextPainter(
      text: TextSpan(text: widget.text, style: style),
      maxLines: widget.maxLines,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: MediaQuery.of(context).size.width - 32);

    final overflows = tp.didExceedMaxLines;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        VRichText(
          text: widget.text,
          style: style,
          maxLines: _expanded ? null : widget.maxLines,
          overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
        ),
        if (overflows)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _expanded ? widget.showLessLabel : widget.readMoreLabel,
                style: const TextStyle(
                  color: Color(0xFF8A8A8A),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
    );
  }
}