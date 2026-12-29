import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/verified_badge.dart';

const _tagGreen = Color(0xFF22C55E);
const _grey = Color(0xFF8A8A8A);
const _chipBg = Color(0xFF15171C);
const _chipBorder = Color(0xFF262A33);

final RegExp _tokenRe = RegExp(r'(@[A-Za-z0-9_.]+|#[A-Za-z0-9_]+)');
final RegExp _userBodyRe = RegExp(r'^[A-Za-z0-9_.]*$');
final RegExp _tagBodyRe = RegExp(r'^[A-Za-z0-9_]*$');

class VTagController extends TextEditingController {
  VTagController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle(color: Colors.white, fontSize: 15);
    final value = text;
    if (value.isEmpty) return TextSpan(style: base, text: value);
    final spans = <InlineSpan>[];
    var start = 0;
    for (final m in _tokenRe.allMatches(value)) {
      if (m.start > start) {
        spans.add(TextSpan(text: value.substring(start, m.start)));
      }
      spans.add(TextSpan(
        text: m.group(0),
        style: const TextStyle(color: _tagGreen, fontWeight: FontWeight.w600),
      ));
      start = m.end;
    }
    if (start < value.length) {
      spans.add(TextSpan(text: value.substring(start)));
    }
    return TextSpan(style: base, children: spans);
  }
}

class VTagSuggestion {
  const VTagSuggestion({
    required this.insert,
    required this.label,
    this.sublabel,
    this.avatarUrl,
    this.verified = false,
    this.isHashtag = false,
  });

  final String insert;
  final String label;
  final String? sublabel;
  final String? avatarUrl;
  final bool verified;
  final bool isHashtag;
}

class _TagQuery {
  const _TagQuery(this.kind, this.term, this.start, this.end);
  final String kind; // '@' or '#'
  final String term;
  final int start;
  final int end;
}

enum VTagStripPlacement { below, above }

class VTagInput extends StatefulWidget {
  const VTagInput({
    super.key,
    required this.controller,
    this.focusNode,
    this.style,
    this.decoration,
    this.minLines = 1,
    this.maxLines = 4,
    this.maxLength,
    this.autofocus = false,
    this.cursorColor = Colors.white,
    this.onChanged,
    this.buildCounter,
    this.stripPlacement = VTagStripPlacement.below,
    this.enabled = true,
    this.enableHashtags = true,
    this.textInputAction,
    this.keyboardType,
  });

  final VTagController controller;
  final FocusNode? focusNode;
  final TextStyle? style;
  final InputDecoration? decoration;
  final int minLines;
  final int maxLines;
  final int? maxLength;
  final bool autofocus;
  final Color cursorColor;
  final ValueChanged<String>? onChanged;
  final InputCounterWidgetBuilder? buildCounter;
  final VTagStripPlacement stripPlacement;
  final bool enabled;
  final bool enableHashtags;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;

  @override
  State<VTagInput> createState() => _VTagInputState();
}

class _VTagInputState extends State<VTagInput> {
  _TagQuery? _query;
  List<VTagSuggestion> _suggestions = const [];
  bool _loading = false;
  Timer? _debounce;
  int _reqId = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleChange);
  }

  @override
  void didUpdateWidget(covariant VTagInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleChange);
      widget.controller.addListener(_handleChange);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.controller.removeListener(_handleChange);
    super.dispose();
  }

  void _handleChange() {
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    if (!sel.isValid) {
      _hide();
      return;
    }
    final cursor = sel.extentOffset;
    if (cursor <= 0 || cursor > text.length) {
      _hide();
      return;
    }
    var i = cursor;
    while (i > 0) {
      final ch = text[i - 1];
      if (ch == ' ' || ch == '\n' || ch == '\t') break;
      i--;
    }
    final token = text.substring(i, cursor);
    if (token.startsWith('@')) {
      final body = token.substring(1);
      if (body.isEmpty) {
        _hide();
        return;
      }
      if (!_userBodyRe.hasMatch(body)) {
        _hide();
        return;
      }
      _setQuery('@', body, i, cursor);
    } else if (widget.enableHashtags && token.startsWith('#')) {
      final body = token.substring(1);
      if (!_tagBodyRe.hasMatch(body)) {
        _hide();
        return;
      }
      _setQuery('#', body, i, cursor);
    } else {
      _hide();
    }
  }

  void _hide() {
    _debounce?.cancel();
    if (_query == null && _suggestions.isEmpty && !_loading) return;
    _reqId++;
    setState(() {
      _query = null;
      _suggestions = const [];
      _loading = false;
    });
  }

  void _setQuery(String kind, String term, int start, int end) {
    final q = _TagQuery(kind, term, start, end);
    final same = _query != null &&
        _query!.kind == q.kind &&
        _query!.term == q.term;
    _query = q;
    if (same && _suggestions.isNotEmpty) {
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), _fetch);
    setState(() {});
  }

  Future<void> _fetch() async {
    final q = _query;
    if (q == null || !mounted) return;
    final id = ++_reqId;
    setState(() => _loading = true);
    try {
      final sb = Supabase.instance.client;
      List<VTagSuggestion> out;
      if (q.kind == '@') {
        final safe = q.term.replaceAll(RegExp(r'[^A-Za-z0-9_.]'), '');
        final rows = await sb
            .from('profiles')
            .select(
                'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
            .or('username.ilike.*$safe*,display_name.ilike.*$safe*')
            .limit(8);
        out = [
          for (final r in rows)
            VTagSuggestion(
              insert: '@${(r['username'] ?? '').toString()}',
              label: (r['display_name'] ?? r['username'] ?? '').toString(),
              sublabel: '@${(r['username'] ?? '').toString()}',
              avatarUrl: r['avatar_url']?.toString(),
              verified: verifiedBadgeFor(Map<String, dynamic>.from(r),
                      size: 12) !=
                  null,
            )
        ];
      } else {
        final safe = q.term.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '');
        final res = await sb.rpc('v_search_hashtags', params: {
          'p_prefix': safe,
          'p_limit': 8,
        });
        final rows = res is List ? res : const [];
        out = [
          for (final r in rows)
            VTagSuggestion(
              insert: '#${r['tag']}',
              label: '#${r['tag']}',
              sublabel: _fmtCount(r['post_count']),
              isHashtag: true,
            )
        ];
      }
      if (!mounted || id != _reqId) return;
      setState(() {
        _suggestions = out;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || id != _reqId) return;
      setState(() {
        _suggestions = const [];
        _loading = false;
      });
    }
  }

  String _fmtCount(dynamic raw) {
    final n = raw is num ? raw.toInt() : int.tryParse('$raw') ?? 0;
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M posts';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K posts';
    return '$n ${n == 1 ? 'post' : 'posts'}';
  }

  void _insert(VTagSuggestion s) {
    final q = _query;
    if (q == null) return;
    final text = widget.controller.text;
    final start = q.start.clamp(0, text.length);
    final end = q.end.clamp(start, text.length);
    final before = text.substring(0, start);
    var after = text.substring(end);
    if (after.startsWith(' ')) after = after.substring(1);
    final ins = '${s.insert} ';
    final newText = before + ins + after;
    widget.controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: before.length + ins.length),
    );
    _debounce?.cancel();
    _reqId++;
    setState(() {
      _query = null;
      _suggestions = const [];
      _loading = false;
    });
    widget.onChanged?.call(newText);
  }

  Widget _chip(VTagSuggestion s) {
    final badge = s.verified
        ? const Padding(
            padding: EdgeInsets.only(left: 3),
            child: Icon(Icons.verified, color: Color(0xFF4DA3FF), size: 13),
          )
        : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _insert(s),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: _chipBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _chipBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (s.isHashtag)
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFF1D2027),
                  shape: BoxShape.circle,
                ),
                child: const Text('#',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    )),
              )
            else
              ClipOval(
                child: Container(
                  width: 28,
                  height: 28,
                  color: const Color(0xFF1C1C1C),
                  child: (s.avatarUrl != null && s.avatarUrl!.isNotEmpty)
                      ? Image.network(
                          s.avatarUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (c, e, st) =>
                              const Icon(Icons.person, color: _grey, size: 15),
                        )
                      : const Icon(Icons.person, color: _grey, size: 15),
                ),
              ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          s.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (badge != null) badge,
                    ],
                  ),
                  if (s.sublabel != null)
                    Text(
                      s.sublabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _grey, fontSize: 11),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _strip() {
    if (_query == null) return const SizedBox.shrink();
    if (_suggestions.isEmpty && !_loading) return const SizedBox.shrink();
    return SizedBox(
      height: 54,
      child: _loading && _suggestions.isEmpty
          ? const Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white54),
              ),
            )
          : ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              itemCount: _suggestions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => _chip(_suggestions[i]),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      maxLength: widget.maxLength,
      cursorColor: widget.cursorColor,
      style: widget.style,
      decoration: widget.decoration,
      buildCounter: widget.buildCounter,
      textInputAction: widget.textInputAction,
      keyboardType: widget.keyboardType,
      onChanged: (v) {
        widget.onChanged?.call(v);
        _handleChange();
      },
    );

    final strip = _strip();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.stripPlacement == VTagStripPlacement.above) strip,
        field,
        if (widget.stripPlacement == VTagStripPlacement.below) strip,
      ],
    );
  }
}