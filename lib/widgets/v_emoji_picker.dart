import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<List<String>> vPrefList(String key) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getStringList(key) ?? const [];
}

Future<void> vSaveList(String key, Iterable<String> values) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(key, values.toList());
}

class _Emoji {
  const _Emoji(this.char, this.keywords);
  final String char;
  final String keywords;
}

class _EmojiCat {
  const _EmojiCat(this.name, this.icon, this.items);
  final String name;
  final IconData icon;
  final List<_Emoji> items;
}

final List<_EmojiCat> _emojiCats = [
  _EmojiCat('Smileys', Icons.emoji_emotions_outlined, const [
    _Emoji('😀', 'grin smile happy'),
    _Emoji('😃', 'smile happy open'),
    _Emoji('😄', 'smile happy'),
    _Emoji('😁', 'grin beam'),
    _Emoji('😆', 'laugh happy'),
    _Emoji('😅', 'sweat smile'),
    _Emoji('😂', 'laugh tears lol'),
    _Emoji('🤣', 'rofl laugh'),
    _Emoji('😊', 'blush smile'),
    _Emoji('😇', 'angel halo'),
    _Emoji('🙂', 'slight smile'),
    _Emoji('🙃', 'upside down'),
    _Emoji('😉', 'wink'),
    _Emoji('😍', 'love eyes heart'),
    _Emoji('🥰', 'love hearts smile'),
    _Emoji('😘', 'kiss heart'),
    _Emoji('😋', 'yum tongue'),
    _Emoji('😜', 'wink tongue'),
    _Emoji('😎', 'cool sunglasses'),
    _Emoji('🤩', 'star eyes wow'),
    _Emoji('🥳', 'party celebrate'),
    _Emoji('😏', 'smirk'),
    _Emoji('😒', 'unamused'),
    _Emoji('😞', 'sad disappointed'),
    _Emoji('😔', 'pensive sad'),
    _Emoji('😟', 'worried'),
    _Emoji('😕', 'confused'),
    _Emoji('🙁', 'frown sad'),
    _Emoji('☹️', 'frown sad'),
    _Emoji('😣', 'persevere'),
    _Emoji('😖', 'confounded'),
    _Emoji('😫', 'tired'),
    _Emoji('😩', 'weary'),
    _Emoji('🥺', 'pleading puppy'),
    _Emoji('😢', 'cry sad tear'),
    _Emoji('😭', 'sob cry loud'),
    _Emoji('😤', 'triumph huff'),
    _Emoji('😠', 'angry'),
    _Emoji('😡', 'rage angry red'),
    _Emoji('🤬', 'cuss swear angry'),
    _Emoji('🤯', 'mind blown'),
    _Emoji('😳', 'flushed shock'),
    _Emoji('🥵', 'hot sweat'),
    _Emoji('🥶', 'cold freeze'),
    _Emoji('😱', 'scream shock'),
    _Emoji('😨', 'fear scared'),
    _Emoji('😰', 'anxious sweat'),
    _Emoji('😥', 'sad relieved'),
    _Emoji('😓', 'downcast sweat'),
    _Emoji('🤗', 'hug smile'),
    _Emoji('🤔', 'think'),
    _Emoji('🤭', 'hand mouth giggle'),
    _Emoji('🤫', 'shush quiet'),
    _Emoji('😶', 'no mouth'),
    _Emoji('😐', 'neutral'),
    _Emoji('😑', 'expressionless'),
    _Emoji('😬', 'grimace'),
    _Emoji('🙄', 'eye roll'),
    _Emoji('😯', 'hushed'),
    _Emoji('😮', 'open mouth wow'),
    _Emoji('😲', 'astonished'),
    _Emoji('🥱', 'yawn'),
    _Emoji('😴', 'sleep zzz'),
    _Emoji('🤤', 'drool'),
    _Emoji('😪', 'sleepy'),
    _Emoji('😵', 'dizzy'),
    _Emoji('🤐', 'zip mouth'),
    _Emoji('🥴', 'woozy'),
    _Emoji('🤢', 'nausea sick'),
    _Emoji('🤮', 'vomit'),
    _Emoji('🤧', 'sneeze'),
    _Emoji('😷', 'mask sick'),
    _Emoji('🤒', 'thermometer sick'),
    _Emoji('🤕', 'bandage hurt'),
    _Emoji('🤑', 'money mouth'),
    _Emoji('🤠', 'cowboy hat'),
    _Emoji('😈', 'devil purple'),
    _Emoji('👿', 'devil angry'),
    _Emoji('👹', 'ogre'),
    _Emoji('👺', 'goblin'),
    _Emoji('🤡', 'clown'),
    _Emoji('💩', 'poop'),
    _Emoji('👻', 'ghost'),
    _Emoji('💀', 'skull dead'),
    _Emoji('☠️', 'skull crossbones'),
    _Emoji('👽', 'alien'),
    _Emoji('👾', 'alien monster'),
    _Emoji('🤖', 'robot'),
    _Emoji('🎃', 'pumpkin halloween'),
  ]),
  _EmojiCat('Gestures', Icons.back_hand_outlined, const [
    _Emoji('👍', 'thumbs up like'),
    _Emoji('👎', 'thumbs down dislike'),
    _Emoji('👌', 'ok hand'),
    _Emoji('✌️', 'peace victory'),
    _Emoji('🤞', 'cross fingers'),
    _Emoji('🤟', 'love you'),
    _Emoji('🤘', 'rock horns'),
    _Emoji('🤙', 'call me'),
    _Emoji('👈', 'left'),
    _Emoji('👉', 'right'),
    _Emoji('👆', 'up'),
    _Emoji('👇', 'down'),
    _Emoji('☝️', 'point up'),
    _Emoji('✋', 'stop hand'),
    _Emoji('🤚', 'raised back hand'),
    _Emoji('🖐️', 'hand fingers'),
    _Emoji('🖖', 'vulcan'),
    _Emoji('👋', 'wave hello bye'),
    _Emoji('🤝', 'handshake deal'),
    _Emoji('🙏', 'pray thanks please'),
    _Emoji('✍️', 'write'),
    _Emoji('💪', 'strong muscle'),
    _Emoji('🦾', 'mechanical arm'),
    _Emoji('🖕', 'middle finger'),
  ]),
  _EmojiCat('Hearts', Icons.favorite_border, const [
    _Emoji('❤️', 'heart red love'),
    _Emoji('🧡', 'heart orange'),
    _Emoji('💛', 'heart yellow'),
    _Emoji('💚', 'heart green'),
    _Emoji('💙', 'heart blue'),
    _Emoji('💜', 'heart purple'),
    _Emoji('🖤', 'heart black'),
    _Emoji('🤍', 'heart white'),
    _Emoji('🤎', 'heart brown'),
    _Emoji('💔', 'broken heart'),
    _Emoji('❣️', 'heart exclamation'),
    _Emoji('💕', 'two hearts'),
    _Emoji('💞', 'revolving hearts'),
    _Emoji('💓', 'beating heart'),
    _Emoji('💗', 'growing heart'),
    _Emoji('💖', 'sparkling heart'),
    _Emoji('💘', 'heart arrow'),
    _Emoji('💝', 'heart gift'),
    _Emoji('💟', 'heart decoration'),
  ]),
  _EmojiCat('Gaming', Icons.sports_esports_outlined, const [
    _Emoji('🎮', 'game controller gaming'),
    _Emoji('🕹️', 'joystick arcade'),
    _Emoji('🎯', 'target bullseye'),
    _Emoji('🏆', 'trophy win'),
    _Emoji('🥇', 'gold medal first'),
    _Emoji('🥈', 'silver medal second'),
    _Emoji('🥉', 'bronze medal third'),
    _Emoji('⚽', 'football soccer'),
    _Emoji('🏀', 'basketball'),
    _Emoji('🏈', 'american football'),
    _Emoji('⚾', 'baseball'),
    _Emoji('🎾', 'tennis'),
    _Emoji('🏐', 'volleyball'),
    _Emoji('🎱', 'pool 8 ball'),
    _Emoji('🏓', 'ping pong'),
    _Emoji('🏸', 'badminton'),
    _Emoji('🥊', 'boxing glove'),
    _Emoji('🥋', 'martial arts'),
    _Emoji('🎲', 'dice game'),
    _Emoji('♟️', 'chess'),
    _Emoji('🧩', 'puzzle'),
    _Emoji('🎰', 'slot machine'),
    _Emoji('🎳', 'bowling'),
    _Emoji('🎸', 'guitar music'),
    _Emoji('🎧', 'headphones music'),
    _Emoji('🎤', 'mic sing'),
    _Emoji('🎬', 'clapper movie'),
    _Emoji('📱', 'phone mobile'),
    _Emoji('💻', 'laptop computer'),
    _Emoji('🖥️', 'desktop pc'),
    _Emoji('⌨️', 'keyboard'),
    _Emoji('🖱️', 'mouse'),
  ]),
  _EmojiCat('Objects', Icons.category_outlined, const [
    _Emoji('🔥', 'fire hot lit'),
    _Emoji('✨', 'sparkles shine'),
    _Emoji('⚡', 'lightning bolt'),
    _Emoji('💥', 'boom collision'),
    _Emoji('💫', 'dizzy star'),
    _Emoji('💦', 'sweat droplets'),
    _Emoji('💨', 'dash wind'),
    _Emoji('🎉', 'party popper'),
    _Emoji('🎊', 'confetti'),
    _Emoji('🎈', 'balloon'),
    _Emoji('🎁', 'gift present'),
    _Emoji('🎂', 'cake birthday'),
    _Emoji('🍕', 'pizza'),
    _Emoji('🍔', 'burger'),
    _Emoji('🍟', 'fries'),
    _Emoji('🌮', 'taco'),
    _Emoji('🍿', 'popcorn'),
    _Emoji('☕', 'coffee'),
    _Emoji('🍺', 'beer'),
    _Emoji('🍻', 'cheers beers'),
    _Emoji('🥂', 'champagne toast'),
    _Emoji('🚀', 'rocket launch'),
    _Emoji('🛸', 'ufo'),
    _Emoji('🌍', 'earth world'),
    _Emoji('🌙', 'moon'),
    _Emoji('⭐', 'star'),
    _Emoji('☀️', 'sun'),
    _Emoji('🌈', 'rainbow'),
    _Emoji('☔', 'umbrella rain'),
    _Emoji('❄️', 'snowflake'),
    _Emoji('💧', 'drop water'),
    _Emoji('🕶️', 'sunglasses'),
    _Emoji('👑', 'crown king'),
    _Emoji('💎', 'diamond gem'),
    _Emoji('💯', 'hundred 100'),
    _Emoji('✅', 'check done'),
    _Emoji('❌', 'cross no'),
    _Emoji('❗', 'exclamation'),
    _Emoji('❓', 'question'),
  ]),
];

Widget vEmojiRow(
  List<String> favs,
  void Function(String emoji) onPick,
  VoidCallback onMore,
) {
  final shown = favs.isEmpty ? const ['❤️', '😂', '👍', '🔥', '😮'] : favs;
  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final e in shown.take(5))
          GestureDetector(
            onTap: () => onPick(e),
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF1C202B),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF2C3344)),
              ),
              child: Text(e, style: const TextStyle(fontSize: 19)),
            ),
          ),
        GestureDetector(
          onTap: onMore,
          child: Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFF1C202B),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF2C3344)),
            ),
            child: const Icon(Icons.add_rounded, color: Colors.white70, size: 20),
          ),
        ),
      ],
    ),
  );
}

Future<String?> vAskEmoji(BuildContext context) async {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF14171F),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => const _EmojiPickerSheet(),
  );
}

class _EmojiPickerSheet extends StatefulWidget {
  const _EmojiPickerSheet();

  @override
  State<_EmojiPickerSheet> createState() => _EmojiPickerSheetState();
}

class _EmojiPickerSheetState extends State<_EmojiPickerSheet> {
  final _search = TextEditingController();
  List<String> _recent = [];
  int _cat = 0;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() => _recent = prefs.getStringList('v_recent_emojis') ?? []);
    }
  }

  Future<void> _pick(String emoji) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('v_recent_emojis') ?? [];
    list.remove(emoji);
    list.insert(0, emoji);
    await prefs.setStringList('v_recent_emojis', list.take(24).toList());
    if (mounted) Navigator.of(context).pop(emoji);
  }

  List<String> _searchResults() {
    final q = _q.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final seen = <String>{};
    final out = <String>[];
    for (final c in _emojiCats) {
      for (final e in c.items) {
        if (e.char.contains(q) || e.keywords.contains(q)) {
          if (seen.add(e.char)) out.add(e.char);
        }
      }
    }
    return out;
  }

  List<String> _visible() {
    if (_q.trim().isNotEmpty) return _searchResults();
    if (_cat == 0) return _recent;
    return [for (final e in _emojiCats[_cat - 1].items) e.char];
  }

  @override
  Widget build(BuildContext context) {
    final items = _visible();
    final h = MediaQuery.of(context).size.height * 0.68;

    return SafeArea(
      child: SizedBox(
        height: h,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFF3A3F4B),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Choose reaction',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1F29),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF2A2F3D)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search, color: Color(0xFF8A8A8A), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _search,
                        onChanged: (v) => setState(() => _q = v),
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          hintText: 'Search emoji or keyword',
                          hintStyle: TextStyle(
                            color: Color(0xFF8A8A8A),
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                    if (_q.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _search.clear();
                          setState(() => _q = '');
                        },
                        child: const Icon(Icons.close, color: Color(0xFF8A8A8A), size: 18),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  _catChip(
                    index: 0,
                    label: 'Recent',
                    icon: Icons.history_rounded,
                  ),
                  for (var i = 0; i < _emojiCats.length; i++)
                    _catChip(
                      index: i + 1,
                      label: _emojiCats[i].name,
                      icon: _emojiCats[i].icon,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        _q.isNotEmpty
                            ? 'No emoji matches "$_q".'
                            : (_cat == 0 ? 'No recent emoji yet.\nPick one below.' : 'No emoji here.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFF8A8A8A), fontSize: 13),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 8,
                        mainAxisSpacing: 6,
                        crossAxisSpacing: 6,
                      ),
                      itemCount: items.length,
                      itemBuilder: (context, i) {
                        final e = items[i];
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _pick(e),
                          child: Center(
                            child: Text(
                              e,
                              style: const TextStyle(fontSize: 26),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _catChip({required int index, required String label, required IconData icon}) {
    final on = _cat == index && _q.isEmpty;
    return GestureDetector(
      onTap: () => setState(() {
        _cat = index;
        _q = '';
        _search.clear();
      }),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: on ? const Color(0xFF2A2F3D) : const Color(0xFF171A22),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: on ? const Color(0xFF4A5165) : const Color(0xFF252A36),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: on ? Colors.white : const Color(0xFF8A8A8A)),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: on ? Colors.white : const Color(0xFF8A8A8A),
                fontSize: 12,
                fontWeight: on ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}