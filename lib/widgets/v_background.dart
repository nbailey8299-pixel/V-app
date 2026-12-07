import 'package:flutter/material.dart';

import '../style.dart';

/// Plain pure-black background (the green streaks were removed).
class VBackground extends StatelessWidget {
  const VBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(color: VColors.background, child: child);
  }
}
