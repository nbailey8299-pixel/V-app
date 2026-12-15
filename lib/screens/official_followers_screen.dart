import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show VAvatar;
import 'profile_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1E1E1E);

/// Who follows an Official account (the latest 200).
class OfficialFollowersScreen extends StatefulWidget {
  const OfficialFollowersScreen({super.key, required this.userId});

  final String userId;

  @override
  State<OfficialFollowersScreen> createState() =>
      _OfficialFollowersScreenState();
}

class _OfficialFollowersScreenState extends State<OfficialFollowersScreen> {
  final _sb = Supabase.instance.client;

  late Future<List<Map<String, dynamic>>> _people = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await _sb
        .rpc('official_followers', params: {'p_user': widget.userId});

    return [
      for (final r in (rows as List)) Map<String, dynamic>.from(r as Map),
    ];
  }

  Future<void> _refresh() async {
    setState(() => _people = _load());
    try {
      await _people;
    } catch (_) {}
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
          'Followers',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _line),
        ),
      ),
      body: RefreshIndicator(
        color: Colors.black,
        backgroundColor: Colors.white,
        onRefresh: _refresh,
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _people,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              );
            }

            if (snap.hasError) {
              return ListView(children: [
                const SizedBox(height: 120),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Text(
                    'Could not load followers.\n\n${snap.error}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _grey, fontSize: 12),
                  ),
                ),
              ]);
            }

            final people = snap.data ?? [];

            if (people.isEmpty) {
              return ListView(children: const [
                SizedBox(height: 120),
                Center(
                  child: Text(
                    'No followers yet.',
                    style: TextStyle(color: _grey, fontSize: 15),
                  ),
                ),
              ]);
            }

            return ListView.builder(
              itemCount: people.length,
              itemBuilder: (context, i) {
                final p = people[i];
                final name =
                    (p['display_name'] ?? p['username'] ?? 'V user').toString();

                return InkWell(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          ProfileScreen(userId: p['user_id'].toString()),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        VAvatar(url: p['avatar_url']?.toString(), size: 46),
                        const SizedBox(width: 12),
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
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (p['is_verified'] == true) ...[
                                    const SizedBox(width: 5),
                                    const VerifiedBadge(size: 15),
                                  ],
                                ],
                              ),
                              if ((p['username'] ?? '').toString().isNotEmpty)
                                Text(
                                  '@${p['username']}',
                                  style: const TextStyle(
                                    color: _grey,
                                    fontSize: 13,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
