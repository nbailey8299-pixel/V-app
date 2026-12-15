import 'package:flutter/material.dart';

/// Two kinds of verification, two colours:
///  - Official (free, approved by V admins, permanent): GREEN
///  - Verified (paid, for normal accounts): BLUE
const vVerifiedGreen = Color(0xFF22C55E);
const vVerifiedBlue = Color(0xFF3B9CFF);

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 16, this.paid = false});

  final double size;

  /// true = the blue badge of a paid, verified normal account.
  final bool paid;

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.verified,
      size: size,
      color: paid ? vVerifiedBlue : vVerifiedGreen,
    );
  }
}

/// The right badge for a profile row, or null when the person has none.
/// Use it everywhere a name is shown, so the colour is the same on every
/// page:
///   final badge = verifiedBadgeFor(profile, size: 15);
///   if (badge != null) ...[SizedBox(width: 5), badge]
Widget? verifiedBadgeFor(Map? profile, {double size = 16}) {
  if (profile == null) return null;

  if (profile['account_type'] == 'official' || profile['is_verified'] == true) {
    return VerifiedBadge(size: size);
  }

  final until = DateTime.tryParse('${profile['paid_verified_until']}');
  if (until != null && until.isAfter(DateTime.now())) {
    return VerifiedBadge(size: size, paid: true);
  }

  return null;
}
