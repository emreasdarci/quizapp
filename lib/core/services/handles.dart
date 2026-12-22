const platforms = {
  'Instagram': 'https://www.instagram.com/',
  'TikTok': 'https://www.tiktok.com/@',
  'X': 'https://x.com/',
  'YouTube': 'https://www.youtube.com/@',
  'Letterboxd': 'https://letterboxd.com/',
  'Twitch': 'https://www.twitch.tv/',
};
Map<String, String> checkedHandles(Map input) {
  final result = <String, String>{};
  for (final entry in input.entries) {
    if (!platforms.containsKey(entry.key) || entry.value is! String) {
      throw const FormatException();
    }
    final name = (entry.value as String).trim().replaceFirst(RegExp('^@'), '');
    if (name.isEmpty) continue;
    if (!RegExp(r'^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,39}$').hasMatch(name) ||
        name.contains('..') ||
        name.endsWith('.')) {
      throw FormatException(entry.key);
    }
    result[entry.key] = name;
  }
  return result;
}
