// official_edit_screen.dart
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/v_logo.dart';
import 'profile_parts.dart';
import 'sponsor_catalog.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF2D2D2D);
const _fill = Color(0xFF121212);
const _blue = Color(0xFF4DA3FF);

const _categories = [
  'Game Studio / Publisher',
  'Esports Org',
  'Tournament Organizer',
  'Content Creator',
  'Brand',
  'Gaming App / Tool',
  'Community',
];

const _platforms = [
  'Discord',
  'YouTube',
  'X',
  'Twitch',
  'TikTok',
  'Instagram',
  'App Store',
  'Play Store',
];

const _ctas = [
  'Visit website',
  'Join Discord',
  'Download',
  'Shop',
  'Watch',
];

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
    const iso =
        "AF:Afghanistan|AL:Albania|DZ:Algeria|AS:American Samoa|AD:Andorra|AO:Angola|AI:Anguilla|AG:Antigua and Barbuda|AR:Argentina|AM:Armenia|AW:Aruba|AU:Australia|AT:Austria|AZ:Azerbaijan|BS:Bahamas|BH:Bahrain|BD:Bangladesh|BB:Barbados|BY:Belarus|BE:Belgium|BZ:Belize|BJ:Benin|BM:Bermuda|BT:Bhutan|BO:Bolivia|BA:Bosnia and Herzegovina|BW:Botswana|BR:Brazil|IO:British Indian Ocean Territory|VG:British Virgin Islands|BN:Brunei|BG:Bulgaria|BF:Burkina Faso|BI:Burundi|CV:Cabo Verde|KH:Cambodia|CM:Cameroon|CA:Canada|KY:Cayman Islands|CF:Central African Republic|TD:Chad|CL:Chile|CN:China|CO:Colombia|KM:Comoros|CD:Congo (DRC)|CG:Congo (Republic)|CK:Cook Islands|CR:Costa Rica|CI:Côte d'Ivoire|HR:Croatia|CU:Cuba|CW:Curaçao|CY:Cyprus|CZ:Czechia|DK:Denmark|DJ:Djibouti|DM:Dominica|DO:Dominican Republic|EC:Ecuador|EG:Egypt|SV:El Salvador|GQ:Equatorial Guinea|ER:Eritrea|EE:Estonia|SZ:Eswatini|ET:Ethiopia|FK:Falkland Islands|FO:Faroe Islands|FJ:Fiji|FI:Finland|FR:France|GF:French Guiana|PF:French Polynesia|GA:Gabon|GM:Gambia|GE:Georgia|DE:Germany|GH:Ghana|GI:Gibraltar|GR:Greece|GL:Greenland|GD:Grenada|GP:Guadeloupe|GU:Guam|GT:Guatemala|GG:Guernsey|GN:Guinea|GW:Guinea-Bissau|GY:Guyana|HT:Haiti|HN:Honduras|HK:Hong Kong|HU:Hungary|IS:Iceland|IN:India|ID:Indonesia|IR:Iran|IQ:Iraq|IE:Ireland|IM:Isle of Man|IL:Israel|IT:Italy|JM:Jamaica|JP:Japan|JE:Jersey|JO:Jordan|KZ:Kazakhstan|KE:Kenya|KI:Kiribati|XK:Kosovo|KW:Kuwait|KG:Kyrgyzstan|LA:Laos|LV:Latvia|LB:Lebanon|LS:Lesotho|LR:Liberia|LY:Libya|LI:Liechtenstein|LT:Lithuania|LU:Luxembourg|MO:Macau|MG:Madagascar|MW:Malawi|MY:Malaysia|MV:Maldives|ML:Mali|MT:Malta|MH:Marshall Islands|MQ:Martinique|MR:Mauritania|MU:Mauritius|YT:Mayotte|MX:Mexico|FM:Micronesia|MD:Moldova|MC:Monaco|MN:Mongolia|ME:Montenegro|MS:Montserrat|MA:Morocco|MZ:Mozambique|MM:Myanmar|NA:Namibia|NR:Nauru|NP:Nepal|NL:Netherlands|NC:New Caledonia|NZ:New Zealand|NI:Nicaragua|NE:Niger|NG:Nigeria|NU:Niue|KP:North Korea|MK:North Macedonia|NO:Norway|OM:Oman|PK:Pakistan|PW:Palau|PS:Palestine|PA:Panama|PG:Papua New Guinea|PY:Paraguay|PE:Peru|PH:Philippines|PL:Poland|PT:Portugal|PR:Puerto Rico|QA:Qatar|RE:Réunion|RO:Romania|RU:Russia|RW:Rwanda|BL:Saint Barthélemy|SH:Saint Helena|KN:Saint Kitts and Nevis|LC:Saint Lucia|MF:Saint Martin|PM:Saint Pierre and Miquelon|VC:Saint Vincent and the Grenadines|WS:Samoa|SM:San Marino|ST:São Tomé and Príncipe|SA:Saudi Arabia|SN:Senegal|RS:Serbia|SC:Seychelles|SL:Sierra Leone|SG:Singapore|SX:Sint Maarten|SK:Slovakia|SI:Slovenia|SB:Solomon Islands|SO:Somalia|ZA:South Africa|GS:South Georgia|KR:South Korea|SS:South Sudan|ES:Spain|LK:Sri Lanka|SD:Sudan|SR:Suriname|SJ:Svalbard and Jan Mayen|SE:Sweden|CH:Switzerland|SY:Syria|TW:Taiwan|TJ:Tajikistan|TZ:Tanzania|TH:Thailand|TL:Timor-Leste|TG:Togo|TK:Tokelau|TO:Tonga|TT:Trinidad and Tobago|TN:Tunisia|TR:Turkey|TM:Turkmenistan|TC:Turks and Caicos Islands|TV:Tuvalu|UG:Uganda|UA:Ukraine|AE:United Arab Emirates|GB:United Kingdom|US:United States|UY:Uruguay|VI:US Virgin Islands|UZ:Uzbekistan|VU:Vanuatu|VA:Vatican City|VE:Venezuela|VN:Vietnam|WF:Wallis and Futuna|EH:Western Sahara|YE:Yemen|ZM:Zambia|ZW:Zimbabwe";
    final m = <String, String>{};
    for (final part in iso.split('|')) {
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

class OfficialEditScreen extends StatefulWidget {
  const OfficialEditScreen({super.key, required this.profile});

  final Map<String, dynamic> profile;

  @override
  State<OfficialEditScreen> createState() => _OfficialEditScreenState();
}

class _OfficialEditScreenState extends State<OfficialEditScreen> {
  final _sb = Supabase.instance.client;
  final _picker = ImagePicker();

  final _pageCtrl = PageController();

  late final _display = TextEditingController(
      text: (widget.profile['display_name'] ?? '').toString());
  late final _username = TextEditingController(
      text: (widget.profile['username'] ?? '').toString());
  late final _tagline = TextEditingController(
      text: (widget.profile['official_tagline'] ?? '').toString());
  late final _org = TextEditingController(
      text: (widget.profile['official_org_name'] ?? '').toString());
  late final _about = TextEditingController(
      text: (widget.profile['official_about'] ??
              widget.profile['bio'] ??
              '')
          .toString());
  late final _website = TextEditingController(
      text: (widget.profile['website'] ?? '').toString());
  late final _bizEmail = TextEditingController(
      text: (widget.profile['official_business_email'] ?? '').toString());
  late final _supEmail = TextEditingController(
      text: (widget.profile['official_support_email'] ?? '').toString());

  String? _avatarUrl;
  Uint8List? _avatarBytes;
  String? _coverUrl;
  Uint8List? _coverBytes;

  String? _category;
  String _country = '';
  int? _foundedYear;
  List<String> _games = [];
  final Map<String, String> _social = {};
  String _cta = 'Visit website';
  bool _showBizEmail = true;
  bool _allowDms = true;
  bool _allowFollows = true;

  int _step = 0;
  bool _saving = false;

  static final _userRe = RegExp(r'^[a-z0-9_.]{3,20}$');
  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _urlRe = RegExp(r'^https?://\S+\.\S+');

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _avatarUrl = p['avatar_url']?.toString();
    _coverUrl = p['official_cover_url']?.toString();
    final cat = p['official_category']?.toString() ?? '';
    _category = _categories.contains(cat) ? cat : null;
    _country = p['official_country']?.toString() ?? '';
    final fy = p['official_founded_year'];
    _foundedYear =
        fy is num ? fy.toInt() : int.tryParse(fy?.toString() ?? '');
    final g = p['official_games'];
    if (g is List) {
      _games = [for (final x in g) x.toString()];
    }
    final links = p['official_links'];
    if (links is List) {
      for (final l in links) {
        if (l is Map && l['label'] != null && l['url'] != null) {
          _social[l['label'].toString()] = l['url'].toString();
        }
      }
    }
    final cta = p['official_cta']?.toString() ?? '';
    _cta = _ctas.contains(cta) ? cta : 'Visit website';
    _showBizEmail = p['official_show_business_email'] != false;
    _allowDms = p['official_allow_dms'] != false;
    _allowFollows = p['official_allow_follows'] != false;
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    _display.dispose();
    _username.dispose();
    _tagline.dispose();
    _org.dispose();
    _about.dispose();
    _website.dispose();
    _bizEmail.dispose();
    _supEmail.dispose();
    for (final c in _socialCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
      ));
  }

  // ------------------------------------------------------------- pickers

  Future<void> _pickAvatar() async {
    final f = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 640,
      imageQuality: 85,
    );
    if (f == null) return;
    final bytes = await f.readAsBytes();
    setState(() => _avatarBytes = bytes);
  }

  Future<void> _pickCover() async {
    final f = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (f == null) return;
    final bytes = await f.readAsBytes();
    setState(() => _coverBytes = bytes);
  }

  Future<String> _uploadImage(Uint8List bytes, String name) async {
    final path = '${_sb.auth.currentUser!.id}/$name.jpg';
    await _sb.storage.from('avatars').uploadBinary(
          path,
          bytes,
          fileOptions:
              const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    final url = _sb.storage.from('avatars').getPublicUrl(path);
    return '$url?v=${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<void> _pickCountry() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _fill,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _SearchSheet(
        title: 'Country',
        hint: 'Search countries...',
        items: _countries,
        current: _country,
      ),
    );
    if (picked != null) setState(() => _country = picked);
  }

  Future<void> _pickGames() async {
    List<String> options = [];
    try {
      final rows = await _sb.from('games').select('name').order('name');
      options = [for (final r in rows) r['name'].toString()];
    } catch (_) {}
    if (options.isEmpty) options = SponsorCatalog.allGames;
    if (!mounted) return;

    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      backgroundColor: _fill,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _MultiSearchSheet(
        title: 'Official games',
        hint: 'Search games...',
        items: options,
        initial: _games,
        max: 5,
      ),
    );
    if (picked != null) setState(() => _games = picked);
  }

  Future<void> _pickFoundedYear() async {
    final now = DateTime.now().year;
    final years = [for (var y = now; y >= 1950; y--) y];
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: _fill,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.5,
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
                    'Founded year',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: years.length,
                  itemBuilder: (_, i) {
                    final y = years[i];
                    final on = _foundedYear == y;
                    return ListTile(
                      dense: true,
                      title: Text(
                        '$y',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight:
                              on ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                      trailing: on
                          ? const Icon(Icons.check,
                              color: Colors.white, size: 18)
                          : null,
                      onTap: () => Navigator.of(ctx).pop(y),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) setState(() => _foundedYear = picked);
  }

  // ------------------------------------------------------------- validation

  String? _validateIdentity() {
    final username = _username.text.trim().toLowerCase();
    if (visibleText(_display.text).isEmpty) return 'Add a display name';
    if (!_userRe.hasMatch(username)) {
      return 'Username: 3 to 20 letters, numbers, _ or .';
    }
    if (_category == null) return 'Pick a category';
    if (_org.text.trim().isEmpty) return 'Add your organization name';
    return null;
  }

  String? _validateAbout() {
    if (_about.text.trim().isEmpty) return 'Write a short about';
    if (_country.isEmpty) return 'Pick a country';
    return null;
  }

  String? _validateLinks() {
    final web = _website.text.trim();
    if (web.isNotEmpty && !_urlRe.hasMatch(web)) {
      return 'Website must start with http:// or https://';
    }
    for (final e in _social.entries) {
      final v = e.value.trim();
      if (v.isNotEmpty && !_urlRe.hasMatch(v)) {
        return '${e.key} link must start with http:// or https://';
      }
    }
    final biz = _bizEmail.text.trim();
    if (biz.isNotEmpty && !_emailRe.hasMatch(biz)) {
      return 'Enter a valid business email';
    }
    final sup = _supEmail.text.trim();
    if (sup.isNotEmpty && !_emailRe.hasMatch(sup)) {
      return 'Enter a valid support email';
    }
    return null;
  }

  void _goTo(int step) {
    setState(() => _step = step);
    _pageCtrl.animateToPage(
      step,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  void _next() {
    String? err;
    if (_step == 0) err = _validateIdentity();
    if (_step == 1) err = _validateAbout();
    if (_step == 2) err = _validateLinks();
    if (err != null) {
      _snack(err);
      return;
    }
    if (_step < 3) {
      _goTo(_step + 1);
    } else {
      _save();
    }
  }

  void _back() {
    if (_step == 0) {
      Navigator.of(context).pop(false);
    } else {
      _goTo(_step - 1);
    }
  }

  // ------------------------------------------------------------- save

  Future<void> _save() async {
    if (_saving) return;
    final err = _validateIdentity() ?? _validateAbout() ?? _validateLinks();
    if (err != null) {
      _snack(err);
      return;
    }
    setState(() => _saving = true);
    try {
      var avatar = _avatarUrl;
      if (_avatarBytes != null) {
        avatar = await _uploadImage(_avatarBytes!, 'avatar');
      }
      var cover = _coverUrl;
      if (_coverBytes != null) {
        cover = await _uploadImage(_coverBytes!, 'cover');
      }

      final uid = _sb.auth.currentUser!.id;
      final username = _username.text.trim().toLowerCase();

      final base = <String, dynamic>{
        'display_name': _display.text.trim(),
        'username': username,
        'bio': _about.text.trim(),
        'website':
            _website.text.trim().isEmpty ? null : _website.text.trim(),
        'avatar_url': avatar,
      };

      final extended = <String, dynamic>{
        ...base,
        'official_category': _category,
        'official_tagline': _tagline.text.trim().isEmpty
            ? null
            : _tagline.text.trim(),
        'official_org_name': _org.text.trim(),
        'official_about': _about.text.trim(),
        'official_founded_year': _foundedYear,
        'official_country': _country,
        'official_games': _games,
        'official_links': [
          for (final e in _social.entries)
            if (e.value.trim().isNotEmpty)
              {'label': e.key, 'url': e.value.trim()},
        ],
        'official_business_email': _bizEmail.text.trim().isEmpty
            ? null
            : _bizEmail.text.trim(),
        'official_support_email': _supEmail.text.trim().isEmpty
            ? null
            : _supEmail.text.trim(),
        'official_cta': _cta,
        'official_cover_url': cover,
        'official_show_business_email': _showBizEmail,
        'official_allow_dms': _allowDms,
        'official_allow_follows': _allowFollows,
      };

      try {
        await _sb.from('profiles').update(extended).eq('id', uid);
      } on PostgrestException catch (e) {
        final missingColumn = e.code == '42703' ||
            e.code == 'PGRST204' ||
            e.message.toLowerCase().contains('column');
        if (!missingColumn) rethrow;
        await _sb.from('profiles').update(base).eq('id', uid);
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      _snack(e.code == '23505' ? 'That username is taken.' : e.message);
    } catch (_) {
      _snack('Could not save. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ------------------------------------------------------------- widgets

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 6),
        child: Text(
          t.toUpperCase(),
          style: const TextStyle(
              color: _grey, fontSize: 11.5, letterSpacing: 1.1),
        ),
      );

  Widget _field(
    TextEditingController c,
    String hint, {
    List<TextInputFormatter>? formatters,
    int? maxLength,
    String? prefix,
    double size = 15,
    FontWeight? weight,
    int maxLines = 1,
  }) {
    return TextField(
      controller: c,
      onChanged: (_) => setState(() {}),
      inputFormatters: formatters,
      maxLength: maxLength,
      maxLines: maxLines,
      cursorColor: Colors.white,
      style: TextStyle(color: Colors.white, fontSize: size, fontWeight: weight),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: _grey, fontSize: size),
        prefixText: prefix,
        prefixStyle: TextStyle(color: _grey, fontSize: size),
        counterText: '',
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        enabledBorder:
            const UnderlineInputBorder(borderSide: BorderSide(color: _line)),
        focusedBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: Colors.white)),
      ),
    );
  }

  Widget _boxedField(
    TextEditingController c,
    String hint, {
    int maxLines = 1,
    int? maxLength,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
      decoration: BoxDecoration(
        color: _fill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _line),
      ),
      child: TextField(
        controller: c,
        onChanged: (_) => setState(() {}),
        maxLines: maxLines,
        minLines: maxLines > 1 ? 2 : 1,
        maxLength: maxLength,
        cursorColor: Colors.white,
        style: const TextStyle(color: Colors.white, fontSize: 15),
        decoration: InputDecoration(
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.zero,
          counterText: '',
          hintText: hint,
          hintStyle: const TextStyle(color: _grey),
        ),
      ),
    );
  }

  Widget _chip(String label, bool on, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: on ? Colors.white : _fill,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? Colors.white : _line),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: on ? Colors.black : Colors.white70,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _selectRow(String label, String value, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _fill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _line),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value.isEmpty ? label : value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: value.isEmpty ? _grey : Colors.white,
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

  Widget _avatarPicker() {
    Widget img;
    if (_avatarBytes != null) {
      img = Image.memory(_avatarBytes!, fit: BoxFit.cover);
    } else if (_avatarUrl != null && _avatarUrl!.isNotEmpty) {
      img = Image.network(
        _avatarUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const Center(child: VLogo(width: 46)),
      );
    } else {
      img = const Center(child: VLogo(width: 46));
    }

    return Center(
      child: GestureDetector(
        onTap: _pickAvatar,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ClipOval(
              child: SizedBox(width: 88, height: 88, child: img),
            ),
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1F1F22),
                  border: Border.all(color: Colors.black, width: 2),
                ),
                child: const Icon(Icons.camera_alt,
                    size: 14, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _coverPicker() {
    Widget img;
    if (_coverBytes != null) {
      img = Image.memory(_coverBytes!, fit: BoxFit.cover);
    } else if (_coverUrl != null && _coverUrl!.isNotEmpty) {
      img = Image.network(
        _coverUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    } else {
      img = const SizedBox.shrink();
    }

    return GestureDetector(
      onTap: _pickCover,
      child: Container(
        height: 150,
        decoration: BoxDecoration(
          color: _fill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            img,
            if (_coverBytes == null &&
                (_coverUrl == null || _coverUrl!.isEmpty))
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.photo_outlined, color: _grey, size: 24),
                    SizedBox(height: 6),
                    Text(
                      'Add cover image',
                      style: TextStyle(color: _grey, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            Positioned(
              right: 8,
              bottom: 8,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.camera_alt, size: 13, color: Colors.white),
                    SizedBox(width: 5),
                    Text(
                      'Change',
                      style: TextStyle(color: Colors.white, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepHeader(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(color: _grey, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- step 1

  Widget _stepIdentity() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
      children: [
        _stepHeader('Identity', 'How your official account appears on V.'),
        _avatarPicker(),
        const SizedBox(height: 8),
        const Center(
          child: Text(
            'Tap to change profile picture',
            style: TextStyle(color: _grey, fontSize: 12),
          ),
        ),
        const SizedBox(height: 20),
        _coverPicker(),
        _label('Display name'),
        _field(_display, 'Display name',
            maxLength: 30, size: 19, weight: FontWeight.w600),
        _label('Username'),
        _field(
          _username,
          'username',
          prefix: '@',
          maxLength: 20,
          size: 16,
          formatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_.]'))
          ],
        ),
        _label('Tagline'),
        _field(_tagline, 'One line about your brand', maxLength: 60),
        _label('Category'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in _categories)
              _chip(c, _category == c, () => setState(() => _category = c)),
          ],
        ),
        _label('Organization / Studio name'),
        _field(_org, 'Official brand or studio name', maxLength: 60),
      ],
    );
  }

  // ------------------------------------------------------------- step 2

  Widget _stepAbout() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
      children: [
        _stepHeader('About & Credibility', 'Tell people who you are.'),
        _label('About'),
        _boxedField(
          _about,
          'Describe your organization, what you do, and what to expect...',
          maxLines: 6,
          maxLength: 500,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            '${_about.text.length}/500',
            style: const TextStyle(color: _grey, fontSize: 11.5),
          ),
        ),
        _label('Country'),
        _selectRow(
          'Select country',
          _country,
          _pickCountry,
        ),
        _label('Founded year'),
        _selectRow(
          'Select year',
          _foundedYear == null ? '' : '$_foundedYear',
          _pickFoundedYear,
        ),
        _label('Official games'),
        _selectRow(
          'Select games (up to 5)',
          _games.join(', '),
          _pickGames,
        ),
        if (_games.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final g in _games)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: _fill,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          g,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: () => setState(() => _games.remove(g)),
                          child: const Icon(Icons.close,
                              color: _grey, size: 14),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  // ------------------------------------------------------------- step 3

  Widget _stepLinks() {
    final selected = _social.keys.toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
      children: [
        _stepHeader('Links & Contact', 'Where people can find or reach you.'),
        _label('Website'),
        _field(_website, 'https://...', maxLength: 200),
        _label('Social links'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in _platforms)
              _chip(p, _social.containsKey(p), () {
                setState(() {
                  if (_social.containsKey(p)) {
                    _social.remove(p);
                  } else {
                    _social[p] = '';
                  }
                });
              }),
          ],
        ),
        for (final p in selected) ...[
          _label(p),
          _field(
            _socialController(p),
            '$p link (https://...)',
            maxLength: 200,
          ),
        ],
        _label('Primary call to action'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in _ctas)
              _chip(c, _cta == c, () => setState(() => _cta = c)),
          ],
        ),
        _label('Business email'),
        _field(_bizEmail, 'partnerships@company.com', maxLength: 120),
        _label('Support email'),
        _field(_supEmail, 'support@company.com', maxLength: 120),
        const SizedBox(height: 16),
        _toggle('Show business email on profile', _showBizEmail,
            (v) => setState(() => _showBizEmail = v)),
        _toggle('Allow direct messages', _allowDms,
            (v) => setState(() => _allowDms = v)),
        _toggle('Allow people to follow you', _allowFollows,
            (v) => setState(() => _allowFollows = v)),
      ],
    );
  }

  final Map<String, TextEditingController> _socialCtrls = {};

  TextEditingController _socialController(String platform) {
    final existing = _socialCtrls[platform];
    if (existing != null) return existing;
    final c = TextEditingController(text: _social[platform] ?? '');
    c.addListener(() {
      _social[platform] = c.text;
    });
    _socialCtrls[platform] = c;
    return c;
  }

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 13.5),
            ),
          ),
          Transform.scale(
            scale: 0.8,
            child: Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: Colors.black,
              activeTrackColor: Colors.white,
              inactiveThumbColor: const Color(0xFF9A9AA2),
              inactiveTrackColor: const Color(0xFF1E1E24),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- step 4

  Widget _reviewRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(color: _grey, fontSize: 12.5),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepReview() {
    final p = widget.profile;
    final verified = p['is_verified'] == true;
    final links = [
      for (final e in _social.entries)
        if (e.value.trim().isNotEmpty) '${e.key}: ${e.value.trim()}',
    ].join('\n');

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
      children: [
        _stepHeader('Review', 'Check everything before saving.'),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _fill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      _display.text.trim().isEmpty
                          ? 'Official Account'
                          : _display.text.trim(),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.verified_rounded,
                      color: Colors.white, size: 16),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '@${_username.text.trim().toLowerCase()}',
                style: const TextStyle(color: _grey, fontSize: 12.5),
              ),
              if (_tagline.text.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  _tagline.text.trim(),
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    verified
                        ? Icons.verified_rounded
                        : Icons.hourglass_empty_rounded,
                    size: 15,
                    color: verified ? Colors.white : _grey,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    verified ? 'Verification approved' : 'Verification pending',
                    style: TextStyle(
                      color: verified ? Colors.white : _grey,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _reviewRow('Category', _category ?? ''),
        _reviewRow('Org name', _org.text.trim()),
        _reviewRow('Country', _country),
        _reviewRow('Founded', _foundedYear == null ? '' : '$_foundedYear'),
        _reviewRow('Games', _games.join(', ')),
        _reviewRow('Website', _website.text.trim()),
        _reviewRow('Social links', links),
        _reviewRow('CTA', _cta),
        _reviewRow('Business email', _bizEmail.text.trim()),
        _reviewRow('Support email', _supEmail.text.trim()),
        _reviewRow('Show business email', _showBizEmail ? 'Yes' : 'No'),
        _reviewRow('Allow DMs', _allowDms ? 'Yes' : 'No'),
        _reviewRow('Allow follows', _allowFollows ? 'Yes' : 'No'),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _fill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _line),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline_rounded, color: _grey, size: 16),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Changes to official identity are logged and may require re-review.',
                  style: TextStyle(color: _grey, fontSize: 12, height: 1.35),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------- build

  Widget _topBar() {
    return SizedBox(
      height: 50,
      child: Stack(
        children: [
          const Center(
            child: Text(
              'Official Profile Setup',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              onPressed: _saving ? null : _back,
              icon: const Icon(Icons.chevron_left,
                  color: Colors.white, size: 30),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                '${_step + 1}/4',
                style: const TextStyle(color: _grey, fontSize: 12.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar() {
    final isLast = _step == 3;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Row(
        children: [
          if (_step > 0)
            Expanded(
              child: OutlinedButton(
                onPressed: _saving ? null : _back,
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
            flex: 2,
            child: FilledButton(
              onPressed: _saving ? null : _next,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : Text(
                      isLast ? 'Save' : 'Next',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            SizedBox(height: top),
            _topBar(),
            const SizedBox(height: 2),
            Expanded(
              child: PageView(
                controller: _pageCtrl,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _stepIdentity(),
                  _stepAbout(),
                  _stepLinks(),
                  _stepReview(),
                ],
              ),
            ),
            _bottomBar(),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// SEARCH SHEETS
// =========================================================================

class _SearchSheet extends StatefulWidget {
  const _SearchSheet({
    required this.title,
    required this.hint,
    required this.items,
    required this.current,
  });

  final String title;
  final String hint;
  final List<String> items;
  final String current;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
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
        ? widget.items
        : widget.items.where((e) => e.toLowerCase().contains(q)).toList();

    return SafeArea(
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.65,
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.title,
                    style: const TextStyle(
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
                    color: const Color(0xFF1A1A1F),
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
                          decoration: InputDecoration(
                            hintText: widget.hint,
                            hintStyle: const TextStyle(
                                color: _grey, fontSize: 13.5),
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
                          final item = filtered[i];
                          final on = item == widget.current;
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => Navigator.of(context).pop(item),
                            child: Container(
                              height: 44,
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
                                  Expanded(
                                    child: Text(
                                      item,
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

class _MultiSearchSheet extends StatefulWidget {
  const _MultiSearchSheet({
    required this.title,
    required this.hint,
    required this.items,
    required this.initial,
    required this.max,
  });

  final String title;
  final String hint;
  final List<String> items;
  final List<String> initial;
  final int max;

  @override
  State<_MultiSearchSheet> createState() => _MultiSearchSheetState();
}

class _MultiSearchSheetState extends State<_MultiSearchSheet> {
  final _ctrl = TextEditingController();
  late final Set<String> _selected;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _selected = {...widget.initial};
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.items
        : widget.items.where((e) => e.toLowerCase().contains(q)).toList();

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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: Row(
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${_selected.length}/${widget.max} selected',
                      style: const TextStyle(color: _grey, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1A1F),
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
                          decoration: InputDecoration(
                            hintText: widget.hint,
                            hintStyle: const TextStyle(
                                color: _grey, fontSize: 13.5),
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
                          final item = filtered[i];
                          final on = _selected.contains(item);
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              setState(() {
                                if (on) {
                                  _selected.remove(item);
                                } else if (_selected.length < widget.max) {
                                  _selected.add(item);
                                }
                              });
                            },
                            child: Container(
                              height: 44,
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
                                  Expanded(
                                    child: Text(
                                      item,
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    if (_selected.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(_selected.clear),
                        child: const Text('Clear',
                            style: TextStyle(color: _grey)),
                      ),
                    const Spacer(),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 10),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20)),
                      ),
                      onPressed: () =>
                          Navigator.of(context).pop(_selected.toList()),
                      child: const Text(
                        'Done',
                        style: TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}