import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'verified_badge.dart';

const _bg = Color(0xFF000000);
const _card = Color(0xFF111111);
const _card2 = Color(0xFF161616);
const _border = Color(0xFF242424);
const _grey = Color(0xFF8A8A8A);
const _ok = Color(0xFF3DDC84);
const _warn = Color(0xFFE0A24A);

class PremiumPlan {
  final String code;
  final String label;
  final double displayAmount;
  final String symbol;
  final double ngnEquivalent;
  const PremiumPlan({
    required this.code,
    required this.label,
    required this.displayAmount,
    required this.symbol,
    required this.ngnEquivalent,
  });
}

const List<PremiumPlan> _plans = [
  PremiumPlan(
    code: 'USD',
    label: 'USD',
    displayAmount: 1.50,
    symbol: '\$',
    ngnEquivalent: 2000,
  ),
  PremiumPlan(
    code: 'NGN',
    label: 'NGN',
    displayAmount: 2000,
    symbol: '₦',
    ngnEquivalent: 2000,
  ),
  PremiumPlan(
    code: 'GBP',
    label: 'GBP',
    displayAmount: 1.20,
    symbol: '£',
    ngnEquivalent: 2000,
  ),
  PremiumPlan(
    code: 'EUR',
    label: 'EUR',
    displayAmount: 1.40,
    symbol: '€',
    ngnEquivalent: 2000,
  ),
];

class VPremiumScreen extends StatefulWidget {
  const VPremiumScreen({super.key});

  @override
  State<VPremiumScreen> createState() => _VPremiumScreenState();
}

class _VPremiumScreenState extends State<VPremiumScreen> {
  final _sb = Supabase.instance.client;

  bool _loading = true;
  int _step = 0; // 0 Overview, 1 Checkout, 2 Activated, 3 Subscription
  int _planIndex = 0;
  int _paymentMethod = 0; // 0 Card, 1 Paystack, 2 GPay/Apple Pay
  bool _processing = false;

  Map<String, dynamic> _profile = {};
  Map<String, dynamic>? _latestPurchase;

  PremiumPlan get _plan => _plans[_planIndex];

  String get _me => _sb.auth.currentUser?.id ?? '';

  bool get _isActivePremium {
    if (_profile['is_premium'] != true) return false;
    final raw = _profile['premium_until']?.toString();
    if (raw == null) return false;
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return false;
    return dt.isAfter(DateTime.now());
  }

  bool get _autoRenew => _profile['premium_auto_renew'] != false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ));
  }

  Future<void> _load() async {
    try {
      if (_me.isEmpty) {
        if (mounted) setState(() => _loading = false);
        return;
      }

      final p = await _sb
          .from('profiles')
          .select(
            'id, username, display_name, avatar_url, banner_url, country, '
            'is_verified, account_type, verified_at, paid_verified_until, '
            'is_premium, premium_until, premium_auto_renew, premium_currency, '
            'premium_animated_avatar_url, premium_rage_bait_block',
          )
          .eq('id', _me)
          .maybeSingle();

      Map<String, dynamic>? purchase;
      try {
        final rows = await _sb
            .from('purchases')
            .select()
            .eq('user_id', _me)
            .eq('product_code', 'v_premium_monthly')
            .order('created_at', ascending: false)
            .limit(1);
        if (rows.isNotEmpty) {
          purchase = Map<String, dynamic>.from(rows.first as Map);
        }
      } catch (_) {}

      if (!mounted) return;
      final prof = p != null ? Map<String, dynamic>.from(p as Map) : <String, dynamic>{};

      // Sync currency selector from saved premium currency if valid
      int idx = _planIndex;
      final cur = (prof['premium_currency'] ?? '').toString().toUpperCase();
      final found = _plans.indexWhere((e) => e.code == cur);
      if (found >= 0) idx = found;

      final active = prof['is_premium'] == true &&
          prof['premium_until'] != null &&
          (DateTime.tryParse(prof['premium_until'].toString())?.isAfter(DateTime.now()) ??
              false);

      setState(() {
        _profile = prof;
        _latestPurchase = purchase;
        _planIndex = idx;
        if (active) {
          _step = 3;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _toast('Could not load Premium status');
    }
  }

  String _formatDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  String _priceLabel(PremiumPlan plan, {bool withPerMonth = false}) {
    final numStr = plan.code == 'NGN'
        ? '${plan.displayAmount.toStringAsFixed(0)} ${plan.code}'
        : '${plan.symbol}${plan.displayAmount.toStringAsFixed(2)} ${plan.code}';
    return withPerMonth ? '$numStr/mo' : numStr;
  }

  String _amountShort(PremiumPlan plan) {
    if (plan.code == 'NGN') {
      return '${plan.symbol}${plan.displayAmount.toStringAsFixed(0)}';
    }
    return '${plan.symbol}${plan.displayAmount.toStringAsFixed(2)}';
  }

  String _nextChargeDate() {
    final base = DateTime.now();
    return _formatDate(DateTime(base.year, base.month + 1, base.day));
  }

  String _premiumUntilLabel() {
    final raw = _profile['premium_until']?.toString();
    final dt = raw != null ? DateTime.tryParse(raw)?.toLocal() : null;
    if (dt == null) return _nextChargeDate();
    return _formatDate(dt);
  }

  Future<void> _confirmCheckout() async {
    if (_processing) return;
    setState(() => _processing = true);

    final methodLabel = _paymentMethod == 0
        ? 'card'
        : _paymentMethod == 1
            ? 'paystack_transfer'
            : 'express_wallet';

    try {
      await _sb.rpc('activate_v_premium_now', params: {
        'p_currency': _plan.code,
        'p_display_amount': _plan.displayAmount,
        'p_amount_ngn': _plan.ngnEquivalent,
        'p_method': methodLabel,
      });

      await _load();
      if (!mounted) return;
      setState(() {
        _processing = false;
        _step = 2;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _processing = false);
      _toast('Could not activate Premium. Try again.');
    }
  }

  Future<void> _cancelPremium() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card2,
        title: const Text('Cancel subscription?',
            style: TextStyle(color: Colors.white, fontSize: 18)),
        content: Text(
          'Auto-renewal will stop. Your Premium stays active until ${_premiumUntilLabel()}.',
          style: const TextStyle(color: _grey, height: 1.35),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Premium', style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel Auto-Renew', style: TextStyle(color: Color(0xFFF43F5E))),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await _sb.rpc('cancel_v_premium');
      await _load();
      _toast('Auto-renewal cancelled');
    } catch (_) {
      _toast('Could not cancel. Try again.');
    }
  }

  Future<void> _resumePremium() async {
    try {
      await _sb.rpc('resume_v_premium');
      await _load();
      _toast('Auto-renewal resumed');
    } catch (_) {
      _toast('Could not resume. Try again.');
    }
  }

  Future<void> _uploadPremiumBanner() async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    try {
      final ext = x.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
      final path = '$_me/premium_banner_${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _sb.storage.from('banners').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
            ),
          );
      final url = _sb.storage.from('banners').getPublicUrl(path);
      await _sb.from('profiles').update({'banner_url': url}).eq('id', _me);
      await _load();
      _toast('Custom banner updated');
    } catch (_) {
      _toast('Could not upload banner');
    }
  }

  Future<void> _setAnimatedAvatar() async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 85,
    );
    if (x == null) return;
    final Uint8List bytes = await x.readAsBytes();
    try {
      final ext = x.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
      final path = '$_me/premium_avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _sb.storage.from('avatars').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
            ),
          );
      final url = _sb.storage.from('avatars').getPublicUrl(path);
      await _sb
          .from('profiles')
          .update({'premium_animated_avatar_url': url}).eq('id', _me);
      await _load();
      _toast('5s animated avatar set');
    } catch (_) {
      _toast('Could not update animated avatar');
    }
  }

  Future<void> _toggleRageBait(bool value) async {
    setState(() {
      _profile['premium_rage_bait_block'] = value;
    });
    try {
      await _sb
          .from('profiles')
          .update({'premium_rage_bait_block': value}).eq('id', _me);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _profile['premium_rage_bait_block'] = !value;
      });
      _toast('Could not update Rage Bait Block');
    }
  }

  void _showReceipt() {
    final p = _latestPurchase;
    final ref = (p?['reference'] ?? 'VP-PENDING').toString();
    final rawDate = p?['created_at']?.toString();
    final dt = rawDate != null ? DateTime.tryParse(rawDate)?.toLocal() : null;
    final dateStr = dt != null ? _formatDate(dt) : _formatDate(DateTime.now());
    final meta = (p?['metadata'] as Map?) ?? const {};
    final cur = (meta['currency'] ?? _plan.code).toString();
    final amt = meta['display_amount'] ?? _plan.displayAmount;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card2,
        title: const Text('Latest Receipt',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Receipt: $ref', style: const TextStyle(color: Colors.white, fontSize: 13)),
            const SizedBox(height: 6),
            Text('Date: $dateStr', style: const TextStyle(color: _grey, fontSize: 13)),
            const SizedBox(height: 6),
            const Text('Plan: V Premium Monthly', style: TextStyle(color: Colors.white, fontSize: 13)),
            const SizedBox(height: 6),
            Text('Amount: $amt $cur', style: const TextStyle(color: Colors.white, fontSize: 13)),
            const SizedBox(height: 6),
            const Text('Status: Paid', style: TextStyle(color: _ok, fontSize: 13)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text('V',
                  style: TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w800,
                      fontSize: 14)),
            ),
            const SizedBox(width: 8),
            const Text('V Premium',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : IndexedStack(
              index: _step,
              children: [
                _buildOverview(),
                _buildCheckout(),
                _buildActivated(),
                _buildSubscription(),
              ],
            ),
    );
  }

  Widget _currencyBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _plans.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _planIndex = i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: _planIndex == i ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${_amountShort(_plans[i])} ${_plans[i].code}',
                    style: TextStyle(
                      color: _planIndex == i ? Colors.black : _grey,
                      fontSize: 11,
                      fontWeight: _planIndex == i ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _featureRow(IconData icon, String title, String sub) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A1A),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _border),
            ),
            child: Icon(icon, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(sub, style: const TextStyle(color: _grey, fontSize: 11.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverview() {
    const comingSoon = [
      'Profile Themes',
      'Animated Username',
      'Profile Analytics',
      'Custom Profile Link',
      'Scheduled Posts',
      'Chat Customization',
      'Advanced Collections',
      'Profile Showcase',
      'Advanced Notifications',
      'Profile Status Effects',
    ];

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _currencyBar(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _border),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.diamond_outlined, color: Colors.white, size: 14),
                    SizedBox(width: 6),
                    Text('V PREMIUM',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Elevate your profile',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 25,
                                fontWeight: FontWeight.w700)),
                        SizedBox(height: 4),
                        Text('Minimal, optional tools built for V members.',
                            style: TextStyle(color: _grey, fontSize: 13)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_amountShort(_plan),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w700)),
                      const Text('per month',
                          style: TextStyle(color: _grey, fontSize: 11.5)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _border),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, color: _grey, size: 18),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Optional. Separate from Official Verification. The Legendary Badge identifies Premium members only.',
                        style: TextStyle(color: _grey, fontSize: 12, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text('6 CORE FEATURES',
                  style: TextStyle(
                      color: _grey,
                      fontSize: 11.5,
                      letterSpacing: 1.0,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _border),
                ),
                child: Column(
                  children: [
                    _featureRow(Icons.image_outlined, 'Custom Profile Banner',
                        'Personalize your profile header area.'),
                    const Divider(color: _border, height: 1),
                    _featureRow(Icons.video_collection_outlined,
                        '5-Second Animated Profile Picture',
                        'Looping avatar up to 5 seconds long.'),
                    const Divider(color: _border, height: 1),
                    _featureRow(Icons.shield_outlined, 'Rage Bait Block',
                        'Filter out rage-bait posts & interactions.'),
                    const Divider(color: _border, height: 1),
                    _featureRow(Icons.visibility_outlined, 'Profile Viewers',
                        'See who viewed your profile (privacy-aware).'),
                    const Divider(color: _border, height: 1),
                    _featureRow(Icons.workspace_premium_outlined, 'Legendary Badge',
                        'Exclusive Premium membership identifier.'),
                    const Divider(color: _border, height: 1),
                    _featureRow(Icons.auto_awesome_outlined, 'Early Access',
                        'Try selected new V features first.'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                  backgroundColor: _card,
                  collapsedBackgroundColor: _card,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: _border)),
                  collapsedShape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: _border)),
                  iconColor: Colors.white,
                  collapsedIconColor: _grey,
                  title: Row(
                    children: [
                      const Text('Coming Soon / Proposed',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(width: 8),
                      Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1F1F1F),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text('10 ideas',
                            style: TextStyle(color: _grey, fontSize: 10)),
                      ),
                    ],
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Optional proposals pending approval — not confirmed launch features:',
                            style: TextStyle(color: _grey, fontSize: 11.5, height: 1.35),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final item in comingSoon)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1A1A1A),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: _border),
                                  ),
                                  child: Text(item,
                                      style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 11.5)),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => setState(() => _step = 1),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Subscribe for ${_priceLabel(_plan, withPerMonth: true)}',
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_forward, size: 18),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Center(
                child: Text('Auto-renews monthly • Cancel anytime',
                    style: TextStyle(color: _grey, fontSize: 11.5)),
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ],
    );
  }

  Widget _paymentOption(int index, IconData icon, String title, String sub) {
    final selected = _paymentMethod == index;
    return GestureDetector(
      onTap: () => setState(() => _paymentMethod = index),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selected ? Colors.white : _border,
              width: selected ? 1.4 : 1),
        ),
        child: Row(
          children: [
            Icon(icon, color: Colors.white, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(color: _grey, fontSize: 11.5)),
                ],
              ),
            ),
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? Colors.white : _grey,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCheckout() {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _currencyBar(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _step = 0),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: _card,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _border),
                      ),
                      child: const Icon(Icons.arrow_back, color: Colors.white, size: 18),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Checkout',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700)),
                      Text('Confirm your V Premium subscription',
                          style: TextStyle(color: _grey, fontSize: 12.5)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _border),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.diamond_outlined,
                              color: Colors.black, size: 22),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('V Premium Monthly',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600)),
                              Text('All 6 core features included',
                                  style: TextStyle(color: _grey, fontSize: 11.5)),
                            ],
                          ),
                        ),
                        Text(_amountShort(_plan),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const Divider(color: _border, height: 28),
                    _summaryRow('Billing cycle', 'Monthly (Auto-Renewal)'),
                    const SizedBox(height: 8),
                    _summaryRow('Next charge', _nextChargeDate()),
                    const SizedBox(height: 8),
                    _summaryRow('Currency', _plan.code),
                    const Divider(color: _border, height: 28),
                    Row(
                      children: [
                        const Text('Total due today',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700)),
                        const Spacer(),
                        Text(_amountShort(_plan),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.sync, color: _grey, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Auto-renews at ${_priceLabel(_plan)}/mo until canceled. Cancel anytime in Subscription Management.',
                        style: const TextStyle(color: _grey, fontSize: 11.5, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text('PAYMENT METHOD',
                  style: TextStyle(
                      color: _grey,
                      fontSize: 11.5,
                      letterSpacing: 1.0,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              _paymentOption(0, Icons.credit_card, 'Debit / Credit Card',
                  'Visa, Mastercard, Verve'),
              _paymentOption(1, Icons.account_balance, 'Paystack / Bank Transfer',
                  'Instant local confirmation'),
              _paymentOption(2, Icons.phone_iphone, 'Google Pay / Apple Pay',
                  'Express one-tap checkout'),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _processing ? null : _confirmCheckout,
                  child: _processing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.black),
                        )
                      : Text('Confirm Payment • ${_amountShort(_plan)}',
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value) {
    return Row(
      children: [
        Text(label, style: const TextStyle(color: _grey, fontSize: 12.5)),
        const Spacer(),
        Text(value,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _quickSetupCard({
    required bool done,
    required IconData leading,
    required IconData trailing,
    required String title,
    required String sub,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            Icon(
              done ? Icons.check_box_rounded : Icons.check_box_outline_blank,
              color: done ? Colors.white : _grey,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(color: _grey, fontSize: 11.5)),
                ],
              ),
            ),
            Icon(trailing, color: _grey, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildActivated() {
    final display = (_profile['display_name'] ??
            _profile['username'] ??
            'V member')
        .toString();
    final username = (_profile['username'] ?? 'member').toString();
    final country = (_profile['country'] ?? '').toString();
    final bannerUrl = (_profile['banner_url'] ?? '').toString();
    final rageBait = _profile['premium_rage_bait_block'] == true;
    final hasAnimAvatar =
        (_profile['premium_animated_avatar_url'] ?? '').toString().isNotEmpty;
    final isVerified = _profile['is_verified'] == true;
    final isOfficial = _profile['account_type']?.toString() == 'official';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
      children: [
        Center(
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border),
            ),
            child: const Icon(Icons.workspace_premium_outlined,
                color: Colors.white, size: 24),
          ),
        ),
        const SizedBox(height: 12),
        const Center(
          child: Text('V Premium Activated',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 4),
        const Center(
          child: Text('Your Legendary Badge is now live on your profile.',
              style: TextStyle(color: _grey, fontSize: 13)),
        ),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  Container(
                    height: 100,
                    width: double.infinity,
                    color: const Color(0xFF1C1C1C),
                    child: bannerUrl.startsWith('http')
                        ? Image.network(bannerUrl, fit: BoxFit.cover)
                        : null,
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Text(
                        bannerUrl.startsWith('http')
                            ? 'Custom banner'
                            : 'Default matte banner',
                        style: const TextStyle(color: Colors.white, fontSize: 10),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(display,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700)),
                              ),
                              if (isVerified) ...[
                                const SizedBox(width: 5),
                                if (isOfficial)
                                  const VerifiedBadge(size: 16)
                                else
                                  const Icon(Icons.verified,
                                      color: Color(0xFF4F8FE8), size: 16),
                              ],
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.diamond_outlined,
                                  color: Colors.black, size: 12),
                              SizedBox(width: 4),
                              Text('LEGENDARY',
                                  style: TextStyle(
                                      color: Colors.black,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '@$username${country.isNotEmpty ? ' • $country' : ''}',
                      style: const TextStyle(color: _grey, fontSize: 12.5),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A1A1A),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: _border),
                          ),
                          child: Text(
                            'Rage Bait Block: ${rageBait ? 'On' : 'Off'}',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 11),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1A1A1A),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: _border),
                          ),
                          child: Text(
                            'Avatar: ${hasAnimAvatar ? '5s Animated' : 'Static'}',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text('QUICK SETUP',
            style: TextStyle(
                color: _grey,
                fontSize: 11.5,
                letterSpacing: 1.0,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        _quickSetupCard(
          done: bannerUrl.startsWith('http'),
          leading: Icons.image_outlined,
          trailing: Icons.image_outlined,
          title: 'Upload Custom Banner',
          sub: 'Apply matte carbon header texture',
          onTap: _uploadPremiumBanner,
        ),
        _quickSetupCard(
          done: hasAnimAvatar,
          leading: Icons.video_collection_outlined,
          trailing: Icons.video_collection_outlined,
          title: 'Set 5s Animated Avatar',
          sub: 'Preview looping profile ring',
          onTap: _setAnimatedAvatar,
        ),
        _quickSetupCard(
          done: rageBait,
          leading: Icons.shield_outlined,
          trailing: Icons.shield_outlined,
          title: 'Toggle Rage Bait Block',
          sub: 'Hide engagement-bait interactions',
          onTap: () => _toggleRageBait(!rageBait),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => setState(() => _step = 3),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Manage Subscription',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                SizedBox(width: 8),
                Icon(Icons.arrow_forward, size: 18),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSubscription() {
    final active = _isActivePremium;
    final autoRenew = _autoRenew;
    final p = _latestPurchase;
    final ref = (p?['reference'] ?? 'VP-2026-1225').toString();
    final rawDate = p?['created_at']?.toString();
    final dt = rawDate != null ? DateTime.tryParse(rawDate)?.toLocal() : null;
    final dateStr = dt != null ? _formatDate(dt) : _formatDate(DateTime.now());
    final meta = (p?['metadata'] as Map?) ?? const {};
    final methodRaw = (meta['method'] ?? 'card').toString();
    final methodLabel = methodRaw == 'paystack_transfer'
        ? 'Paystack / Bank Transfer'
        : methodRaw == 'express_wallet'
            ? 'Google Pay / Apple Pay'
            : 'Card •••• 4821';

    final savedPlanIdx =
        _plans.indexWhere((e) => e.code == (_profile['premium_currency'] ?? 'USD'));
    final displayPlan = savedPlanIdx >= 0 ? _plans[savedPlanIdx] : _plan;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
      children: [
        Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Subscription',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700)),
                  SizedBox(height: 2),
                  Text('Manage your V Premium membership',
                      style: TextStyle(color: _grey, fontSize: 12.5)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: active ? _ok : _warn,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    active ? (autoRenew ? 'Active' : 'Cancelled') : 'Inactive',
                    style: const TextStyle(color: Colors.white, fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A1A),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _border),
                    ),
                    child: const Icon(Icons.diamond_outlined,
                        color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('V Premium',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600)),
                        Text(
                          '${_amountShort(displayPlan)} / month',
                          style: const TextStyle(color: _grey, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => _step = 0),
                    child: const Text('View perks',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            decoration: TextDecoration.underline)),
                  ),
                ],
              ),
              const Divider(color: _border, height: 28),
              _summaryRow('Next billing date', _premiumUntilLabel()),
              const SizedBox(height: 8),
              _summaryRow('Payment method', methodLabel),
              const SizedBox(height: 8),
              _summaryRow('Verification status', 'Separate from Official'),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text('LATEST RECEIPT',
            style: TextStyle(
                color: _grey,
                fontSize: 11.5,
                letterSpacing: 1.0,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Text('#$ref',
                      style: const TextStyle(color: _grey, fontSize: 12)),
                  const Spacer(),
                  Text(dateStr,
                      style: const TextStyle(color: _grey, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(
                    child: Text('V Premium Monthly',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600)),
                  ),
                  Text(_amountShort(displayPlan),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700)),
                ],
              ),
              const Divider(color: _border, height: 24),
              Row(
                children: [
                  const Text('Paid',
                      style: TextStyle(
                          color: _ok,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600)),
                  const Spacer(),
                  GestureDetector(
                    onTap: _showReceipt,
                    child: const Row(
                      children: [
                        Icon(Icons.download_outlined,
                            color: Colors.white, size: 15),
                        SizedBox(width: 5),
                        Text('Download PDF',
                            style: TextStyle(color: Colors.white, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border),
          ),
          child: Column(
            children: [
              ListTile(
                onTap: () => setState(() => _step = 2),
                title: const Center(
                  child: Text('Customize Profile Setup',
                      style: TextStyle(color: Colors.white, fontSize: 14)),
                ),
              ),
              const Divider(color: _border, height: 1),
              ListTile(
                onTap: autoRenew ? _cancelPremium : _resumePremium,
                title: Center(
                  child: Text(
                    autoRenew ? 'Cancel Subscription' : 'Resume Auto-Renewal',
                    style: TextStyle(
                      color: autoRenew ? _grey : _ok,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}