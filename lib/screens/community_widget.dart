import 'dart:typed_data';

import 'package:flutter/material.dart';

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
