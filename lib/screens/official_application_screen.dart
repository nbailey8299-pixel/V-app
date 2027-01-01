// official_application_screen.dart
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1E1E1E);
const _card = Color(0xFF111216);
const _fill = Color(0xFF1A1A1A);
const _redSoft = Color(0xFFFF6B6B);

class _Cat {
  const _Cat(this.id, this.label, this.icon);
  final String id;
  final String label;
  final IconData icon;
}

const _catList = [
  _Cat('game_studio', 'Game studio', Icons.videogame_asset_outlined),
  _Cat('publisher', 'Publisher', Icons.business_center_outlined),
  _Cat('esports', 'Esports org', Icons.emoji_events_outlined),
  _Cat('creator', 'Creator or streamer', Icons.mic_external_on_outlined),
  _Cat('brand', 'Brand', Icons.sell_outlined),
  _Cat('other', 'Other', Icons.more_horiz_rounded),
];

const _isoData =
    "AF:Afghanistan|AL:Albania|DZ:Algeria|AS:American Samoa|AD:Andorra|AO:Angola|AI:Anguilla|AG:Antigua and Barbuda|AR:Argentina|AM:Armenia|AW:Aruba|AU:Australia|AT:Austria|AZ:Azerbaijan|BS:Bahamas|BH:Bahrain|BD:Bangladesh|BB:Barbados|BY:Belarus|BE:Belgium|BZ:Belize|BJ:Benin|BM:Bermuda|BT:Bhutan|BO:Bolivia|BA:Bosnia and Herzegovina|BW:Botswana|BR:Brazil|IO:British Indian Ocean Territory|VG:British Virgin Islands|BN:Brunei|BG:Bulgaria|BF:Burkina Faso|BI:Burundi|CV:Cabo Verde|KH:Cambodia|CM:Cameroon|CA:Canada|KY:Cayman Islands|CF:Central African Republic|TD:Chad|CL:Chile|CN:China|CO:Colombia|KM:Comoros|CD:Congo (DRC)|CG:Congo (Republic)|CK:Cook Islands|CR:Costa Rica|CI:Côte d'Ivoire|HR:Croatia|CU:Cuba|CW:Curaçao|CY:Cyprus|CZ:Czechia|DK:Denmark|DJ:Djibouti|DM:Dominica|DO:Dominican Republic|EC:Ecuador|EG:Egypt|SV:El Salvador|GQ:Equatorial Guinea|ER:Eritrea|EE:Estonia|SZ:Eswatini|ET:Ethiopia|FK:Falkland Islands|FO:Faroe Islands|FJ:Fiji|FI:Finland|FR:France|GF:French Guiana|PF:French Polynesia|GA:Gabon|GM:Gambia|GE:Georgia|DE:Germany|GH:Ghana|GI:Gibraltar|GR:Greece|GL:Greenland|GD:Grenada|GP:Guadeloupe|GU:Guam|GT:Guatemala|GG:Guernsey|GN:Guinea|GW:Guinea-Bissau|GY:Guyana|HT:Haiti|HN:Honduras|HK:Hong Kong|HU:Hungary|IS:Iceland|IN:India|ID:Indonesia|IR:Iran|IQ:Iraq|IE:Ireland|IM:Isle of Man|IL:Israel|IT:Italy|JM:Jamaica|JP:Japan|JE:Jersey|JO:Jordan|KZ:Kazakhstan|KE:Kenya|KI:Kiribati|XK:Kosovo|KW:Kuwait|KG:Kyrgyzstan|LA:Laos|LV:Latvia|LB:Lebanon|LS:Lesotho|LR:Liberia|LY:Libya|LI:Liechtenstein|LT:Lithuania|LU:Luxembourg|MO:Macau|MG:Madagascar|MW:Malawi|MY:Malaysia|MV:Maldives|ML:Mali|MT:Malta|MH:Marshall Islands|MQ:Martinique|MR:Mauritania|MU:Mauritius|YT:Mayotte|MX:Mexico|FM:Micronesia|MD:Moldova|MC:Monaco|MN:Mongolia|ME:Montenegro|MS:Montserrat|MA:Morocco|MZ:Mozambique|MM:Myanmar|NA:Namibia|NR:Nauru|NP:Nepal|NL:Netherlands|NC:New Caledonia|NZ:New Zealand|NI:Nicaragua|NE:Niger|NG:Nigeria|NU:Niue|KP:North Korea|MK:North Macedonia|NO:Norway|OM:Oman|PK:Pakistan|PW:Palau|PS:Palestine|PA:Panama|PG:Papua New Guinea|PY:Paraguay|PE:Peru|PH:Philippines|PL:Poland|PT:Portugal|PR:Puerto Rico|QA:Qatar|RE:Réunion|RO:Romania|RU:Russia|RW:Rwanda|BL:Saint Barthélemy|SH:Saint Helena|KN:Saint Kitts and Nevis|LC:Saint Lucia|MF:Saint Martin|PM:Saint Pierre and Miquelon|VC:Saint Vincent and the Grenadines|WS:Samoa|SM:San Marino|ST:São Tomé and Príncipe|SA:Saudi Arabia|SN:Senegal|RS:Serbia|SC:Seychelles|SL:Sierra Leone|SG:Singapore|SX:Sint Maarten|SK:Slovakia|SI:Slovenia|SB:Solomon Islands|SO:Somalia|ZA:South Africa|GS:South Georgia|KR:South Korea|SS:South Sudan|ES:Spain|LK:Sri Lanka|SD:Sudan|SR:Suriname|SJ:Svalbard and Jan Mayen|SE:Sweden|CH:Switzerland|SY:Syria|TW:Taiwan|TJ:Tajikistan|TZ:Tanzania|TH:Thailand|TL:Timor-Leste|TG:Togo|TK:Tokelau|TO:Tonga|TT:Trinidad and Tobago|TN:Tunisia|TR:Turkey|TM:Turkmenistan|TC:Turks and Caicos Islands|TV:Tuvalu|UG:Uganda|UA:Ukraine|AE:United Arab Emirates|GB:United Kingdom|US:United States|UY:Uruguay|VI:US Virgin Islands|UZ:Uzbekistan|VU:Vanuatu|VA:Vatican City|VE:Venezuela|VN:Vietnam|WF:Wallis and Futuna|EH:Western Sahara|YE:Yemen|ZM:Zambia|ZW:Zimbabwe";

const _countries = [
  'Afghanistan',
  'Albania',
  'Algeria',
  'American Samoa',
  'Andorra',
  'Angola',
  'Anguilla',
  'Antigua and Barbuda',
  'Argentina',
  'Armenia',
  'Aruba',
  'Australia',
  'Austria',
  'Azerbaijan',
  'Bahamas',
  'Bahrain',
  'Bangladesh',
  'Barbados',
  'Belarus',
  'Belgium',
  'Belize',
  'Benin',
  'Bermuda',
  'Bhutan',
  'Bolivia',
  'Bosnia and Herzegovina',
  'Botswana',
  'Brazil',
  'British Indian Ocean Territory',
  'British Virgin Islands',
  'Brunei',
  'Bulgaria',
  'Burkina Faso',
  'Burundi',
  'Cabo Verde',
  'Cambodia',
  'Cameroon',
  'Canada',
  'Cayman Islands',
  'Central African Republic',
  'Chad',
  'Chile',
  'China',
  'Colombia',
  'Comoros',
  'Congo (DRC)',
  'Congo (Republic)',
  'Cook Islands',
  'Costa Rica',
  "Côte d'Ivoire",
  'Croatia',
  'Cuba',
  'Curaçao',
  'Cyprus',
  'Czechia',
  'Denmark',
  'Djibouti',
  'Dominica',
  'Dominican Republic',
  'Ecuador',
  'Egypt',
  'El Salvador',
  'Equatorial Guinea',
  'Eritrea',
  'Estonia',
  'Eswatini',
  'Ethiopia',
  'Falkland Islands',
  'Faroe Islands',
  'Fiji',
  'Finland',
  'France',
  'French Guiana',
  'French Polynesia',
  'Gabon',
  'Gambia',
  'Georgia',
  'Germany',
  'Ghana',
  'Gibraltar',
  'Greece',
  'Greenland',
  'Grenada',
  'Guadeloupe',
  'Guam',
  'Guatemala',
  'Guernsey',
  'Guinea',
  'Guinea-Bissau',
  'Guyana',
  'Haiti',
  'Honduras',
  'Hong Kong',
  'Hungary',
  'Iceland',
  'India',
  'Indonesia',
  'Iran',
  'Iraq',
  'Ireland',
  'Isle of Man',
  'Israel',
  'Italy',
  'Jamaica',
  'Japan',
  'Jersey',
  'Jordan',
  'Kazakhstan',
  'Kenya',
  'Kiribati',
  'Kosovo',
  'Kuwait',
  'Kyrgyzstan',
  'Laos',
  'Latvia',
  'Lebanon',
  'Lesotho',
  'Liberia',
  'Libya',
  'Liechtenstein',
  'Lithuania',
  'Luxembourg',
  'Macau',
  'Madagascar',
  'Malawi',
  'Malaysia',
  'Maldives',
  'Mali',
  'Malta',
  'Marshall Islands',
  'Martinique',
  'Mauritania',
  'Mauritius',
  'Mayotte',
  'Mexico',
  'Micronesia',
  'Moldova',
  'Monaco',
  'Mongolia',
  'Montenegro',
  'Montserrat',
  'Morocco',
  'Mozambique',
  'Myanmar',
  'Namibia',
  'Nauru',
  'Nepal',
  'Netherlands',
  'New Caledonia',
  'New Zealand',
  'Nicaragua',
  'Niger',
  'Nigeria',
  'Niue',
  'North Korea',
  'North Macedonia',
  'Norway',
  'Oman',
  'Pakistan',
  'Palau',
  'Palestine',
  'Panama',
  'Papua New Guinea',
  'Paraguay',
  'Peru',
  'Philippines',
  'Poland',
  'Portugal',
  'Puerto Rico',
  'Qatar',
  'Réunion',
  'Romania',
  'Russia',
  'Rwanda',
  'Saint Barthélemy',
  'Saint Helena',
  'Saint Kitts and Nevis',
  'Saint Lucia',
  'Saint Martin',
  'Saint Pierre and Miquelon',
  'Saint Vincent and the Grenadines',
  'Samoa',
  'San Marino',
  'São Tomé and Príncipe',
  'Saudi Arabia',
  'Senegal',
  'Serbia',
  'Seychelles',
  'Sierra Leone',
  'Singapore',
  'Sint Maarten',
  'Slovakia',
  'Slovenia',
  'Solomon Islands',
  'Somalia',
  'South Africa',
  'South Georgia',
  'South Korea',
  'South Sudan',
  'Spain',
  'Sri Lanka',
  'Sudan',
  'Suriname',
  'Svalbard and Jan Mayen',
  'Sweden',
  'Switzerland',
  'Syria',
  'Taiwan',
  'Tajikistan',
  'Tanzania',
  'Thailand',
  'Timor-Leste',
  'Togo',
  'Tokelau',
  'Tonga',
  'Trinidad and Tobago',
  'Tunisia',
  'Turkey',
  'Turkmenistan',
  'Turks and Caicos Islands',
  'Tuvalu',
  'Uganda',
  'Ukraine',
  'United Arab Emirates',
  'United Kingdom',
  'United States',
  'Uruguay',
  'US Virgin Islands',
  'Uzbekistan',
  'Vanuatu',
  'Vatican City',
  'Venezuela',
  'Vietnam',
  'Wallis and Futuna',
  'Western Sahara',
  'Yemen',
  'Zambia',
  'Zimbabwe',
];

Map<String, String>? _isoNameToCode;

String _countryFlag(String country) {
  final c = country.trim();
  if (c.isEmpty) return '';
  final map = _isoNameToCode ??= () {
    final m = <String, String>{};
    for (final part in _isoData.split('|')) {
      final i = part.indexOf(':');
      if (i <= 0) continue;
      final code = part.substring(0, i);
      final name = part.substring(i + 1).trim().toLowerCase();
      m[name] = code;
    }
    return m;
  }();
  final code = map[c.toLowerCase()];
  if (code == null || code.length != 2) return '';
  final up = code.toUpperCase();
  final first = 0x1F1E6 + (up.codeUnitAt(0) - 65);
  final second = 0x1F1E6 + (up.codeUnitAt(1) - 65);
  return String.fromCharCodes([first, second]);
}

String _fmtDate(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  const m = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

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
  String _country = '';
  final List<Uint8List> _proofs = [];

  static const _minProofs = 3;
  static const _maxProofs = 15;

  bool _loading = true;
  bool _sending = false;
  bool _isOfficial = false;
  Map<String, dynamic>? _last;

  final _pageCtrl = PageController();
  int _step = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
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

  String _catLabel(String? id) {
    for (final c in _catList) {
      if (c.id == id) return c.label;
    }
    return '';
  }

  Future<void> _load() async {
    try {
      final uid = _sb.auth.currentUser?.id;
      if (uid == null) {
        if (mounted) setState(() => _loading = false);
        return;
      }

      final me = await _sb
          .from('profiles')
          .select('account_type')
          .eq('id', uid)
          .maybeSingle();

      Map<String, dynamic>? last;
      try {
        final apps = await _sb
            .from('official_applications')
            .select(
                'id, org_name, status, review_note, created_at, category, description, website, email, proofs')
            .eq('user_id', uid)
            .order('created_at', ascending: false)
            .limit(1);
        if ((apps as List).isNotEmpty) {
          last = Map<String, dynamic>.from(apps.first as Map);
        }
      } catch (_) {
        try {
          final apps = await _sb
              .from('official_applications')
              .select('id, org_name, status, review_note, created_at')
              .eq('user_id', uid)
              .order('created_at', ascending: false)
              .limit(1);
          if ((apps as List).isNotEmpty) {
            last = Map<String, dynamic>.from(apps.first as Map);
          }
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _isOfficial = me?['account_type'] == 'official';
        _last = last;
        _loading = false;
      });

      if (last != null && last['status'] == 'rejected') {
        _prefillFromLast();
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _prefillFromLast() {
    final l = _last;
    if (l == null) return;
    if (_org.text.trim().isEmpty) {
      _org.text = (l['org_name'] ?? '').toString();
    }
    if (_category == null) {
      final c = l['category']?.toString();
      if (c != null && _catList.any((e) => e.id == c)) {
        _category = c;
      }
    }
    if (_desc.text.trim().isEmpty) {
      _desc.text = (l['description'] ?? '').toString();
    }
    if (_site.text.trim().isEmpty) {
      _site.text = (l['website'] ?? '').toString();
    }
    if (_email.text.trim().isEmpty) {
      _email.text = (l['email'] ?? '').toString();
    }
  }

  bool get _identityValid =>
      _org.text.trim().isNotEmpty && _category != null;

  bool get _aboutValid => _desc.text.trim().isNotEmpty;

  bool get _proofValid => _proofs.length >= _minProofs;

  bool get _canSubmit =>
      _identityValid && _aboutValid && _proofValid && !_sending;

  Future<void> _addProof() async {
    if (_proofs.length >= _maxProofs) {
      _toast('You can add up to $_maxProofs photos.');
      return;
    }
    try {
      final files = await ImagePicker().pickMultiImage(
        maxWidth: 1800,
        imageQuality: 85,
      );
      if (files.isEmpty) return;
      final remaining = _maxProofs - _proofs.length;
      final added = <Uint8List>[];
      for (final f in files.take(remaining)) {
        added.add(await f.readAsBytes());
      }
      if (!mounted) return;
      setState(() => _proofs.addAll(added));
    } catch (_) {
      _toast('Could not open your photos.');
    }
  }

  Future<void> _pickCountry() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _fill,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _CountrySheet(current: _country),
    );
    if (picked != null && mounted) {
      setState(() => _country = picked);
    }
  }

  void _goTo(int step) {
    if (_sending) return;
    setState(() => _step = step);
    _pageCtrl.animateToPage(
      step,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  void _next() {
    if (_step == 0) {
      if (!_identityValid) {
        if (_org.text.trim().isEmpty) {
          _toast('Enter your organization or brand name');
        } else {
          _toast('Pick a category');
        }
        return;
      }
      _goTo(1);
    } else if (_step == 1) {
      if (!_aboutValid) {
        _toast('Tell us about your organization');
        return;
      }
      _goTo(2);
    } else {
      _submit();
    }
  }

  Future<void> _submit() async {
    if (_sending) return;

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
    if (_proofs.length < _minProofs) {
      _toast('Add at least $_minProofs photos as proof');
      return;
    }
    if (_proofs.length > _maxProofs) {
      _toast('You can add up to $_maxProofs photos.');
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
      final descForRpc =
          _country.isEmpty ? desc : '$desc\n\nCountry: $_country';

      await _sb.rpc('submit_official_application', params: {
        'p_org': org,
        'p_category': _category,
        'p_description': descForRpc,
        'p_website': site.isEmpty ? null : site,
        'p_email': email.isEmpty ? null : email,
        'p_proofs': paths,
      });

      _toast('Application sent. We will review it soon.');
      _proofs.clear();
      if (mounted) {
        setState(() {
          _step = 0;
        });
      }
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

  // ------------------------------------------------------------- widgets

  Widget _topBar({String? stepText}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 14, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: _sending
                ? null
                : () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: Colors.white, size: 19),
          ),
          const Expanded(
            child: Center(
              child: Text(
                'Apply for Official',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 48,
            child: stepText == null
                ? null
                : Center(
                    child: Text(
                      stepText,
                      style: const TextStyle(color: _grey, fontSize: 12.5),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _heroHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: Row(
        children: [
          const VerifiedBadge(size: 36),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Official Verification',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Reviewed by V Admin • One-time approval',
                  style: TextStyle(color: _grey, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _progressPills() {
    const labels = ['Details', 'About', 'Proof'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          for (var i = 0; i < 3; i++)
            Expanded(
              child: GestureDetector(
                onTap: i <= _step && !_sending ? () => _goTo(i) : null,
                child: Container(
                  margin: EdgeInsets.only(right: i < 2 ? 8 : 0),
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == _step ? Colors.white : _card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: i == _step ? Colors.white : _line,
                    ),
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      color: i == _step
                          ? Colors.black
                          : (i < _step ? Colors.white : _grey),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
        child: Text(
          t,
          style: const TextStyle(
              color: _grey, fontSize: 12, letterSpacing: 1),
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
      onChanged: (_) => setState(() {}),
      cursorColor: Colors.white,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: _grey, fontSize: 14.5),
        counterStyle: const TextStyle(color: _grey),
        filled: true,
        fillColor: _fill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Colors.white54),
        ),
      ),
    );
  }

  Widget _catCard(_Cat c) {
    final on = _category == c.id;
    return GestureDetector(
      onTap: () => setState(() => _category = c.id),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: on ? Colors.white : _fill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? Colors.white : _line),
        ),
        child: Row(
          children: [
            Icon(c.icon, size: 18, color: on ? Colors.black : Colors.white70),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                c.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: on ? Colors.black : Colors.white70,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepIdentity() {
    final w = MediaQuery.of(context).size.width;
    final cardW = (w - 32 - 10) / 2;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
      children: [
        _label('ORGANIZATION OR BRAND NAME'),
        _field(_org, 'Your organization or brand', maxLength: 60),
        _label('CATEGORY'),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final c in _catList)
              SizedBox(width: cardW, child: _catCard(c)),
          ],
        ),
        _label('OFFICIAL WEBSITE (OPTIONAL)'),
        _field(_site, 'https://', type: TextInputType.url),
        _label('CONTACT EMAIL (OPTIONAL)'),
        _field(
          _email,
          'name@yourorganization.com',
          type: TextInputType.emailAddress,
        ),
      ],
    );
  }

  Widget _countryRow() {
    final flag = _countryFlag(_country);
    return GestureDetector(
      onTap: _pickCountry,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _fill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _line),
        ),
        child: Row(
          children: [
            if (_country.isEmpty)
              const Icon(Icons.public, color: _grey, size: 18)
            else
              Text(flag, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _country.isEmpty ? 'Select country' : _country,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _country.isEmpty ? _grey : Colors.white,
                  fontSize: 14,
                ),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: _grey, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _stepAbout() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
      children: [
        _label('ABOUT YOUR ORGANIZATION & WHY YOU SHOULD BE OFFICIAL'),
        _field(
          _desc,
          'What you do, and why you should be Official on V',
          maxLines: 5,
          maxLength: 500,
        ),
        _label('COUNTRY'),
        _countryRow(),
        const SizedBox(height: 8),
        const Text(
          'Country is included with your application for V records.',
          style: TextStyle(color: _grey, fontSize: 11.5, height: 1.35),
        ),
      ],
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
                    child: const Icon(Icons.close,
                        size: 14, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        if (_proofs.length < _maxProofs)
          GestureDetector(
            onTap: _addProof,
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: _fill,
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

  Widget _checkRow(String label, bool ok) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            color: ok ? Colors.white : _grey,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: ok ? Colors.white : _grey,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _previewCard() {
    final org = _org.text.trim().isEmpty ? 'Your organization' : _org.text.trim();
    final cat = _catLabel(_category);
    final flag = _countryFlag(_country);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'PROFILE PREVIEW',
            style: TextStyle(
              color: _grey,
              fontSize: 11,
              letterSpacing: 1,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const VerifiedBadge(size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      org,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (cat.isNotEmpty)
                      Text(
                        cat,
                        style: const TextStyle(color: _grey, fontSize: 12),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (_country.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text(flag, style: const TextStyle(fontSize: 15)),
                const SizedBox(width: 6),
                Text(
                  _country,
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _timelineRow({
    required IconData icon,
    required String title,
    required String subtitle,
    bool active = false,
    bool done = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 18,
            color: done ? Colors.white : (active ? Colors.white : _grey),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: done || active ? Colors.white : _grey,
                    fontSize: 13,
                    fontWeight:
                        done || active ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    style: const TextStyle(color: _grey, fontSize: 11.5),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepProof() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
      children: [
        _previewCard(),
        _label('PROOF PHOTOS (${_proofs.length}/$_maxProofs)'),
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'Add 3 to 15 photos. Required examples: brand/ownership proof, '
            'official link or screenshot, and ID or registration. '
            'Only V admins can see them.',
            style: TextStyle(color: _grey, fontSize: 12.5, height: 1.4),
          ),
        ),
        _proofGrid(),
        _label('REQUIREMENTS'),
        _checkRow('Organization or brand name', _org.text.trim().isNotEmpty),
        _checkRow('Category selected', _category != null),
        _checkRow('About your organization', _aboutValid),
        _checkRow(
          'At least $_minProofs proof photos (${_proofs.length}/$_maxProofs)',
          _proofValid,
        ),
        _label('WHAT HAPPENS NEXT'),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _line),
          ),
          child: Column(
            children: [
              _timelineRow(
                icon: Icons.upload_rounded,
                title: 'Submitted',
                subtitle: 'Your application is sent to V.',
                done: true,
              ),
              _timelineRow(
                icon: Icons.fact_check_outlined,
                title: 'V Review',
                subtitle: 'An admin checks your details and proof.',
                active: true,
              ),
              _timelineRow(
                icon: Icons.verified_outlined,
                title: 'Decision',
                subtitle: 'You will see the result here.',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bottomBar() {
    final isLast = _step == 2;
    final enabled = !_sending;
    final submitStyle = isLast && !_canSubmit;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Row(
        children: [
          if (_step > 0)
            Expanded(
              child: OutlinedButton(
                onPressed: _sending ? null : () => _goTo(_step - 1),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: _line),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Back'),
              ),
            ),
          if (_step > 0) const SizedBox(width: 10),
          Expanded(
            flex: _step > 0 ? 2 : 1,
            child: FilledButton(
              onPressed: enabled ? _next : null,
              style: FilledButton.styleFrom(
                backgroundColor:
                    submitStyle ? const Color(0xFF2A2A2A) : Colors.white,
                foregroundColor: submitStyle ? _grey : Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 13),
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
                  : Text(
                      isLast ? 'Submit application' : 'Next',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rejectedBanner() {
    final note = (_last?['review_note'] ?? '').toString().trim();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0x1AFF6B6B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x33FF6B6B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.error_outline_rounded, color: _redSoft, size: 18),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Your last application was not approved',
                  style: TextStyle(
                    color: _redSoft,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              note,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 6),
          const Text(
            'You can fix it and apply again below.',
            style: TextStyle(color: _grey, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _sending
                  ? null
                  : () {
                      _prefillFromLast();
                      _goTo(0);
                    },
              child: const Text(
                'Fix & re-apply',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoCard({
    required Widget icon,
    required String title,
    required String body,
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
            style: const TextStyle(
              color: Colors.white,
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

  Widget _approvedPage() {
    return Column(
      children: [
        _topBar(),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _infoCard(
              icon: const VerifiedBadge(size: 44),
              title: 'Your account is Official',
              body:
                  'Your green badge is permanent. Thank you for being part of V.',
            ),
          ),
        ),
      ],
    );
  }

  Widget _pendingPage() {
    final org = (_last?['org_name'] ?? '').toString();
    final submitted = _fmtDate(_last?['created_at']?.toString());
    return Column(
      children: [
        _topBar(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _infoCard(
                icon: const Icon(Icons.hourglass_top_rounded,
                    color: Colors.white, size: 38),
                title: 'Application under review',
                body: 'You applied as "$org". '
                    'We will update you here once an admin has decided.',
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _line),
                ),
                child: Column(
                  children: [
                    _timelineRow(
                      icon: Icons.upload_rounded,
                      title: 'Submitted',
                      subtitle: submitted.isEmpty ? '' : submitted,
                      done: true,
                    ),
                    _timelineRow(
                      icon: Icons.fact_check_outlined,
                      title: 'V Review',
                      subtitle: 'In progress',
                      active: true,
                    ),
                    _timelineRow(
                      icon: Icons.verified_outlined,
                      title: 'Decision',
                      subtitle: 'Pending',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: _load,
                  child: const Text(
                    'Refresh status',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _formFlow() {
    final rejected = _last?['status'] == 'rejected';
    return Column(
      children: [
        _topBar(stepText: '${_step + 1}/3'),
        _heroHeader(),
        _progressPills(),
        if (rejected) _rejectedBanner(),
        Expanded(
          child: PageView(
            controller: _pageCtrl,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _stepIdentity(),
              _stepAbout(),
              _stepProof(),
            ],
          ),
        ),
        _bottomBar(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _loading
            ? const Center(
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : (_isOfficial || _last?['status'] == 'approved')
                ? _approvedPage()
                : (_last?['status'] == 'pending')
                    ? _pendingPage()
                    : _formFlow(),
      ),
    );
  }
}

class _CountrySheet extends StatefulWidget {
  const _CountrySheet({required this.current});
  final String current;

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  final _ctrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _countries
        : _countries.where((c) => c.toLowerCase().contains(q)).toList();

    return SafeArea(
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.68,
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF33333A),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Country',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: _fill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _line),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.search, color: _grey, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          autofocus: true,
                          onChanged: (v) => setState(() => _query = v),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 14),
                          decoration: const InputDecoration(
                            hintText: 'Search countries...',
                            hintStyle:
                                TextStyle(color: _grey, fontSize: 13.5),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                      if (_query.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _ctrl.clear();
                            setState(() => _query = '');
                          },
                          child: const Icon(Icons.close,
                              color: _grey, size: 17),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No matches found.',
                          style: TextStyle(color: _grey, fontSize: 13),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final c = filtered[i];
                          final flag = _countryFlag(c);
                          final on = c == widget.current;
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => Navigator.of(context).pop(c),
                            child: Container(
                              height: 46,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              margin: const EdgeInsets.only(bottom: 4),
                              decoration: BoxDecoration(
                                color: on
                                    ? Colors.white.withAlpha(20)
                                    : const Color(0xFF16161A),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: on ? Colors.white : _line,
                                ),
                              ),
                              child: Row(
                                children: [
                                  if (flag.isNotEmpty) ...[
                                    Text(flag,
                                        style: const TextStyle(fontSize: 18)),
                                    const SizedBox(width: 10),
                                  ] else ...[
                                    const Icon(Icons.public,
                                        color: _grey, size: 18),
                                    const SizedBox(width: 10),
                                  ],
                                  Expanded(
                                    child: Text(
                                      c,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.5,
                                        fontWeight: on
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                  if (on)
                                    const Icon(Icons.check,
                                        color: Colors.white, size: 18),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}