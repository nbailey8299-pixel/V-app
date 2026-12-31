// v_rich_text.dart
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/profile_screen.dart';
import '../screens/search_screen.dart';
import '../v_links.dart';

const _linkColor = Color(0xFFD5DAE3);
const _tagColor = Color(0xFF4CAF7A);

class VRichText extends StatefulWidget {
  const VRichText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign = TextAlign.start,
    this.linkStyle,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign textAlign;
  final TextStyle? linkStyle;

  @override
  State<VRichText> createState() => _VRichTextState();
}

class _VRichTextState extends State<VRichText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _openMention(String username) async {
    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('id')
          .ilike('username', username)
          .maybeSingle();
      if (!mounted) return;
      if (row == null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text('@$username not found'),
            backgroundColor: const Color(0xFF1A1A1A),
          ));
        return;
      }
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ProfileScreen(userId: row['id'].toString()),
      ));
    } catch (_) {}
  }

  void _openHashtag(String tag) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SearchScreen(initialQuery: '#$tag'),
    ));
  }

  Future<void> _openUrl(String token) async {
    if (token.startsWith('v://')) {
      await openVLink(context, token);
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: token));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text('Link copied'),
          backgroundColor: Color(0xFF1A1A1A),
          duration: Duration(seconds: 2),
        ));
    } catch (_) {}
  }

  List<InlineSpan> _spans() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final text = widget.text;
    final base =
        widget.style ?? const TextStyle(color: Colors.white, fontSize: 15);
    final linkStyle = (widget.linkStyle ??
            base.copyWith(
              color: _linkColor,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
              decorationColor: _linkColor,
            ))
        .copyWith(
      color: _linkColor,
      decoration: TextDecoration.underline,
      decorationColor: _linkColor,
    );
    final tagStyle = base.copyWith(
      color: _tagColor,
      fontWeight: FontWeight.w600,
    );

    final pattern = RegExp(
      r'(v://[A-Za-z0-9_\-/?#=&.%]+|https?://[^\s]+|@[A-Za-z0-9_.]+|#[A-Za-z0-9_]+)',
      caseSensitive: false,
    );

    final spans = <InlineSpan>[];
    var start = 0;

    for (final m in pattern.allMatches(text)) {
      if (m.start > start) {
        spans.add(TextSpan(text: text.substring(start, m.start)));
      }
      final token = m.group(0)!;
      final lower = token.toLowerCase();
      final isVLink = lower.startsWith('v://');
      final isHttp = lower.startsWith('http://') || lower.startsWith('https://');
      final isMention = token.startsWith('@');
      final isHashtag = token.startsWith('#');

      final rec = TapGestureRecognizer();
      if (isVLink || isHttp) {
        rec.onTap = () => _openUrl(token);
      } else if (isMention) {
        rec.onTap = () => _openMention(token.substring(1));
      } else if (isHashtag) {
        rec.onTap = () => _openHashtag(token.substring(1));
      }
      _recognizers.add(rec);

      spans.add(TextSpan(
        text: token,
        style: (isVLink || isHttp)
            ? linkStyle
            : (isMention || isHashtag)
                ? tagStyle
                : null,
        recognizer: rec,
      ));
      start = m.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(text: text.substring(start)));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(style: widget.style, children: _spans()),
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      textAlign: widget.textAlign,
    );
  }
}

class VExpandableText extends StatefulWidget {
  const VExpandableText(
    this.text, {
    super.key,
    this.style,
    this.trimLines = 2,
    this.readMoreLabel = 'Read more',
    this.showLessLabel = 'Show less',
  });

  final String text;
  final TextStyle? style;
  final int trimLines;
  final String readMoreLabel;
  final String showLessLabel;

  @override
  State<VExpandableText> createState() => _VExpandableTextState();
}

class _VExpandableTextState extends State<VExpandableText> {
  bool _expanded = false;

  bool _exceeds(String text, TextStyle style, double maxWidth) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: widget.trimLines,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    return tp.didExceedMaxLines;
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style ??
        const TextStyle(color: Colors.white, fontSize: 15, height: 1.35);
    return LayoutBuilder(
      builder: (context, constraints) {
        final over = _exceeds(widget.text, style, constraints.maxWidth);
        if (!over) {
          return VRichText(widget.text, style: style);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VRichText(
              widget.text,
              style: style,
              maxLines: _expanded ? null : widget.trimLines,
              overflow:
                  _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            ),
            GestureDetector(
              onTap: () => setState(() => _expanded = !_expanded),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 2),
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
      },
    );
  }
}