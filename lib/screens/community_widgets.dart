import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const kCommAccent = Color(0xFF2DD4BF);
const kCommAccentSoft = Color(0x332DD4BF);

/// Rounded-square avatar (groups use a circle, so they never look alike).
class CommunityAvatar extends StatelessWidget {
  const CommunityAvatar({super.key, this.url, this.bytes, this.size = 52});

  final String? url;
  final Uint8List? bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = Center(
      child: Icon(Icons.hub_rounded, color: kCommAccent, size: size * 0.5),
    );

    Widget inner = icon;
    if (bytes != null) {
      inner = Image.memory(bytes!, width: size, height: size, fit: BoxFit.cover);
    } else if (url != null && url!.isNotEmpty) {
      inner = Image.network(
        url!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (c, e, s) => icon,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.3),
      child: SizedBox(
        width: size,
        height: size,
        child: ColoredBox(color: const Color(0xFF10201F), child: inner),
      ),
    );
  }
}

/// Banner whose bottom fades into the black background.
class CommunityBanner extends StatelessWidget {
  const CommunityBanner({super.key, this.url, this.bytes, this.height = 210});

  final String? url;
  final Uint8List? bytes;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0A2E2C), Color(0xFF0B1F3F)],
              ),
            ),
          ),
          if (bytes != null)
            Image.memory(bytes!, fit: BoxFit.cover)
          else if (url != null && url!.isNotEmpty)
            Image.network(
              url!,
              fit: BoxFit.cover,
              errorBuilder: (c, e, s) => const SizedBox.shrink(),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.4, 1],
                colors: [Colors.transparent, Colors.transparent, Colors.black],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 18});
  final double size;

  @override
  Widget build(BuildContext context) =>
      Icon(Icons.verified, size: size, color: const Color(0xFF3B9BFF));
}

/// 1200 -> 1.2K, 3400000 -> 3.4M
String fmtCount(int n) {
  if (n < 1000) return '$n';
  final big = n >= 1000000;
  final v = big ? n / 1000000 : n / 1000;
  var s = v.toStringAsFixed(1);
  if (s.endsWith('.0')) s = s.substring(0, s.length - 2);
  return '$s${big ? 'M' : 'K'}';
}


/// Fires [onHold] after the finger stays down for [duration] (default 2s).
/// A normal tap still works. [onDown] runs on every touch start.
class HoldDetector extends StatefulWidget {
  const HoldDetector({
    super.key,
    required this.child,
    required this.onHold,
    this.onDown,
    this.duration = const Duration(seconds: 2),
  });

  final Widget child;
  final VoidCallback onHold;
  final VoidCallback? onDown;
  final Duration duration;

  @override
  State<HoldDetector> createState() => _HoldDetectorState();
}

class _HoldDetectorState extends State<HoldDetector> {
  Timer? _t;
  Offset? _start;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (e) {
        widget.onDown?.call();
        _start = e.position;
        _t?.cancel();
        _t = Timer(widget.duration, () {
          HapticFeedback.mediumImpact();
          widget.onHold();
        });
      },
      onPointerMove: (e) {
        final s = _start;
        if (s != null && (e.position - s).distance > 14) _t?.cancel();
      },
      onPointerUp: (_) => _t?.cancel(),
      onPointerCancel: (_) => _t?.cancel(),
      child: widget.child,
    );
  }
}
