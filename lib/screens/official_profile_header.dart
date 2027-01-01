// official_profile_header.dart
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../v_links.dart';
import '../widgets/v_logo.dart';
import 'home_widgets.dart' show vToast;
import 'profile_parts.dart' show linkUri;
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1B1D24);
const _followBlue = Color(0xFF3B82F6);
const _pillBg = Color(0xFF111114);
const _pillBorder = Color(0xFF26262B);

String _fmt(int n) {
  if (n >= 1000000) {
    final v = (n / 1000000).toStringAsFixed(1);
    return '${v.endsWith('.0') ? v.substring(0, v.length - 2) : v}M';
  }
  if (n >= 1000) {
    final v = (n / 1000).toStringAsFixed(1);
    return '${v.endsWith('.0') ? v.substring(0, v.length - 2) : v}K';
  }
  return '$n';
}

const _isoData =
    "AF:Afghanistan|AL:Albania|DZ:Algeria|AS:American Samoa|AD:Andorra|AO:Angola|AI:Anguilla|AG:Antigua and Barbuda|AR:Argentina|AM:Armenia|AW:Aruba|AU:Australia|AT:Austria|AZ:Azerbaijan|BS:Bahamas|BH:Bahrain|BD:Bangladesh|BB:Barbados|BY:Belarus|BE:Belgium|BZ:Belize|BJ:Benin|BM:Bermuda|BT:Bhutan|BO:Bolivia|BA:Bosnia and Herzegovina|BW:Botswana|BR:Brazil|IO:British Indian Ocean Territory|VG:British Virgin Islands|BN:Brunei|BG:Bulgaria|BF:Burkina Faso|BI:Burundi|CV:Cabo Verde|KH:Cambodia|CM:Cameroon|CA:Canada|KY:Cayman Islands|CF:Central African Republic|TD:Chad|CL:Chile|CN:China|CO:Colombia|KM:Comoros|CD:Congo (DRC)|CG:Congo (Republic)|CK:Cook Islands|CR:Costa Rica|CI:Côte d'Ivoire|HR:Croatia|CU:Cuba|CW:Curaçao|CY:Cyprus|CZ:Czechia|DK:Denmark|DJ:Djibouti|DM:Dominica|DO:Dominican Republic|EC:Ecuador|EG:Egypt|SV:El Salvador|GQ:Equatorial Guinea|ER:Eritrea|EE:Estonia|SZ:Eswatini|ET:Ethiopia|FK:Falkland Islands|FO:Faroe Islands|FJ:Fiji|FI:Finland|FR:France|GF:French Guiana|PF:French Polynesia|GA:Gabon|GM:Gambia|GE:Georgia|DE:Germany|GH:Ghana|GI:Gibraltar|GR:Greece|GL:Greenland|GD:Grenada|GP:Guadeloupe|GU:Guam|GT:Guatemala|GG:Guernsey|GN:Guinea|GW:Guinea-Bissau|GY:Guyana|HT:Haiti|HN:Honduras|HK:Hong Kong|HU:Hungary|IS:Iceland|IN:India|ID:Indonesia|IR:Iran|IQ:Iraq|IE:Ireland|IM:Isle of Man|IL:Israel|IT:Italy|JM:Jamaica|JP:Japan|JE:Jersey|JO:Jordan|KZ:Kazakhstan|KE:Kenya|KI:Kiribati|XK:Kosovo|KW:Kuwait|KG:Kyrgyzstan|LA:Laos|LV:Latvia|LB:Lebanon|LS:Lesotho|LR:Liberia|LY:Libya|LI:Liechtenstein|LT:Lithuania|LU:Luxembourg|MO:Macau|MG:Madagascar|MW:Malawi|MY:Malaysia|MV:Maldives|ML:Mali|MT:Malta|MH:Marshall Islands|MQ:Martinique|MR:Mauritania|MU:Mauritius|YT:Mayotte|MX:Mexico|FM:Micronesia|MD:Moldova|MC:Monaco|MN:Mongolia|ME:Montenegro|MS:Montserrat|MA:Morocco|MZ:Mozambique|MM:Myanmar|NA:Namibia|NR:Nauru|NP:Nepal|NL:Netherlands|NC:New Caledonia|NZ:New Zealand|NI:Nicaragua|NE:Niger|NG:Nigeria|NU:Niue|KP:North Korea|MK:North Macedonia|NO:Norway|OM:Oman|PK:Pakistan|PW:Palau|PS:Palestine|PA:Panama|PG:Papua New Guinea|PY:Paraguay|PE:Peru|PH:Philippines|PL:Poland|PT:Portugal|PR:Puerto Rico|QA:Qatar|RE:Réunion|RO:Romania|RU:Russia|RW:Rwanda|BL:Saint Barthélemy|SH:Saint Helena|KN:Saint Kitts and Nevis|LC:Saint Lucia|MF:Saint Martin|PM:Saint Pierre and Miquelon|VC:Saint Vincent and the Grenadines|WS:Samoa|SM:San Marino|ST:São Tomé and Príncipe|SA:Saudi Arabia|SN:Senegal|RS:Serbia|SC:Seychelles|SL:Sierra Leone|SG:Singapore|SX:Sint Maarten|SK:Slovakia|SI:Slovenia|SB:Solomon Islands|SO:Somalia|ZA:South Africa|GS:South Georgia|KR:South Korea|SS:South Sudan|ES:Spain|LK:Sri Lanka|SD:Sudan|SR:Suriname|SJ:Svalbard and Jan Mayen|SE:Sweden|CH:Switzerland|SY:Syria|TW:Taiwan|TJ:Tajikistan|TZ:Tanzania|TH:Thailand|TL:Timor-Leste|TG:Togo|TK:Tokelau|TO:Tonga|TT:Trinidad and Tobago|TN:Tunisia|TR:Turkey|TM:Turkmenistan|TC:Turks and Caicos Islands|TV:Tuvalu|UG:Uganda|UA:Ukraine|AE:United Arab Emirates|GB:United Kingdom|US:United States|UY:Uruguay|VI:US Virgin Islands|UZ:Uzbekistan|VU:Vanuatu|VA:Vatican City|VE:Venezuela|VN:Vietnam|WF:Wallis and Futuna|EH:Western Sahara|YE:Yemen|ZM:Zambia|ZW:Zimbabwe";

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

String _countryLabel(String country) {
  final c = country.trim();
  if (c.isEmpty) return '';
  final flag = _countryFlag(c);
  return flag.isEmpty ? c : '$flag $c';
}

class _LinkEntry {
  const _LinkEntry(this.label, this.url);
  final String label;
  final String url;
}

String _defaultLinkLabel(String url) {
  final host = linkUri(url)?.host.toLowerCase() ?? '';
  bool on(String d) => host == d || host.endsWith('.$d');
  if (on('twitch.tv')) return 'Twitch';
  if (on('youtube.com') || on('youtu.be')) return 'YouTube';
  if (on('discord.gg') || on('discord.com')) return 'Discord';
  if (on('tiktok.com')) return 'TikTok';
  if (on('instagram.com')) return 'Instagram';
  if (on('x.com') || on('twitter.com')) return 'X';
  if (on('facebook.com')) return 'Facebook';
  if (on('kick.com')) return 'Kick';
  if (on('v.com') || on('v.app')) return 'V';
  return 'Link';
}

List<_LinkEntry> _linkEntriesOf(Map<String, dynamic> p) {
  final out = <_LinkEntry>[];
  final seen = <String>{};

  void add(String label, String raw) {
    final s = raw.trim();
    if (s.isEmpty) return;
    final u = linkUri(s);
    if (u == null) return;
    final norm = u.toString();
    if (!seen.add(norm)) return;
    final l = label.trim().isEmpty ? _defaultLinkLabel(norm) : label.trim();
    out.add(_LinkEntry(l, norm));
  }

  final official = p['official_links'];
  if (official is List) {
    for (final l in official) {
      if (l is Map) {
        add((l['label'] ?? '').toString(), (l['url'] ?? '').toString());
      }
    }
  }

  final legacy = p['links'];
  if (legacy is List) {
    for (final l in legacy) {
      add('', l?.toString() ?? '');
    }
  }

  final site = (p['website'] ?? '').toString();
  if (site.trim().isNotEmpty) add('Website', site);

  return out;
}

List<String> _gamesOf(Map<String, dynamic> p) {
  final raw = p['official_games'];
  if (raw is List) {
    return [
      for (final g in raw)
        if (g.toString().trim().isNotEmpty) g.toString().trim(),
    ];
  }
  return const [];
}

String _foundedOf(dynamic raw) {
  if (raw == null) return '';
  final s = raw.toString().trim();
  if (s.isEmpty) return '';
  final y = int.tryParse(s);
  if (y == null) return '';
  return 'Est. $y';
}

Widget _linkIconFor(_LinkEntry e, {Color color = Colors.white70}) {
  final host = linkUri(e.url)?.host.toLowerCase() ?? '';
  bool on(String d) => host == d || host.endsWith('.$d');
  final l = e.label.toLowerCase();

  if (on('v.com') || on('v.app')) {
    return SizedBox(
      width: 22,
      height: 22,
      child: Center(
        child: ColorFiltered(
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          child: const VLogo(width: 18),
        ),
      ),
    );
  }

  FaIconData? icon;
  if (l.contains('discord') || on('discord.gg') || on('discord.com')) {
    icon = FontAwesomeIcons.discord;
  } else if (l.contains('youtube') || on('youtube.com') || on('youtu.be')) {
    icon = FontAwesomeIcons.youtube;
  } else if (l.contains('twitch') || on('twitch.tv')) {
    icon = FontAwesomeIcons.twitch;
  } else if (l.contains('tiktok') || on('tiktok.com')) {
    icon = FontAwesomeIcons.tiktok;
  } else if (l.contains('instagram') || on('instagram.com')) {
    icon = FontAwesomeIcons.instagram;
  } else if (l == 'x' ||
      l.contains('twitter') ||
      on('x.com') ||
      on('twitter.com')) {
    icon = FontAwesomeIcons.xTwitter;
  } else if (l.contains('facebook') || on('facebook.com')) {
    icon = FontAwesomeIcons.facebook;
  } else if (l.contains('app store')) {
    icon = FontAwesomeIcons.appStoreIos;
  } else if (l.contains('play store')) {
    icon = FontAwesomeIcons.googlePlay;
  }

  if (icon != null) return FaIcon(icon, size: 19, color: color);

  if (l.contains('kick') || on('kick.com')) {
    return SizedBox(
      width: 22,
      child: Text(
        'K',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: color,
          fontSize: 19,
          height: 1,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  return Icon(Icons.link_rounded, size: 20, color: color);
}

class OfficialProfileHeader extends StatefulWidget {
  const OfficialProfileHeader({
    super.key,
    required this.userId,
    required this.profile,
    required this.isMe,
    this.onFollowers,
    this.onCommunity,
    this.onMessage,
    this.onEdit,
  });

  final String userId;
  final Map<String, dynamic> profile;
  final bool isMe;
  final VoidCallback? onFollowers;
  final VoidCallback? onCommunity;
  final VoidCallback? onMessage;
  final VoidCallback? onEdit;

  @override
  State<OfficialProfileHeader> createState() => _OfficialProfileHeaderState();
}

class _OfficialProfileHeaderState extends State<OfficialProfileHeader> {
  final _sb = Supabase.instance.client;

  int _followers = 0;
  bool _following = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadFollow();
  }

  Future<void> _loadFollow() async {
    try {
      final r = await _sb
          .rpc('official_follow_info', params: {'p_user': widget.userId});
      final list = r as List;
      if (list.isEmpty || !mounted) return;

      final row = list.first as Map;
      setState(() {
        _followers = (row['follower_count'] as num?)?.toInt() ?? 0;
        _following = row['i_follow'] == true;
      });
    } catch (_) {}
  }

  Future<void> _toggle() async {
    if (_busy) return;
    final want = !_following;
    setState(() {
      _busy = true;
      _following = want;
      _followers = (_followers + (want ? 1 : -1)).clamp(0, 1 << 31);
    });

    void undo() {
      if (!mounted) return;
      setState(() {
        _following = !want;
        _followers = (_followers + (want ? -1 : 1)).clamp(0, 1 << 31);
      });
    }

    try {
      await _sb.rpc('follow_official', params: {
        'p_user': widget.userId,
        'p_follow': want,
      });
    } on PostgrestException catch (e) {
      undo();
      if (mounted) vToast(context, e.message);
    } catch (_) {
      undo();
      if (mounted) vToast(context, 'Could not update. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _shareProfile() {
    vShareLink(
      context,
      vProfileLink(widget.userId),
      subject: 'Check this V profile',
    );
  }

  Future<void> _openLink(String raw) async {
    final u = linkUri(raw);
    if (u == null) {
      if (mounted) vToast(context, 'Invalid link');
      return;
    }
    try {
      final ok = await launchUrl(u, mode: LaunchMode.externalApplication);
      if (!ok && mounted) vToast(context, 'Could not open link');
    } catch (_) {
      if (mounted) vToast(context, 'Could not open link');
    }
  }

  Widget _followButton() {
    return GestureDetector(
      onTap: _toggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _following ? Colors.transparent : _followBlue,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _following ? const Color(0xFF34343A) : _followBlue,
          ),
        ),
        child: Text(
          _following ? 'Following' : 'Follow',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _plainIcon(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }

  Widget _topAvatar(String url) {
    Widget child;
    if (url.isNotEmpty) {
      child = Image.network(
        url,
        width: 60,
        height: 60,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Center(child: VLogo(width: 38)),
      );
    } else {
      child = const Center(child: VLogo(width: 38));
    }
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF141416),
        border: Border.all(color: const Color(0xFF26262B)),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _banner(double top, String cover) {
    return SizedBox(
      width: double.infinity,
      height: top + 132,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.network(
            cover,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            loadingBuilder: (c, child, p) =>
                p == null ? child : const SizedBox.shrink(),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withOpacity(0.45),
                  Colors.transparent,
                  Colors.transparent,
                  Colors.black,
                ],
                stops: const [0.0, 0.28, 0.56, 1.0],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaText(String text, {double maxWidth = 240}) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: _grey, fontSize: 12),
      ),
    );
  }

  List<Widget> _metaPieces(Map<String, dynamic> p) {
    final out = <Widget>[];
    final category = (p['official_category'] ?? '').toString().trim();
    final org = (p['official_org_name'] ?? '').toString().trim();
    final country = (p['official_country'] ?? '').toString().trim();
    final founded = _foundedOf(p['official_founded_year']);

    if (category.isNotEmpty) out.add(_metaText(category, maxWidth: 190));
    if (org.isNotEmpty) out.add(_metaText(org, maxWidth: 170));
    if (country.isNotEmpty) out.add(_metaText(_countryLabel(country)));
    if (founded.isNotEmpty) out.add(_metaText(founded));
    return out;
  }

  Widget _pillButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _pillBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _pillBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white70, size: 14),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openAboutSheet(List<_LinkEntry> entries) {
    final p = widget.profile;
    final name =
        (p['display_name'] ?? p['username'] ?? 'V user').toString().trim();
    final about = (p['official_about'] ?? p['bio'] ?? '').toString().trim();
    final category = (p['official_category'] ?? '').toString().trim();
    final org = (p['official_org_name'] ?? '').toString().trim();
    final country = (p['official_country'] ?? '').toString().trim();
    final founded = _foundedOf(p['official_founded_year']);
    final games = _gamesOf(p);
    final showBiz = p['official_show_business_email'] != false;
    final biz = (p['official_business_email'] ?? '').toString().trim();
    final sup = (p['official_support_email'] ?? '').toString().trim();

    Widget row(String label, String value) {
      if (value.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 112,
              child: Text(
                label,
                style: const TextStyle(color: _grey, fontSize: 12.5),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      );
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF121215),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        final maxH = MediaQuery.of(ctx).size.height * 0.72;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxH),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFF3A3A3A),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Flexible(
                        child: Text(
                          'About',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _grey, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  if (about.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      about,
                      style: const TextStyle(
                        color: Color(0xFFE8E8E8),
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  row('Category', category),
                  row('Organization', org),
                  row('Country', _countryLabel(country)),
                  row('Founded', founded),
                  row('Official games', games.join(', ')),
                  if (showBiz) row('Business email', biz),
                  row('Support email', sup),
                  if (entries.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'LINKS',
                      style: TextStyle(
                        color: _grey,
                        fontSize: 11.5,
                        letterSpacing: 1.0,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final e in entries)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _openLink(e.url),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              _linkIconFor(e, color: Colors.white70),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      e.label,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      e.url,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _grey,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final name = (p['display_name'] ?? p['username'] ?? 'V user').toString();
    final username = (p['username'] ?? '').toString();
    final bio = (p['bio'] ?? '').toString().trim();
    final tagline = (p['official_tagline'] ?? '').toString().trim();
    final avatar = (p['avatar_url'] ?? '').toString().trim();
    final cover = (p['official_cover_url'] ?? '').toString().trim();
    final entries = _linkEntriesOf(p);
    final games = _gamesOf(p);
    final meta = _metaPieces(p);

    final showBiz = p['official_show_business_email'] != false;
    final biz = (p['official_business_email'] ?? '').toString().trim();
    final sup = (p['official_support_email'] ?? '').toString().trim();
    final about = (p['official_about'] ?? p['bio'] ?? '').toString().trim();

    final hasAboutSheet = about.isNotEmpty ||
        entries.isNotEmpty ||
        sup.isNotEmpty ||
        (showBiz && biz.isNotEmpty) ||
        games.isNotEmpty ||
        meta.isNotEmpty;

    String? ctaUrl;
    final site = (p['website'] ?? '').toString().trim();
    if (linkUri(site) != null) {
      ctaUrl = site;
    } else if (entries.isNotEmpty) {
      ctaUrl = entries.first.url;
    }
    final ctaLabel = (p['official_cta'] ?? '').toString().trim().isEmpty
        ? 'Visit'
        : (p['official_cta'] ?? '').toString().trim();

    final top = MediaQuery.of(context).padding.top;
    final hasCover = cover.isNotEmpty;
    final hasBioText = tagline.isEmpty && bio.isNotEmpty;

    final inlineEntries = entries
        .where((e) => ctaUrl == null || e.url != ctaUrl)
        .take(6)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        hasCover ? _banner(top, cover) : SizedBox(height: top + 8),
        if (hasCover) const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const VerifiedBadge(size: 18),
                      ],
                    ),
                    if (username.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '@$username',
                        style: const TextStyle(color: _grey, fontSize: 13.5),
                      ),
                    ],
                    if (tagline.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        tagline,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFD5D5D5),
                          fontSize: 13,
                          height: 1.32,
                        ),
                      ),
                    ] else if (hasBioText) ...[
                      const SizedBox(height: 5),
                      Text(
                        bio,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFD5D5D5),
                          fontSize: 13,
                          height: 1.32,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: _topAvatar(avatar),
              ),
            ],
          ),
        ),
        if (meta.isNotEmpty) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (var i = 0; i < meta.length; i++) ...[
                  if (i > 0)
                    const Text(
                      '•',
                      style: TextStyle(color: _grey, fontSize: 11.5),
                    ),
                  meta[i],
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onFollowers,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.people_alt_rounded,
                        color: Colors.white,
                        size: 17,
                      ),
                      const SizedBox(width: 6),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: _fmt(_followers),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextSpan(
                              text: _followers == 1
                                  ? ' Follower'
                                  : ' Followers',
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                        style: const TextStyle(fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _plainIcon(Icons.share_outlined, _shareProfile),
            ],
          ),
        ),
        if (!widget.isMe) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _followButton(),
                const SizedBox(width: 10),
                if (widget.onMessage != null)
                  _plainIcon(Icons.mail_outline_rounded, widget.onMessage!),
              ],
            ),
          ),
        ],
        if (games.isNotEmpty) ...[
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(left: 16, right: 16),
            child: Row(
              children: [
                for (final g in games)
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _pillBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _pillBorder),
                    ),
                    child: Text(
                      g,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (ctaUrl != null || inlineEntries.isNotEmpty || hasAboutSheet) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (ctaUrl != null)
                  _pillButton(
                    icon: Icons.open_in_new_rounded,
                    label: ctaLabel,
                    onTap: () => _openLink(ctaUrl!),
                  ),
                for (final e in inlineEntries)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openLink(e.url),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 4),
                      child: _linkIconFor(e),
                    ),
                  ),
                if (hasAboutSheet)
                  _pillButton(
                    icon: Icons.info_outline_rounded,
                    label: 'About',
                    onTap: () => _openAboutSheet(entries),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Posts',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Container(width: 48, height: 2, color: Colors.white),
                  ],
                ),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (widget.onCommunity != null) {
                      widget.onCommunity!();
                    } else {
                      vToast(context, 'Community is coming soon');
                    }
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: Text(
                        'Community',
                        style: TextStyle(
                          color: _grey,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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