import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Collects how long each post was really on screen and sends it to the
/// server in small batches. The feed algorithm uses it to know which posts
/// strangers actually looked at.
class VImpressions {
  static final Map<String, int> _pending = {};
  static Timer? _timer;
  static bool _observing = false;

  static void add(String postId, int dwellMs) {
    if (dwellMs <= 0) return;

    final cur = _pending[postId] ?? 0;
    if (dwellMs > cur) _pending[postId] = dwellMs;

    _timer ??= Timer.periodic(const Duration(seconds: 12), (_) => flush());

    if (!_observing) {
      _observing = true;
      WidgetsBinding.instance.addObserver(_Observer());
    }
  }

  static Future<void> flush() async {
    if (_pending.isEmpty) return;
    if (Supabase.instance.client.auth.currentUser == null) return;

    final sent = Map<String, int>.from(_pending);
    _pending.clear();

    try {
      await Supabase.instance.client.rpc('log_post_views', params: {
        'p_items': [
          for (final e in sent.entries)
            {'post_id': e.key, 'dwell_ms': e.value, 'source': 'feed'},
        ],
      });
    } catch (_) {
      // keep them for the next try
      sent.forEach((k, v) {
        if (v > (_pending[k] ?? 0)) _pending[k] = v;
      });
      if (_pending.length > 300) _pending.clear();
    }
  }
}

class _Observer extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) VImpressions.flush();
  }
}

/// Wrap a post with this. It counts the time the post is really visible:
/// at least half of it on screen, the Home tab showing, the app in front.
class ImpressionBox extends StatefulWidget {
  const ImpressionBox({
    super.key,
    required this.postId,
    required this.child,
    this.enabled = true,
  });

  final String postId;
  final Widget child;
  final bool enabled;

  @override
  State<ImpressionBox> createState() => _ImpressionBoxState();
}

class _ImpressionBoxState extends State<ImpressionBox> {
  static const _tickMs = 500;

  Timer? _t;
  int _dwell = 0;

  bool _tabOn = true;
  double _screenH = 800;
  ModalRoute<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    if (widget.enabled) {
      _t = Timer.periodic(const Duration(milliseconds: _tickMs), (_) => _tick());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tabOn = TickerMode.of(context);
    _screenH = MediaQuery.of(context).size.height;
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    _t?.cancel();
    if (_dwell > 0) VImpressions.add(widget.postId, _dwell);
    super.dispose();
  }

  void _tick() {
    if (!mounted || !_tabOn) return;

    final route = _route;
    if (route != null && !route.isCurrent) return;

    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;

    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return;

    final h = box.size.height;
    if (h <= 0) return;

    final top = box.localToGlobal(Offset.zero).dy;

    // the part between the top bar and the bottom bar
    final visible = (math.min(top + h, _screenH - 60) - math.max(top, 90))
        .clamp(0.0, h)
        .toDouble();

    if (visible / h >= 0.5 || visible >= _screenH * 0.4) {
      _dwell += _tickMs;
      VImpressions.add(widget.postId, _dwell);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
