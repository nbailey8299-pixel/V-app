import 'package:flutter/material.dart';

/// ONE badge for every verified account (Official or paid): the same clean
/// blue circle with a white check, on every page. Change the colour here and
/// it changes everywhere.
const vVerifiedBlue = Color(0xFF3B82F6);

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 16});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: vVerifiedBlue,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Icon(
          Icons.check_rounded,
          size: size * 0.78,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// The badge for a profile row, or null when the person is not verified.
/// Official accounts and paid verified accounts both get it.
///   final badge = verifiedBadgeFor(profile, size: 15);
///   if (badge != null) ...[SizedBox(width: 5), badge]
Widget? verifiedBadgeFor(Map? profile, {double size = 16}) {
  if (profile == null) return null;

  if (profile['account_type'] == 'official' || profile['is_verified'] == true) {
    return VerifiedBadge(size: size);
  }

  final until = DateTime.tryParse('${profile['paid_verified_until']}');
  if (until != null && until.isAfter(DateTime.now())) {
    return VerifiedBadge(size: size);
  }

  return null;
}
