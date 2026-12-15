import 'package:flutter/material.dart';

/// The green tick every Official account gets. One place, so it looks the
/// same on posts, profiles and search.
const vVerifiedGreen = Color(0xFF22C55E);

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 16});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Icon(Icons.verified, size: size, color: vVerifiedGreen);
  }
}
