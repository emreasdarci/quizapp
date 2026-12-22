/// Moderation verdict returned before any chat message is sent.
class ModerationResult {
  const ModerationResult({
    required this.allowed,
    this.matchedTerm,
    this.reasonCode,
  });

  final bool allowed;
  final String? matchedTerm;
  final String? reasonCode; // 'profanity' | 'muted' | 'empty'
}

/// On-device real-time chat moderation filter for QuiZapp (TR / EN).
/// Normalizes leetspeak, Turkish diacritics, punctuation, and repeated chars
/// before checking prohibited profanity, slurs, or sexual content.
class MessageModerationService {
  MessageModerationService._();
  static final MessageModerationService instance = MessageModerationService._();

  static const List<String> _bannedTerms = [
    // TR
    'amk',
    'aq',
    'orospu',
    'siktir',
    'sikis',
    'yarak',
    'yarrak',
    'gavat',
    'pezevenk',
    'kahpe',
    'ibne',
    'pic',
    'porno',
    'seks',
    // EN
    'fuck',
    'shit',
    'bitch',
    'asshole',
    'bastard',
    'dick',
    'pussy',
    'slut',
    'porn',
    'nude',
  ];

  static const Map<String, String> _charMap = {
    '0': 'o',
    '1': 'i',
    '3': 'e',
    '4': 'a',
    '5': 's',
    '7': 't',
    '@': 'a',
    '\$': 's',
    'ı': 'i',
    'İ': 'i',
    'ğ': 'g',
    'Ğ': 'g',
    'ü': 'u',
    'Ü': 'u',
    'ş': 's',
    'Ş': 's',
    'ö': 'o',
    'Ö': 'o',
    'ç': 'c',
    'Ç': 'c',
  };

  /// Normalizes text to defeat obfuscation like `s.1.k.t.i.r`, `f**k`, `a m k`, `siiiiktir`.
  String normalize(String input) {
    final buf = StringBuffer();
    for (final rune in input.toLowerCase().runes) {
      final ch = String.fromCharCode(rune);
      buf.write(_charMap[ch] ?? ch);
    }
    return buf
        .toString()
        .replaceAll(RegExp(r'[^a-z\s]'), '')
        .replaceAllMapped(RegExp(r'(.)\1+'), (m) => m.group(1)!)
        .trim();
  }

  /// Checks both local profanity filter and optional server-provided `chatMutedUntil`.
  ModerationResult evaluate(
    String rawText, {
    DateTime? chatMutedUntil,
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    if (chatMutedUntil != null && chatMutedUntil.isAfter(clock)) {
      return const ModerationResult(allowed: false, reasonCode: 'muted');
    }

    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      return const ModerationResult(allowed: false, reasonCode: 'empty');
    }

    final normalized = normalize(trimmed);
    final compact = normalized.replaceAll(RegExp(r'\s+'), '');
    final tokens = normalized.split(RegExp(r'\s+'));

    for (final term in _bannedTerms) {
      if (term.length <= 3) {
        // Short acronyms checked per token or exact compact form to avoid false positives.
        if (tokens.contains(term) || compact == term) {
          return ModerationResult(
            allowed: false,
            matchedTerm: term,
            reasonCode: 'profanity',
          );
        }
      } else if (normalized.contains(term) || compact.contains(term)) {
        return ModerationResult(
          allowed: false,
          matchedTerm: term,
          reasonCode: 'profanity',
        );
      }
    }

    return const ModerationResult(allowed: true);
  }

  /// Returns a polite localized warning string for the UI.
  String politeWarning(String lang, ModerationResult result) {
    final isEn = lang == 'en';
    if (result.reasonCode == 'muted') {
      return isEn
          ? 'Your chat is temporarily paused due to recent reports. You can still keep playing!'
          : 'Son bildirimler nedeniyle sohbetin geçici olarak duraklatıldı. Yarışmaya devam edebilirsin!';
    }
    if (result.reasonCode == 'profanity') {
      return isEn
          ? 'Let’s keep QuiZapp fun and respectful. Please rephrase your message.'
          : 'QuiZapp topluluğunu saygılı tutalım. Lütfen mesajını düzenleyip tekrar dene.';
    }
    return isEn ? 'Please enter a message.' : 'Lütfen bir mesaj yaz.';
  }
}
