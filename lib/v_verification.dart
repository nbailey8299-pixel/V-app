import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'screens/verified_badge.dart';

class VVerification {
  VVerification._();

  static bool isActive(Map? profile) => isProfileVerifiedActive(profile);

  static bool canPostVideo(Map? profile) => isProfileVerifiedActive(profile);

  static Future<Map<String, dynamic>> benefits({String? uid}) async {
    final sb = Supabase.instance.client;
    try {
      final res = await sb.rpc('profile_benefits', params: {'p_uid': uid});
      if (res is Map) return Map<String, dynamic>.from(res);
    } catch (_) {}
    return <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> startPaidVerification() async {
    final sb = Supabase.instance.client;
    final res = await sb.rpc('request_paid_verification');
    if (res is Map) return Map<String, dynamic>.from(res);
    return <String, dynamic>{};
  }

  static Future<void> submitReference(String reference) async {
    final sb = Supabase.instance.client;
    await sb.rpc('submit_payment_reference', params: {'p_reference': reference});
  }

  static Future<double> productPrice(String code) async {
    final sb = Supabase.instance.client;
    try {
      final res = await sb.rpc('product_price_for_user', params: {'p_code': code});
      return double.tryParse('$res') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> showPaidVerificationSheet(BuildContext context) async {
    final refCtrl = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0F121B),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, set) {
          bool busy = false;
          String? reference;

          Future<void> pay() async {
            if (busy) return;
            set(() => busy = true);
            try {
              final data = await startPaidVerification();
              final url = data['payment_url']?.toString() ?? '';
              final ref = data['reference']?.toString() ?? '';
              if (url.isNotEmpty) {
                await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
              }
              set(() {
                reference = ref;
                busy = false;
              });
            } catch (e) {
              set(() => busy = false);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Could not start payment: $e')),
                );
              }
            }
          }

          Future<void> confirm() async {
            final r = refCtrl.text.trim().isEmpty ? (reference ?? '') : refCtrl.text.trim();
            if (r.isEmpty) return;
            try {
              await submitReference(r);
              if (context.mounted) {
                Navigator.pop(sheet);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Reference submitted. Verification activates once payment is confirmed.')),
                );
              }
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Could not submit reference: $e')),
                );
              }
            }
          }

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + MediaQuery.of(sheet).viewInsets.bottom),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Paid Verification',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  const Text(
                    'Unlocks badge, video posting, top comments/search, video boost, trade trust, no ads and premium discounts.',
                    style: TextStyle(color: Color(0xFF8A8A8A), fontSize: 12.5, height: 1.35),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: busy ? null : pay,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF6D5DF6),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 46),
                    ),
                    child: busy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Pay with Paystack'),
                  ),
                  if (reference != null) ...[
                    const SizedBox(height: 10),
                    Text('Reference: $reference', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: refCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Paste payment reference',
                        hintStyle: const TextStyle(color: Color(0xFF8A8A8A)),
                        filled: true,
                        fillColor: const Color(0xFF161B26),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: confirm,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 44),
                        side: const BorderSide(color: Color(0xFF2B3046)),
                      ),
                      child: const Text("I've paid — submit reference"),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}