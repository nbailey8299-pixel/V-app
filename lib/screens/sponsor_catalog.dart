import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

class SponsorCatalog {
  /// Quick suggestions shown directly on the screen (keep to 3).
  static const List<String> topGameSuggestions = [
    'Call of Duty: Mobile',
    'EA Sports FC',
    'Free Fire',
  ];

  static const List<String> topAppSuggestions = [
    'Discord',
    'TikTok',
    'Twitch',
  ];

  /// Single quick suggestion for country.
  static const List<String> topCountrySuggestions = [
    'Nigeria',
  ];

  /// Seed game list (expand to 800+ via asset/Supabase merge).
  static const List<String> allGames = [
    'Apex Legends',
    'Arena of Valor',
    'Among Us',
    'Battlefield 2042',
    'Brawl Stars',
    'Call of Duty: Mobile',
    'Call of Duty: Warzone',
    'Clash of Clans',
    'Clash Royale',
    'Counter-Strike 2',
    'Cyberpunk 2077',
    'Destiny 2',
    'Diablo IV',
    'Dota 2',
    'EA Sports FC',
    'eFootball',
    'Elden Ring',
    'Fall Guys',
    'Fortnite',
    'Free Fire',
    'Genshin Impact',
    'Grand Theft Auto V',
    'Honkai: Star Rail',
    'League of Legends',
    'Minecraft',
    'Mobile Legends: Bang Bang',
    'Overwatch 2',
    'PUBG Mobile',
    'PUBG Mobile Lite',
    'Red Dead Redemption 2',
    'Roblox',
    'Rocket League',
    'Valorant',
    'Wuthering Waves',
    'Zenless Zone Zero',
  ];

  /// Seed app list (expand to 400+ via asset/Supabase merge).
  static const List<String> allApps = [
    'CapCut',
    'Cash App',
    'Discord',
    'Epic Games',
    'Instagram',
    'Kick',
    'OPay',
    'PalmPay',
    'PlayStation App',
    'Reddit',
    'Snapchat',
    'Spotify',
    'Steam',
    'Telegram',
    'Threads',
    'TikTok',
    'Twitch',
    'WhatsApp',
    'X (Twitter)',
    'Xbox',
    'YouTube',
  ];

  /// Seed countries/territories list (target 249 ISO 3166-1 entries).
  static const List<String> allCountries = [
    'Algeria',
    'Angola',
    'Argentina',
    'Australia',
    'Belgium',
    'Brazil',
    'Cameroon',
    'Canada',
    'Chile',
    'China',
    'Colombia',
    'Egypt',
    'Ethiopia',
    'France',
    'Germany',
    'Ghana',
    'India',
    'Indonesia',
    'Italy',
    'Japan',
    'Kenya',
    'Malaysia',
    'Mexico',
    'Morocco',
    'Netherlands',
    'New Zealand',
    'Nigeria',
    'Pakistan',
    'Philippines',
    'Poland',
    'Portugal',
    'Qatar',
    'Saudi Arabia',
    'Senegal',
    'Singapore',
    'South Africa',
    'South Korea',
    'Spain',
    'Sweden',
    'Tanzania',
    'Turkey',
    'Uganda',
    'United Arab Emirates',
    'United Kingdom',
    'United States',
    'Vietnam',
    'Zambia',
    'Zimbabwe',
  ];

  /// Optional runtime loader for full 800+ games, 400+ apps, and 249 countries.
  /// Expected JSON keys: `games`, `apps`, `countries` (lists of strings).
  static Future<SponsorCatalogData> loadFromAsset({
    String assetPath = 'assets/sponsor_catalog.json',
  }) async {
    try {
      final raw = await rootBundle.loadString(assetPath);
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const SponsorCatalogData.fallback();
      }
      return SponsorCatalogData(
        games: _merge(decoded['games'], allGames),
        apps: _merge(decoded['apps'], allApps),
        countries: _merge(decoded['countries'], allCountries),
      );
    } catch (_) {
      return const SponsorCatalogData.fallback();
    }
  }

  static List<String> _merge(dynamic rawList, List<String> fallback) {
    final seen = <String>{};
    final out = <String>[];
    if (rawList is List) {
      for (final item in rawList) {
        final v = item.toString().trim();
        if (v.isEmpty) continue;
        if (seen.add(v.toLowerCase())) out.add(v);
      }
    }
    for (final item in fallback) {
      final v = item.trim();
      if (v.isEmpty) continue;
      if (seen.add(v.toLowerCase())) out.add(v);
    }
    return out;
  }
}

class SponsorCatalogData {
  const SponsorCatalogData({
    required this.games,
    required this.apps,
    required this.countries,
  });

  const SponsorCatalogData.fallback()
      : games = SponsorCatalog.allGames,
        apps = SponsorCatalog.allApps,
        countries = SponsorCatalog.allCountries;

  final List<String> games;
  final List<String> apps;
  final List<String> countries;
}
