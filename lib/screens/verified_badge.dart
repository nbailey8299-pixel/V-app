import 'package:flutter/material.dart';

/// ONE badge for every verified account everywhere:
/// Home, Profile, Comments, Search, Chat, Group, Community.
/// Matches the Community info badge look (blue seal with black tick).
const vVerifiedBlue = Color(0xFF3B9BFF);

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({
    super.key,
    this.size = 15,
  });

  final double size;

  @override
  Widget build(BuildContext context) =>
      Icon(Icons.verified, size: size, color: vVerifiedBlue);
}

Widget? verifiedBadgeFor(
  Map? profile, {
  double size = 15,
  bool officialOnly = false,
}) {
  if (profile == null) return null;

  final isOfficial = profile['account_type'] == 'official';
  if (isOfficial) {
    return VerifiedBadge(size: size);
  }

  if (officialOnly) return null;

  if (profile['is_verified'] == true) {
    return VerifiedBadge(size: size);
  }

  final until = DateTime.tryParse('${profile['paid_verified_until']}');
  if (until != null && until.isAfter(DateTime.now())) {
    return VerifiedBadge(size: size);
  }

  return null;
}