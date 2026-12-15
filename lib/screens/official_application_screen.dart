import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1E1E1E);
const _card = Color(0xFF111216);
const _redSoft = Color(0xFFFF6B6B);

const _categories = <String, String>{
  'game_studio': 'Game studio',
  'publisher': 'Publisher',
  'esports': 'Esports org',
  'creator': 'Creator or streamer',
  'brand': 'Brand',
  'other': 'Other',
};

/// Settings > Apply for Official. A normal account sends its organization
/// details and proof. An admin approves or rejects it in the V Admin
/// Dashboard. Nothing here can make an account official by itself.
class OfficialApplicationScreen extends StatefulWidget {
  const OfficialApplicationScreen({super.key});

  @override
  State<OfficialApplicationScreen> createState() =>
      _OfficialApplicationScreenState();
}

class _OfficialApplicationScreenState extends State<OfficialApplicationScreen> {
  final _sb = Supabase.instance.client;

  final _org = TextEditingController();
  final _desc = TextEditingController();
  final _site = TextEditingController();
  final _email = TextEditingController();

  String? _category;
  final List<Uint8List> _proofs = [];

  bool _loading = true;
  bool _sending = false;
  bool _isOfficial = false;
  Map<String, dynamic>? _last;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _org.dispose();
    _desc.dispose();
    _site.dispose();
    _email.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 3),
      ));
  }

  Future<void> _load() async {
    try {
      final uid = _sb.auth.currentUser?.id;
      if (uid == null) return;

      final me = await _sb
          .from('profiles')
          .select('account_type')
          .eq('id', uid)
          .maybeSingle();

      final apps = await _sb
          .from('official_applications')
          .select('id, org_name, status, review_note, created_at')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(1);

      if (!mounted) return;

      setState(() {
        _isOfficial = me?['account_type'] == 'official';
        _last = (apps as List).isEmpty
            ? null
            : Map<String, dynamic>.from(apps.first as Map);
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addProof() async {
    if (_proofs.length >= 3) return;

    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1800,
        imageQuality: 85,
      );
      if (x == null) return;

      final bytes = await x.readAsBytes();
      if (!mounted) return;
      setState(() => _proofs.add(bytes));
    } catch (_) {
      _toast('Could not open your photos.');
    }
  }

  Future<void> _submit() async {
    final org = _org.text.trim();
    final desc = _desc.text.trim();

    if (org.isEmpty) {
      _toast('Enter your organization or brand name');
      return;
    }
    if (_category == null) {
      _toast('Pick a category');
      return;
    }
    if (desc.isEmpty) {
      _toast('Tell us about your organization');
      return;
    }
    if (_proofs.isEmpty) {
      _toast('Add at least one photo as proof');
      return;
    }

    final uid = _sb.auth.currentUser?.id;
    if (uid == null) {
      _toast('Sign in first');
      return;
    }

    setState(() => _sending = true);

    try {
      final paths = <String>[];

      for (var i = 0; i < _proofs.length; i++) {
        final path = '$uid/${DateTime.now().millisecondsSinceEpoch}_$i.jpg';

        await _sb.storage.from('official-proofs').uploadBinary(
              path,
              _proofs[i],
              fileOptions: const FileOptions(contentType: 'image/jpeg'),
            );

        paths.add(path);
      }

      final site = _site.text.trim();
      final email = _email.text.trim();

      await _sb.rpc('submit_official_application', params: {
        'p_org': org,
        'p_category': _category,
        'p_description': desc,
        'p_website': site.isEmpty ? null : site,
        'p_email': email.isEmpty ? null : email,
        'p_proofs': paths,
      });

      _toast('Application sent. We will review it soon.');
      _proofs.clear();
      await _load();
    } on PostgrestException catch (e) {
      _toast(e.message);
    } on StorageException catch (e) {
      _toast('Upload failed: ${e.message}');
    } catch (_) {
      _toast('Could not send your application. Try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ----------------------------------------------------------------- views
  Widget _label(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 20, 2, 8),
        child: Text(
          t,
          style: const TextStyle(color: _grey, fontSize: 12, letterSpacing: 1),
        ),
      );

  Widget _field(
    TextEditingController c,
    String hint, {
    int maxLines = 1,
    int? maxLength,
    TextInputType? type,
  }) {
    return TextField(
      controller: c,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: type,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: _grey, fontSize: 14.5),
        counterStyle: const TextStyle(color: _grey),
        filled: true,
        fillColor: const Color(0xFF1A1A1A),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _infoCard({
    required Widget icon,
    required String title,
    required String body,
    Color? titleColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          icon,
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: titleColor ?? Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _grey, fontSize: 13.5, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _proofGrid() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var i = 0; i < _proofs.length; i++)
          Stack(
            clipBehavior: Clip.none,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  _proofs[i],
                  width: 88,
                  height: 88,
                  fit: BoxFit.cover,
                ),
              ),
              Positioned(
                top: -6,
                right: -6,
                child: GestureDetector(
                  onTap: () => setState(() => _proofs.removeAt(i)),
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: Colors.black,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white38),
                    ),
                    child: const Icon(Icons.close, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        if (_proofs.length < 3)
          GestureDetector(
            onTap: _addProof,
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A1A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF2E2E2E)),
              ),
              child: const Icon(Icons.add_photo_alternate_outlined,
                  color: _grey, size: 28),
            ),
          ),
      ],
    );
  }

  Widget _form() {
    final rejected = _last?['status'] == 'rejected';
    final note = (_last?['review_note'] ?? '').toString().trim();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      children: [
        if (rejected)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0x1AFF6B6B),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x33FF6B6B)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your last application was not approved',
                  style: TextStyle(
                    color: _redSoft,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (note.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    note,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13.5,
                      height: 1.35,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                const Text(
                  'You can fix it and apply again below.',
                  style: TextStyle(color: _grey, fontSize: 13),
                ),
              ],
            ),
          ),
        const Text(
          'Official accounts are for game owners, studios, esports '
          'organizations and other significant people and brands. Tell us '
          'who you are and add proof. Every application is reviewed by V.',
          style: TextStyle(color: _grey, fontSize: 13.5, height: 1.45),
        ),
        _label('ORGANIZATION OR BRAND NAME'),
        _field(_org, 'Your organization or brand', maxLength: 60),
        _label('CATEGORY'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in _categories.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: _category == e.key,
                selectedColor: Colors.white,
                backgroundColor: const Color(0xFF1A1A1A),
                side: BorderSide.none,
                labelStyle: TextStyle(
                  color: _category == e.key ? Colors.black : Colors.white,
                  fontSize: 13,
                ),
                onSelected: (_) => setState(() => _category = e.key),
              ),
          ],
        ),
        _label('ABOUT YOUR ORGANIZATION'),
        _field(
          _desc,
          'What you do, and why you should be Official on V',
          maxLines: 5,
          maxLength: 500,
        ),
        _label('WEBSITE OR OFFICIAL LINK (OPTIONAL)'),
        _field(_site, 'https://', type: TextInputType.url),
        _label('CONTACT EMAIL (OPTIONAL)'),
        _field(_email, 'name@yourorganization.com',
            type: TextInputType.emailAddress),
        _label('PROOF'),
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'Add up to 3 photos, for example a business registration, a '
            'screenshot of your official page, or an ID. Only V admins can '
            'see them.',
            style: TextStyle(color: _grey, fontSize: 12.5, height: 1.4),
          ),
        ),
        _proofGrid(),
        const SizedBox(height: 26),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: _sending ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              disabledBackgroundColor: const Color(0xFF2A2A2A),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: _sending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.black,
                    ),
                  )
                : const Text(
                    'Send application',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    }

    if (_isOfficial) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: _infoCard(
          icon: const VerifiedBadge(size: 44),
          title: 'Your account is Official',
          body: 'Your green badge is permanent. Thank you for being part of V.',
        ),
      );
    }

    if (_last?['status'] == 'pending') {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: _infoCard(
          icon: const Icon(Icons.hourglass_top_rounded,
              color: Colors.white, size: 38),
          title: 'Application under review',
          body: 'You applied as "${_last?['org_name'] ?? ''}". '
              'We will update you here once an admin has decided.',
        ),
      );
    }

    return _form();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Apply for Official',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _line),
        ),
      ),
      body: _body(),
    );
  }
}
