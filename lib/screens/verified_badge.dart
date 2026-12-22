import 'package:flutter/material.dart';

const _verifiedBlue = Color(0xFF4F8FE8);

/// True if profile has an active blue badge:
/// - Official account (account_type == 'official')
/// - Paid / normal verified (is_verified == true or paid_verified_until in future)
bool isProfileVerifiedActive(Map? p) {
  if (p == null) return false;

  final dueRaw = p['paid_verified_until'];
  if (dueRaw != null && dueRaw.toString().isNotEmpty) {
    final due = DateTime.tryParse(dueRaw.toString());
    if (due != null) {
      return due.toUtc().isAfter(DateTime.now().toUtc());
    }
  }

  final type = (p['account_type'] ?? '').toString().toLowerCase();
  final verified = p['is_verified'] == true;
  return type == 'official' || verified;
}

Widget? verifiedBadgeFor(Map? profile, {double size = 15}) {
  if (!isProfileVerifiedActive(profile)) return null;
  return VerifiedBadge(size: size);
}

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 15});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.verified_rounded, color: _verifiedBlue, size: size),
          Icon(Icons.check_rounded, color: Colors.black, size: size * 0.55),
        ],
      ),
    );
  }
}