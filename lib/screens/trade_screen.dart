import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_screen.dart';

const _bg = Color(0xFF000000);
const _card = Color(0xFF111111);
const _card2 = Color(0xFF161616);
const _border = Color(0xFF242424);
const _grey = Color(0xFF8A8A8A);
const _amber = Color(0xFFE0A24A);
const _red = Color(0xFFF43F5E);
const _ok = Color(0xFF3DDC84);

const _countriesRaw =
    'Afghanistan|AF,Albania|AL,Algeria|DZ,Andorra|AD,Angola|AO,Antigua and Barbuda|AG,'
    'Argentina|AR,Armenia|AM,Australia|AU,Austria|AT,Azerbaijan|AZ,Bahamas|BS,Bahrain|BH,'
    'Bangladesh|BD,Barbados|BB,Belarus|BY,Belgium|BE,Belize|BZ,Benin|BJ,Bhutan|BT,'
    'Bolivia|BO,Bosnia and Herzegovina|BA,Botswana|BW,Brazil|BR,Brunei|BN,Bulgaria|BG,'
    'Burkina Faso|BF,Burundi|BI,Cabo Verde|CV,Cambodia|KH,Cameroon|CM,Canada|CA,'
    'Central African Republic|CF,Chad|TD,Chile|CL,China|CN,Colombia|CO,Comoros|KM,'
    'Congo|CG,DR Congo|CD,Costa Rica|CR,Côte d’Ivoire|CI,Croatia|HR,Cuba|CU,Cyprus|CY,'
    'Czechia|CZ,Denmark|DK,Djibouti|DJ,Dominica|DM,Dominican Republic|DO,Ecuador|EC,'
    'Egypt|EG,El Salvador|SV,Equatorial Guinea|GQ,Eritrea|ER,Estonia|EE,Eswatini|SZ,'
    'Ethiopia|ET,Fiji|FJ,Finland|FI,France|FR,Gabon|GA,Gambia|GM,Georgia|GE,Germany|DE,'
    'Ghana|GH,Greece|GR,Grenada|GD,Guatemala|GT,Guinea|GN,Guinea-Bissau|GW,Guyana|GY,'
    'Haiti|HT,Honduras|HN,Hong Kong|HK,Hungary|HU,Iceland|IS,India|IN,Indonesia|ID,'
    'Iran|IR,Iraq|IQ,Ireland|IE,Israel|IL,Italy|IT,Jamaica|JM,Japan|JP,Jordan|JO,'
    'Kazakhstan|KZ,Kenya|KE,Kiribati|KI,Kuwait|KW,Kyrgyzstan|KG,Laos|LA,Latvia|LV,'
    'Lebanon|LB,Lesotho|LS,Liberia|LR,Libya|LY,Liechtenstein|LI,Lithuania|LT,Luxembourg|LU,'
    'Madagascar|MG,Malawi|MW,Malaysia|MY,Maldives|MV,Mali|ML,Malta|MT,Marshall Islands|MH,'
    'Mauritania|MR,Mauritius|MU,Mexico|MX,Micronesia|FM,Moldova|MD,Monaco|MC,Mongolia|MN,'
    'Montenegro|ME,Morocco|MA,Mozambique|MZ,Myanmar|MM,Namibia|NA,Nauru|NR,Nepal|NP,'
    'Netherlands|NL,New Zealand|NZ,Nicaragua|NI,Niger|NE,Nigeria|NG,North Korea|KP,'
    'North Macedonia|MK,Norway|NO,Oman|OM,Pakistan|PK,Palau|PW,Palestine|PS,Panama|PA,'
    'Papua New Guinea|PG,Paraguay|PY,Peru|PE,Philippines|PH,Poland|PL,Portugal|PT,'
    'Qatar|QA,Romania|RO,Russia|RU,Rwanda|RW,Saint Kitts and Nevis|KN,Saint Lucia|LC,'
    'Saint Vincent and the Grenadines|VC,Samoa|WS,San Marino|SM,Sao Tome and Principe|ST,'
    'Saudi Arabia|SA,Senegal|SN,Serbia|RS,Seychelles|SC,Sierra Leone|SL,Singapore|SG,'
    'Slovakia|SK,Slovenia|SI,Solomon Islands|SB,Somalia|SO,South Africa|ZA,South Korea|KR,'
    'South Sudan|SS,Spain|ES,Sri Lanka|LK,Sudan|SD,Suriname|SR,Sweden|SE,Switzerland|CH,'
    'Syria|SY,Taiwan|TW,Tajikistan|TJ,Tanzania|TZ,Thailand|TH,Timor-Leste|TL,Togo|TG,'
    'Tonga|TO,Trinidad and Tobago|TT,Tunisia|TN,Turkey|TR,Turkmenistan|TM,Tuvalu|TV,'
    'Uganda|UG,Ukraine|UA,United Arab Emirates|AE,United Kingdom|GB,United States|US,'
    'Uruguay|UY,Uzbekistan|UZ,Vanuatu|VU,Vatican City|VA,Venezuela|VE,Vietnam|VN,'
    'Yemen|YE,Zambia|ZM,Zimbabwe|ZW';

class _Country {
  final String name;
  final String code;
  final String flag;
  const _Country(this.name, this.code, this.flag);
}

String _flagOf(String code) {
  if (code.length != 2) return '🌍';
  return String.fromCharCodes(
    code.toUpperCase().codeUnits.map((u) => 0x1F1E6 + (u - 65)),
  );
}

final List<_Country> _allCountries = _countriesRaw.split(',').map((s) {
  final p = s.split('|');
  return _Country(p[0], p[1], _flagOf(p[1]));
}).toList();

const _currenciesRaw =
    'USD|\$,US Dollar,NGN|₦,Nigerian Naira,GBP|£,British Pound,EUR|€,Euro,'
    'CAD|CA\$,Canadian Dollar,AUD|A\$,Australian Dollar,GHS|₵,Ghanaian Cedi,'
    'KES|KSh,Kenyan Shilling,ZAR|R,South African Rand,INR|₹,Indian Rupee,'
    'JPY|¥,Japanese Yen,CNY|¥,Chinese Yuan,AED|د.إ,UAE Dirham,SAR|﷼,Saudi Riyal,'
    'BRL|R\$,Brazilian Real,MXN|MX\$,Mexican Peso,CHF|CHF,Swiss Franc,'
    'SEK|kr,Swedish Krona,NOK|kr,Norwegian Krone,DKK|kr,Danish Krone,'
    'PLN|zł,Polish Zloty,TRY|₺,Turkish Lira,EGP|E£,Egyptian Pound,'
    'MAD|DH,Moroccan Dirham,TZS|TSh,Tanzanian Shilling,UGX|USh,Ugandan Shilling,'
    'XOF|CFA,West African CFA,XAF|FCFA,Central African CFA,RWF|FRw,Rwandan Franc,'
    'ZMW|ZK,Zambian Kwacha,PHP|₱,Philippine Peso,IDR|Rp,Indonesian Rupiah,'
    'MYR|RM,Malaysian Ringgit,SGD|S\$,Singapore Dollar,THB|฿,Thai Baht,'
    'VND|₫,Vietnamese Dong,PKR|₨,Pakistani Rupee,BDT|৳,Bangladeshi Taka,'
    'KRW|₩,South Korean Won,BWP|P,Botswana Pula,NAD|N\$,Namibian Dollar,'
    'MZN|MT,Mozambican Metical,AOA|Kz,Angolan Kwanza,ETB|Br,Ethiopian Birr,'
    'DZD|دج,Algerian Dinar,TND|د.ت,Tunisian Dinar,KWD|د.ك,Kuwaiti Dinar,'
    'QAR|ر.ق,Qatari Riyal,BHD|.د.ب,Bahraini Dinar,OMR|ر.ع.,Omani Rial';

class _Currency {
  final String code;
  final String symbol;
  final String name;
  const _Currency(this.code, this.symbol, this.name);
}

final List<_Currency> _allCurrencies = _currenciesRaw.split(',').map((s) {
  final p = s.split('|');
  return _Currency(p[0], p[1], p[2]);
}).toList();

class TradeScreen extends StatefulWidget {
  const TradeScreen({super.key});

  @override
  State<TradeScreen> createState() => _TradeScreenState();
}

class _TradeScreenState extends State<TradeScreen> {
  final _sb = Supabase.instance.client;

  bool _loading = true;
  bool _unlocked = false;
  int _totalUsers = 0;
  int _requiredUsers = 3000;
  int _tab = 0; // 0 Browse, 1 My Listings
  String _category = 'All';
  String _search = '';
  bool _showWarn = true;

  List<Map<String, dynamic>> _listings = [];
  Map<String, Map<String, dynamic>> _profiles = {};
  String _myCountry = 'Nigeria';
  String _myCountryCode = 'NG';
  String _myCurrency = 'USD';
  Set<String> _blocked = {};
  Set<String> _reviewed = {};
  Map<String, Map<String, dynamic>> _stats = {};

  String get _me => _sb.auth.currentUser?.id ?? '';

  static const _cats = ['All', 'Phones', 'PC', 'Others', 'Accounts'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(m),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ));
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final myProf = await _sb
          .from('profiles')
          .select('country')
          .eq('id', _me)
          .maybeSingle();
      final cRaw = (myProf?['country'] ?? '').toString().trim();
      if (cRaw.isNotEmpty) {
        final match = _allCountries.where(
          (e) =>
              e.name.toLowerCase() == cRaw.toLowerCase() ||
              e.code.toLowerCase() == cRaw.toLowerCase(),
        );
        if (match.isNotEmpty) {
          _myCountry = match.first.name;
          _myCountryCode = match.first.code;
          _myCurrency = _defaultCurrencyForCode(_myCountryCode);
        } else {
          _myCountry = cRaw;
        }
      }

      final gate = await _sb.rpc('get_trade_gate_status');
      final map = Map<String, dynamic>.from(gate as Map);
      final unlocked = map['unlocked'] == true;
      _totalUsers = (map['total_users'] as num?)?.toInt() ?? 0;
      _requiredUsers = (map['required_users'] as num?)?.toInt() ?? 3000;

      List<Map<String, dynamic>> rows = [];
      Map<String, Map<String, dynamic>> profs = {};

      if (unlocked) {
        final raw = await _sb
            .from('trade_listings')
            .select()
            .eq('status', 'active')
            .order('created_at', ascending: false)
            .limit(120);
        rows = [for (final r in raw) Map<String, dynamic>.from(r as Map)];

        // my sold items, and things I bought (so I can rate the seller)
        try {
          final extra = await _sb
              .from('trade_listings')
              .select()
              .eq('status', 'sold')
              .or('seller_id.eq.$_me,sold_to.eq.$_me')
              .order('created_at', ascending: false)
              .limit(50);
          rows.addAll([
            for (final r in extra) Map<String, dynamic>.from(r as Map),
          ]);
        } catch (_) {}
        try {
          final b = await _sb
              .from('trade_blocks')
              .select('blocked_id')
              .eq('blocker_id', _me);
          _blocked = {for (final r in b) r['blocked_id'].toString()};
          final rv = await _sb
              .from('trade_reviews')
              .select('listing_id')
              .eq('reviewer_id', _me);
          _reviewed = {for (final r in rv) r['listing_id'].toString()};
        } catch (_) {}
        final sIds = {
          for (final r in rows) r['seller_id'].toString()
        }.toList();
        if (sIds.isNotEmpty) {
          final pr = await _sb
              .from('profiles')
              .select('id, username, display_name, avatar_url, is_verified, account_type')
              .inFilter('id', sIds);
          profs = {
            for (final p in pr)
              p['id'].toString(): Map<String, dynamic>.from(p as Map),
          };
        }
      }

      if (rows.isNotEmpty) {
        try {
          final ids = {for (final r in rows) r['seller_id'].toString()}.toList();
          final st = await _sb.rpc('get_trade_seller_stats', params: {'p_ids': ids});
          _stats = {
            for (final x in (st as List))
              x['seller_id'].toString(): Map<String, dynamic>.from(x as Map),
          };
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _unlocked = unlocked;
        _listings = rows;
        _profiles = profs;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _toast('Could not load Trade');
    }
  }

  String _defaultCurrencyForCode(String cc) {
    switch (cc) {
      case 'NG':
        return 'NGN';
      case 'GB':
        return 'GBP';
      case 'GH':
        return 'GHS';
      case 'KE':
        return 'KES';
      case 'ZA':
        return 'ZAR';
      case 'CA':
        return 'CAD';
      case 'AU':
        return 'AUD';
      case 'IN':
        return 'INR';
      case 'JP':
        return 'JPY';
      case 'CN':
        return 'CNY';
      case 'AE':
        return 'AED';
      case 'DE':
      case 'FR':
      case 'ES':
      case 'IT':
      case 'NL':
      case 'IE':
      case 'PT':
        return 'EUR';
      default:
        return 'USD';
    }
  }

  String _fmtPrice(Map<String, dynamic> item) {
    final p = item['price'];
    if (p == null) return 'Swap';
    final numVal = p is num ? p : double.tryParse(p.toString());
    if (numVal == null) return '${item['currency'] ?? ''} $p';
    final cur = (item['currency'] ?? 'USD').toString().toUpperCase();
    final sym = _allCurrencies
        .where((c) => c.code == cur)
        .map((c) => c.symbol)
        .firstOrNull ??
        '';
    final str = numVal == numVal.roundToDouble()
        ? numVal.toStringAsFixed(0)
        : numVal.toStringAsFixed(2);
    return '$sym$str';
  }

  Future<void> _copyInvite() async {
    await Clipboard.setData(ClipboardData(text: 'https://v.app/invite'));
    _toast('Invite link copied! Share to unlock Trade');
  }

  Future<void> _deleteListing(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card2,
        title: const Text('Delete listing?',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: _grey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: _red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _sb.from('trade_listings').update({'status': 'removed'}).eq('id', id);
      await _load();
      _toast('Listing deleted');
    } catch (_) {
      _toast('Could not delete');
    }
  }

  Future<void> _proposeSwap(Map<String, dynamic> item) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card2,
        title: const Text('Propose Swap',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'What are you offering?',
            hintStyle: TextStyle(color: _grey),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: _grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final text = ctrl.text.trim();
    if (text.isEmpty) return;
    try {
      await _sb.from('trade_offers').insert({
        'listing_id': item['id'],
        'sender_id': _me,
        'offer_text': text,
      });
      _toast('Swap offer sent');
    } catch (_) {
      _toast('Could not send offer');
    }
  }

  Future<void> _messageSeller(Map<String, dynamic> item) async {
    final sellerId = item['seller_id'].toString();
    if (sellerId == _me) return;
    try {
      final cid = await _sb.rpc('start_chat', params: {'other': sellerId});
      if (!mounted) return;
      final prof = _profiles[sellerId];
      final name = (prof?['display_name'] ?? prof?['username'] ?? 'Seller').toString();
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId: cid.toString(),
          otherId: sellerId,
          name: name,
          avatarUrl: prof?['avatar_url']?.toString(),
        ),
      ));
    } catch (_) {
      _toast('Could not open chat');
    }
  }

  void _showItemSheet(Map<String, dynamic> item) {
    final seller = _profiles[item['seller_id'].toString()];
    final username = (seller?['username'] ?? 'seller').toString();
    final isOfficial = seller?['account_type']?.toString() == 'official';
    final isVerified = seller?['is_verified'] == true;
    final mine = item['seller_id'].toString() == _me;
    final flag = (item['country_flag'] ?? '🌍').toString();
    final country = (item['country'] ?? '').toString();
    final cat = (item['category'] ?? 'Others').toString();
    final tos = item['tos_restricted'] == true;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card2,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'UID: #${item['id'].toString().substring(0, 8).toUpperCase()} • $cat',
                        style: const TextStyle(color: _grey, fontSize: 11.5),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close, color: Colors.white, size: 20),
                    ),
                  ],
                ),
                Text(
                  item['title']?.toString() ?? '',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text('@$username',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600)),
                                if (isVerified) ...[
                                  const SizedBox(width: 5),
                                  const Icon(Icons.verified,
                                      color: Color(0xFF4F8FE8), size: 14),
                                ],
                                if (isOfficial) ...[
                                  const SizedBox(width: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: _ok.withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text('Official',
                                        style: TextStyle(
                                            color: _ok, fontSize: 9)),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text('$flag $country',
                                style: const TextStyle(
                                    color: _grey, fontSize: 11.5)),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(_fmtPrice(item),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700)),
                          const Text('Direct / Swap',
                              style: TextStyle(color: _ok, fontSize: 11)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if ((item['description'] ?? '').toString().isNotEmpty)
                  Text(
                    item['description'].toString(),
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 13.5, height: 1.4),
                  ),
                const SizedBox(height: 12),
                if (tos)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _amber.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _amber.withOpacity(0.5)),
                    ),
                    child: const Text(
                      '⚠ ToS Restricted: Some publishers prohibit account sales/transfers. V is an independent platform and is not affiliated with or endorsed by any game publisher.',
                      style: TextStyle(color: _amber, fontSize: 11.5, height: 1.35),
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if ((item['condition_specs'] ?? '').toString().isNotEmpty)
                      _specBox('Condition / Specs',
                          item['condition_specs'].toString()),
                    _specBox('Category', cat),
                    _specBox('Country', '$flag $country'),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _ok.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _ok.withOpacity(0.35)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.shield_outlined, color: _ok, size: 18),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Trade is direct buyer/seller connection. V does not hold escrow. Verify details and follow publisher policies before trading.',
                          style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                              height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _reviewsBlock(item['seller_id'].toString()),
                if (!mine && item['status'] != 'sold')
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: _border),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _proposeSwap(item);
                          },
                          child: const Text('Propose Swap'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _messageSeller(item);
                          },
                          child: const Text('Message Seller'),
                        ),
                      ),
                    ],
                  )
                else if (item['status'] == 'sold')
                  const Center(
                    child: Text('Sold',
                        style: TextStyle(color: _amber, fontSize: 14)),
                  )
                else
                  Column(children: [
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _markSold(item);
                        },
                        child: const Text('Mark as sold'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _red,
                          side: const BorderSide(color: _red),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _deleteListing(item['id'].toString());
                        },
                        child: const Text('Delete Listing'),
                      ),
                    ),
                  ]),
                if (!mine)
                  Center(
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _reportListing(item);
                        },
                        child: Text('Report listing',
                            style: const TextStyle(
                                color: Color(0xFF8A8A8A), fontSize: 12.5)),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _reportSeller(item);
                        },
                        child: Text('Report seller',
                            style: const TextStyle(
                                color: Color(0xFF8A8A8A), fontSize: 12.5)),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _blockSeller(item);
                        },
                        child: Text('Block seller',
                            style: const TextStyle(
                                color: Color(0xFF8A8A8A), fontSize: 12.5)),
                      ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _stat(String sellerId) {
    final st = _stats[sellerId];
    if (st == null) return '';
    final deals = (st['deals'] as num?)?.toInt() ?? 0;
    final n = (st['review_count'] as num?)?.toInt() ?? 0;
    final avg = st['avg_rating'];
    final parts = <String>[
      if (n > 0 && avg != null) '★ $avg',
      if (deals > 0) '$deals deal${deals == 1 ? '' : 's'}',
    ];
    return parts.isEmpty ? '' : ' · ${parts.join(' · ')}';
  }

  Widget _reviewsBlock(String sellerId) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _sb
          .from('trade_reviews')
          .select('rating, comment')
          .eq('seller_id', sellerId)
          .order('created_at', ascending: false)
          .limit(3),
      builder: (context, snap) {
        final rows = snap.data ?? const <Map<String, dynamic>>[];
        final stat = _stat(sellerId);
        if (rows.isEmpty && stat.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Seller reviews$stat',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${'★' * ((r['rating'] as num?)?.toInt() ?? 0)}'
                  '  ${(r['comment'] ?? '').toString()}',
                  style: const TextStyle(color: _grey, fontSize: 12, height: 1.3),
                ),
              ),
          ]),
        );
      },
    );
  }

  Future<String?> _askReason(List<String> reasons) {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Why are you reporting this?',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600)),
          ),
          for (final r in reasons)
            ListTile(
              title: Text(r, style: const TextStyle(color: Colors.white)),
              onTap: () => Navigator.of(sheet).pop(r),
            ),
        ]),
      ),
    );
  }

  Future<void> _reportSeller(Map<String, dynamic> item) async {
    final reason = await _askReason(
        ['Scammer', 'Fake identity', 'Harassment', 'Other']);
    if (reason == null) return;
    try {
      await _sb.from('trade_user_reports').insert({
        'reporter_id': _me,
        'reported_id': item['seller_id'],
        'reason': reason,
      });
      _toast('Thanks, we will review this seller.');
    } catch (_) {
      _toast('Could not send the report.');
    }
  }

  Future<void> _blockSeller(Map<String, dynamic> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card2,
        title: const Text('Block this seller?',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        content: const Text('Their listings will be hidden from you.',
            style: TextStyle(color: _grey)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: _grey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Block', style: TextStyle(color: _red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _sb.from('trade_blocks').insert({
        'blocker_id': _me,
        'blocked_id': item['seller_id'],
      });
      await _load();
      _toast('Seller blocked');
    } catch (_) {
      _toast('Could not block');
    }
  }

  Future<void> _markSold(Map<String, dynamic> item) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card2,
        title: const Text('Mark as sold',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: "Buyer's @username",
            hintStyle: TextStyle(color: _grey),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: _grey)),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(ctx, ctrl.text.trim().replaceFirst('@', '')),
            child: const Text('Confirm', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    try {
      final p = await _sb
          .from('profiles')
          .select('id')
          .ilike('username', name.replaceAll('_', r'\_'))
          .maybeSingle();
      if (p == null) {
        _toast('No user with that username');
        return;
      }
      final buyer = p['id'].toString();
      if (buyer == _me) {
        _toast('The buyer cannot be you');
        return;
      }
      await _sb.from('trade_listings').update({
        'status': 'sold',
        'sold_to': buyer,
        'sold_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', item['id']);
      try {
        final cid = await _sb.rpc('start_chat', params: {'other': buyer});
        await _sb.from('messages').insert({
          'conversation_id': cid.toString(),
          'sender_id': _me,
          'body':
              'I marked "${item['title']}" as sold to you. Open Trade to rate me.',
        });
      } catch (_) {}
      await _load();
      _toast('Marked as sold');
    } catch (_) {
      _toast('Could not mark as sold');
    }
  }

  Future<void> _rateSeller(Map<String, dynamic> item) async {
    var stars = 5;
    final ctrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card2,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Rate this seller',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600)),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  onPressed: () => setS(() => stars = i),
                  icon: Icon(i <= stars ? Icons.star : Icons.star_border,
                      color: _amber, size: 32),
                ),
            ]),
            TextField(
              controller: ctrl,
              maxLength: 200,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'How was the deal? (optional)',
                hintStyle: TextStyle(color: _grey),
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Submit'),
              ),
            ),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await _sb.from('trade_reviews').insert({
        'listing_id': item['id'],
        'seller_id': item['seller_id'],
        'reviewer_id': _me,
        'rating': stars,
        'comment': ctrl.text.trim().isEmpty ? null : ctrl.text.trim(),
      });
      await _load();
      _toast('Thanks for your review');
    } catch (_) {
      _toast('Could not send the review');
    }
  }

  Future<void> _reportListing(Map<String, dynamic> item) async {
    const reasons = [
      'Scam or fake listing',
      'Stolen or hacked account',
      'Prohibited item',
      'Other',
    ];
    final reason = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Why are you reporting this?',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600)),
          ),
          for (final r in reasons)
            ListTile(
              title: Text(r, style: const TextStyle(color: Colors.white)),
              onTap: () => Navigator.of(sheet).pop(r),
            ),
        ]),
      ),
    );
    if (reason == null) return;
    try {
      await _sb.from('trade_reports').insert({
        'listing_id': item['id'],
        'reporter_id': _me,
        'reason': reason,
      });
      _toast('Thanks, we will review this listing.');
    } catch (_) {
      _toast('Could not send the report.');
    }
  }

  Widget _specBox(String label, String value) {
    return Container(
      width: 170,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: _grey, fontSize: 10.5)),
          const SizedBox(height: 3),
          Text(value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Future<void> _openListSheet() async {
    final titleCtrl = TextEditingController();
    final condCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    String cat = 'Phones';
    _Country selectedCountry = _allCountries.firstWhere(
      (c) => c.code == _myCountryCode,
      orElse: () => _allCountries.firstWhere((c) => c.code == 'NG'),
    );
    _Currency selectedCur = _allCurrencies.firstWhere(
      (c) => c.code == _myCurrency,
      orElse: () => _allCurrencies.first,
    );
    bool confirmed = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card2,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final isAcc = cat == 'Accounts';

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('List an Item',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 19,
                                      fontWeight: FontWeight.w700)),
                              Text('Phones, PCs, accessories, or others',
                                  style: TextStyle(color: _grey, fontSize: 12)),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close,
                              color: Colors.white, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _dropBox(
                            label: 'Category',
                            value: cat,
                            onTap: () async {
                              final v = await _pickString(ctx, 'Category',
                                  ['Phones', 'PC', 'Others', 'Accounts'], cat);
                              if (v != null) setS(() => cat = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _dropBox(
                            label: 'Country',
                            value: '${selectedCountry.flag} ${selectedCountry.name}',
                            onTap: () async {
                              final c = await _pickCountry(ctx, selectedCountry);
                              if (c != null) setS(() => selectedCountry = c);
                            },
                          ),
                        ),
                      ],
                    ),
                    if (isAcc) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _amber.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _amber.withOpacity(0.5)),
                        ),
                        child: const Text(
                          'IMPORTANT: Some game publishers prohibit account sales or transfers. Trading accounts may violate publisher Terms of Service and could result in account restrictions or permanent bans. V is an independent platform and is not affiliated with or endorsed by any game publisher.',
                          style: TextStyle(color: _amber, fontSize: 11, height: 1.35),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    _inputBox('Item Title', titleCtrl, 'e.g. Redmi a3pro'),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _inputBox(
                              'Condition / Specs', condCtrl, 'e.g. Used • Like New'),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 100,
                          child: _inputBox('Price', priceCtrl, '56',
                              keyboard: TextInputType.number),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _dropBox(
                      label: 'Currency',
                      value: '${selectedCur.code} (${selectedCur.symbol})',
                      onTap: () async {
                        final cur = await _pickCurrency(ctx, selectedCur);
                        if (cur != null) setS(() => selectedCur = cur);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: descCtrl,
                      maxLines: 3,
                      style: const TextStyle(color: Colors.white, fontSize: 13.5),
                      decoration: _dec('Accurate Description',
                          'Battery health, included accessories, flaws, pickup/shipping details...'),
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      onTap: () => setS(() => confirmed = !confirmed),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _card,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _border),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              confirmed
                                  ? Icons.check_box_rounded
                                  : Icons.check_box_outline_blank,
                              color: confirmed ? Colors.white : _grey,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'I confirm this listing contains accurate information and complies with applicable platform and manufacturer policies.',
                                style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                    height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                          disabledBackgroundColor: _border,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: !confirmed
                            ? null
                            : () async {
                                final title = titleCtrl.text.trim();
                                if (title.isEmpty) {
                                  _toast('Enter an item title');
                                  return;
                                }
                                try {
                                  await _sb.from('trade_listings').insert({
                                    'seller_id': _me,
                                    'category': cat,
                                    'country': selectedCountry.name,
                                    'country_code': selectedCountry.code,
                                    'country_flag': selectedCountry.flag,
                                    'title': title,
                                    'condition_specs': condCtrl.text.trim(),
                                    'price': double.tryParse(priceCtrl.text.trim()),
                                    'currency': selectedCur.code,
                                    'tos_restricted': isAcc,
                                    'description': descCtrl.text.trim(),
                                    'status': 'active',
                                  });
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  await _load();
                                  _toast('Listing published');
                                } catch (_) {
                                  _toast('Could not publish listing');
                                }
                              },
                        child: const Text('Publish Listing',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  InputDecoration _dec(String label, String hint) => InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(color: _grey, fontSize: 12),
        hintStyle: const TextStyle(color: Color(0xFF555555), fontSize: 12.5),
        filled: true,
        fillColor: _card,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.white54),
        ),
      );

  Widget _inputBox(String label, TextEditingController ctrl, String hint,
      {TextInputType? keyboard}) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboard,
      style: const TextStyle(color: Colors.white, fontSize: 13.5),
      decoration: _dec(label, hint),
    );
  }

  Widget _dropBox(
      {required String label,
      required String value,
      required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: _grey, fontSize: 10.5)),
            const SizedBox(height: 3),
            Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down,
                    color: _grey, size: 18),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _pickString(
      BuildContext ctx, String title, List<String> items, String current) {
    return showModalBottomSheet<String>(
      context: ctx,
      backgroundColor: _card2,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (s) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(title,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final it in items)
                    ListTile(
                      title: Text(it,
                          style: TextStyle(
                              color: it == current ? Colors.white : Colors.white70,
                              fontWeight: it == current
                                  ? FontWeight.w600
                                  : FontWeight.w400)),
                      trailing: it == current
                          ? const Icon(Icons.check, color: Colors.white, size: 18)
                          : null,
                      onTap: () => Navigator.pop(s, it),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<_Country?> _pickCountry(BuildContext ctx, _Country current) {
    String q = '';
    return showModalBottomSheet<_Country>(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: _card2,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (s) => StatefulBuilder(
        builder: (s, setS) {
          final list = _allCountries.where((c) {
            final qq = q.trim().toLowerCase();
            if (qq.isEmpty) return true;
            return c.name.toLowerCase().contains(qq) ||
                c.code.toLowerCase().contains(qq);
          }).toList();

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.75,
            child: Column(
              children: [
                const SizedBox(height: 12),
                const Text('Select Country',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    onChanged: (v) => setS(() => q = v),
                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                    decoration: _dec('Search country', 'Type country or code...'),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final c = list[i];
                      final sel = c.code == current.code;
                      return ListTile(
                        dense: true,
                        leading: Text(c.flag, style: const TextStyle(fontSize: 20)),
                        title: Text(c.name,
                            style: TextStyle(
                                color: sel ? Colors.white : Colors.white70,
                                fontSize: 14)),
                        trailing: sel
                            ? const Icon(Icons.radio_button_checked,
                                color: Colors.white, size: 18)
                            : null,
                        onTap: () => Navigator.pop(s, c),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<_Currency?> _pickCurrency(BuildContext ctx, _Currency current) {
    String q = '';
    return showModalBottomSheet<_Currency>(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: _card2,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (s) => StatefulBuilder(
        builder: (s, setS) {
          final list = _allCurrencies.where((c) {
            final qq = q.trim().toLowerCase();
            if (qq.isEmpty) return true;
            return c.code.toLowerCase().contains(qq) ||
                c.name.toLowerCase().contains(qq);
          }).toList();

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.7,
            child: Column(
              children: [
                const SizedBox(height: 12),
                const Text('Select Currency',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    onChanged: (v) => setS(() => q = v),
                    style: const TextStyle(color: Colors.white, fontSize: 13.5),
                    decoration: _dec('Search currency', 'e.g. USD, NGN, GBP...'),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final c = list[i];
                      final sel = c.code == current.code;
                      return ListTile(
                        dense: true,
                        title: Text('${c.code} (${c.symbol})',
                            style: TextStyle(
                                color: sel ? Colors.white : Colors.white70,
                                fontSize: 14,
                                fontWeight: sel
                                    ? FontWeight.w600
                                    : FontWeight.w400)),
                        subtitle: Text(c.name,
                            style:
                                const TextStyle(color: _grey, fontSize: 12)),
                        trailing: sel
                            ? const Icon(Icons.check, color: Colors.white, size: 18)
                            : null,
                        onTap: () => Navigator.pop(s, c),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        bottom: false,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: Colors.white))
            : _unlocked
                ? _buildUnlocked()
                : _buildLocked(),
      ),
    );
  }

  Widget _buildLocked() {
    final progress = _requiredUsers <= 0
        ? 0.0
        : (_totalUsers / _requiredUsers).clamp(0.0, 1.0);
    final pct = (progress * 100).round();
    final rem = (_requiredUsers - _totalUsers).clamp(0, _requiredUsers);

    return RefreshIndicator(
      onRefresh: _load,
      color: Colors.white,
      backgroundColor: _card,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 80, 24, 30),
        children: [
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _border),
              ),
              child: const Icon(Icons.lock_outline,
                  color: Colors.white70, size: 30),
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _border),
              ),
              child: const Text('UNLOCK SOON',
                  style: TextStyle(
                      color: _grey,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8)),
            ),
          ),
          const SizedBox(height: 14),
          const Center(
            child: Text('Trade is almost here',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Trade remains locked until the community reaches $_requiredUsers users. Help grow the platform to unlock marketplace listings.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _grey, fontSize: 13, height: 1.4),
            ),
          ),
          const SizedBox(height: 24),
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
                    Text('$_totalUsers / $_requiredUsers users',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                    const Spacer(),
                    Text('$pct%',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    backgroundColor: _border,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('$rem more users needed to unlock Trade',
                      style: const TextStyle(color: _grey, fontSize: 11.5)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Center(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _copyInvite,
              icon: const Icon(Icons.share_outlined, size: 17),
              label: const Text('Invite Friends to Unlock',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnlocked() {
    final myCount = _listings
        .where((e) =>
            e['seller_id'].toString() == _me && e['status'] == 'active')
        .length;

    final filtered = _listings.where((e) {
      final sid = e['seller_id'].toString();
      if (_tab == 1 && sid != _me) return false;
      if (_tab == 0) {
        if (_blocked.contains(sid)) return false;
        if (e['status'] == 'sold') {
          // only show what I bought and have not rated yet
          if (e['sold_to']?.toString() != _me ||
              _reviewed.contains(e['id'].toString())) {
            return false;
          }
        }
      }
      if (_category != 'All' && e['category'].toString() != _category) {
        return false;
      }
      final q = _search.trim().toLowerCase();
      if (q.isEmpty) return true;
      final seller = _profiles[e['seller_id'].toString()];
      final uname = (seller?['username'] ?? '').toString().toLowerCase();
      return e['title'].toString().toLowerCase().contains(q) ||
          (e['description'] ?? '').toString().toLowerCase().contains(q) ||
          (e['country'] ?? '').toString().toLowerCase().contains(q) ||
          (e['category'] ?? '').toString().toLowerCase().contains(q) ||
          uname.contains(q);
    }).toList();

    return RefreshIndicator(
      onRefresh: _load,
      color: Colors.white,
      backgroundColor: _card,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
        children: [
          Row(
            children: [
              const Text('Trade',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700)),
              const Spacer(),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _openListSheet,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('List Item',
                    style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_showWarn)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFF1D170C),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _amber.withOpacity(0.55)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded,
                          color: _amber, size: 18),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text('IMPORTANT ACCOUNT TRADING WARNING',
                            style: TextStyle(
                                color: _amber,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4)),
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _showWarn = false),
                        child: const Icon(Icons.close,
                            color: _amber, size: 16),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Some game publishers prohibit the sale or transfer of gaming accounts. Trading such accounts may violate their Terms of Service and could result in account restrictions or permanent bans.\n\nBefore listing or purchasing an account, ensure that the transaction complies with the game\'s policies.\n\nV is an independent platform and is not affiliated with or endorsed by any game publisher.',
                    style: TextStyle(
                        color: Colors.white70, fontSize: 11.5, height: 1.4),
                  ),
                ],
              ),
            ),
          TextField(
            onChanged: (v) => setState(() => _search = v),
            style: const TextStyle(color: Colors.white, fontSize: 13.5),
            decoration: _dec(
                'Search phones, PCs, gear, country, sellers...', ''),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _tab = 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: _tab == 0 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Text('Browse',
                          style: TextStyle(
                              color: _tab == 0 ? Colors.black : _grey,
                              fontSize: 13,
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _tab = 1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: _tab == 1 ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('My Listings',
                              style: TextStyle(
                                  color: _tab == 1 ? Colors.black : _grey,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: _tab == 1
                                  ? Colors.black
                                  : const Color(0xFF222222),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text('$myCount',
                                style: TextStyle(
                                    color: _tab == 1 ? Colors.white : _grey,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final c in _cats) ...[
                  GestureDetector(
                    onTap: () => setState(() => _category = c),
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: _category == c ? Colors.white : _card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: _category == c ? Colors.white : _border),
                      ),
                      child: Text(
                        c,
                        style: TextStyle(
                          color: _category == c ? Colors.black : Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 50),
              child: Center(
                child: Text(
                  _tab == 1
                      ? 'You have no listings yet.'
                      : 'No listings found.',
                  style: const TextStyle(color: _grey, fontSize: 13),
                ),
              ),
            )
          else
            for (final item in filtered) _listingCard(item),
        ],
      ),
    );
  }

  Widget _listingCard(Map<String, dynamic> item) {
    final seller = _profiles[item['seller_id'].toString()];
    final username = (seller?['username'] ?? 'seller').toString();
    final mine = item['seller_id'].toString() == _me;
    final flag = (item['country_flag'] ?? '🌍').toString();
    final country = (item['country'] ?? '').toString();
    final cat = (item['category'] ?? 'Others').toString();
    final cond = (item['condition_specs'] ?? '').toString();
    final desc = (item['description'] ?? '').toString();
    final tos = item['tos_restricted'] == true;

    return GestureDetector(
      onTap: () => _showItemSheet(item),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _pill(cat, Colors.white),
                const SizedBox(width: 6),
                _pill('$flag $country', Colors.white70),
                if (item['status'] == 'sold') ...[
                  const SizedBox(width: 6),
                  _pill('Sold', _amber),
                ],
                if (tos) ...[
                  const SizedBox(width: 6),
                  _pill('⚠ ToS Restricted', _amber),
                ],
                const Spacer(),
                Text(_fmtPrice(item),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 10),
            Text(item['title']?.toString() ?? '',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700)),
            if (desc.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(desc,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _grey, fontSize: 12, height: 1.35)),
            ],
            if (cond.isNotEmpty) ...[
              const SizedBox(height: 8),
              _pill(cond, Colors.white70),
            ],
            const SizedBox(height: 10),
            const Divider(color: _border, height: 1),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text('@$username${_stat(item['seller_id'].toString())}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _grey, fontSize: 12)),
                ),
                GestureDetector(
                  onTap: () {
                    if (item['status'] == 'sold' && !mine) {
                      _rateSeller(item);
                    } else if (_tab == 1 && mine && item['status'] == 'active') {
                      _deleteListing(item['id'].toString());
                    } else {
                      _showItemSheet(item);
                    }
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C1C1C),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _border),
                    ),
                    child: Text(
                      item['status'] == 'sold'
                          ? (mine ? 'Sold' : 'Rate seller')
                          : (_tab == 1 && mine ? 'Delete' : 'View Item'),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: _border),
      ),
      child: Text(text,
          style: TextStyle(
              color: color, fontSize: 10.5, fontWeight: FontWeight.w600)),
    );
  }
}