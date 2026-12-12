import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Opens a photo viewer with a smooth fade and zoom-in.
Future<void> openPhotoViewer(
  BuildContext context,
  List<String> urls, {
  int index = 0,
}) {
  return Navigator.of(context).push(PhotoViewerScreen.route(urls, index: index));
}

/// Photos shown inside the app (never edge to edge): the whole photo is
/// visible in a rounded frame with space around it. Swipe left or right
/// between photos, pinch to zoom, and drag down (or up) to close. The photo
/// follows your finger and goes back to its place if you let go too early.
class PhotoViewerScreen extends StatefulWidget {
  const PhotoViewerScreen({
    super.key,
    required this.urls,
    this.initialIndex = 0,
  });

  final List<String> urls;
  final int initialIndex;

  static Route<void> route(List<String> urls, {int index = 0}) {
    return PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (context, animation, secondary) =>
          PhotoViewerScreen(urls: urls, initialIndex: index),
      transitionsBuilder: (context, animation, secondary, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeIn,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.93, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen>
    with SingleTickerProviderStateMixin {
  late final PageController _pc =
      PageController(initialPage: widget.initialIndex);
  late final List<TransformationController> _tcs = List.generate(
    widget.urls.length,
    (_) => TransformationController(),
  );
  late final List<bool> _zoomed = List.filled(widget.urls.length, false);
  late final AnimationController _back = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  late int _i = widget.initialIndex;
  double _dy = 0;
  bool _dragging = false;
  int _pointers = 0;
  Offset? _start;
  VelocityTracker? _vt;

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < _tcs.length; i++) {
      _tcs[i].addListener(() {
        final z = _tcs[i].value.getMaxScaleOnAxis() > 1.02;
        if (z != _zoomed[i] && mounted) setState(() => _zoomed[i] = z);
      });
    }
  }

  @override
  void dispose() {
    _pc.dispose();
    _back.dispose();
    for (final t in _tcs) {
      t.dispose();
    }
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    _pointers++;
    if (_pointers == 1) {
      _start = e.position;
      _dragging = false;
      _vt = VelocityTracker.withKind(e.kind)
        ..addPosition(e.timeStamp, e.position);
      _back.stop();
    } else {
      _start = null;
      if (_dragging) setState(() => _dragging = false);
      if (_dy != 0) setState(() => _dy = 0);
    }
  }

  void _move(PointerMoveEvent e) {
    if (_pointers != 1 || _start == null || _zoomed[_i]) return;
    _vt?.addPosition(e.timeStamp, e.position);
    final d = e.position - _start!;
    if (!_dragging) {
      if (d.dy.abs() > 14 && d.dy.abs() > d.dx.abs() * 1.4) {
        setState(() => _dragging = true);
      } else {
        return;
      }
    }
    setState(() => _dy = d.dy);
  }

  void _up(PointerEvent e) {
    _pointers = math.max(0, _pointers - 1);
    if (_pointers != 0) return;
    if (!_dragging) return;
    final v = _vt?.getVelocity().pixelsPerSecond.dy ?? 0;
    final far = _dy.abs() > 120 || (v.abs() > 900 && _dy.abs() > 30);
    if (far) {
      Navigator.of(context).maybePop();
    } else {
      _snapBack();
    }
    _start = null;
  }

  void _snapBack() {
    final from = _dy;
    final anim = Tween<double>(begin: from, end: 0).animate(
      CurvedAnimation(parent: _back, curve: Curves.easeOutCubic),
    );
    void tick() {
      if (mounted) setState(() => _dy = anim.value);
    }

    anim.addListener(tick);
    _back.forward(from: 0).whenComplete(() {
      anim.removeListener(tick);
      if (mounted) {
        setState(() {
          _dy = 0;
          _dragging = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final h = size.height;
    // The photo sits in a frame: side space, and never more than about two
    // thirds of the screen height.
    final maxW = size.width - 24;
    final maxH = h * 0.68;
    final progress = (_dy.abs() / (h * 0.35)).clamp(0.0, 1.0);
    final bg = 1.0 - progress * 0.85;
    final scale = 1.0 - progress * 0.18;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: Stack(children: [
          Positioned.fill(
            child: ColoredBox(color: Colors.black.withOpacity(bg)),
          ),
          Transform.translate(
            offset: Offset(0, _dy),
            child: Transform.scale(
              scale: scale,
              child: PageView.builder(
                controller: _pc,
                physics: _dragging || _zoomed[_i]
                    ? const NeverScrollableScrollPhysics()
                    : const PageScrollPhysics(),
                itemCount: widget.urls.length,
                onPageChanged: (i) => setState(() => _i = i),
                itemBuilder: (context, i) => InteractiveViewer(
                  transformationController: _tcs[i],
                  minScale: 1,
                  maxScale: 4,
                  panEnabled: _zoomed[i],
                  child: Center(
                    child: ConstrainedBox(
                      constraints:
                          BoxConstraints(maxWidth: maxW, maxHeight: maxH),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.network(
                          widget.urls[i],
                          fit: BoxFit.contain,
                          loadingBuilder: (context, child, p) => p == null
                              ? child
                              : const SizedBox(
                                  height: 200,
                                  child: Center(
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  ),
                                ),
                          errorBuilder: (context, error, stack) => const Icon(
                              Icons.broken_image_outlined,
                              color: Color(0xFF8A8A8A),
                              size: 48),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Opacity(
            opacity: bg,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon:
                        const Icon(Icons.close, color: Colors.white, size: 28),
                  ),
                  const Spacer(),
                  if (widget.urls.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: Text('${_i + 1} / ${widget.urls.length}',
                          style: const TextStyle(color: Colors.white70)),
                    ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
