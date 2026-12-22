import 'dart:convert';
import 'package:flutter/services.dart';

/// Backward-compatible translation store supporting TR/EN by default and
/// seamless runtime registration for future locales (ES, DE, FR, etc.).
class AppTranslations {
  AppTranslations._();
  static final AppTranslations instance = AppTranslations._();

  static const List<String> supportedLocales = ['tr', 'en', 'es', 'de', 'fr'];
  static const List<String> bundledLocales = ['tr', 'en'];

  final Map<String, Map<String, dynamic>> _cache = {};

  Future<void> loadAll() async {
    for (final lang in bundledLocales) {
      final raw = await rootBundle.loadString('assets/translations/$lang.json');
      _cache[lang] = jsonDecode(raw) as Map<String, dynamic>;
    }
  }

  /// Registers an additional locale pack (e.g., ES, DE, FR) without code changes.
  void registerLocale(String langCode, Map<String, dynamic> data) {
    _cache[langCode.toLowerCase()] = data;
  }

  bool isLocaleLoaded(String langCode) =>
      _cache.containsKey(langCode.toLowerCase());

  String t(String lang, String key, {Map<String, String>? params}) {
    final code = lang.toLowerCase();
    final value = _lookup(_cache[code], key) ??
        _lookup(_cache['tr'], key) ??
        key;
    if (params == null || params.isEmpty) return value;
    var out = value;
    params.forEach((k, v) {
      out = out.replaceAll('{$k}', v);
    });
    return out;
  }

  String? _lookup(Map<String, dynamic>? root, String key) {
    if (root == null) return null;
    dynamic current = root;
    for (final part in key.split('.')) {
      if (current is Map<String, dynamic> && current.containsKey(part)) {
        current = current[part];
      } else {
        return null;
      }
    }
    return current?.toString();
  }
}

/// Extensible localization facade for QuiZapp social & UI strings.
class AppLocalizations {
  const AppLocalizations(this.languageCode);

  final String languageCode;

  static const List<String> supportedCodes = AppTranslations.supportedLocales;

  String tr(String key, {Map<String, String>? params}) =>
      AppTranslations.instance.t(languageCode, key, params: params);

  String get encryptedLabel {
    switch (languageCode.toLowerCase()) {
      case 'en':
        return 'End-to-end encrypted';
      case 'es':
        return 'Cifrado de extremo a extremo';
      case 'de':
        return 'Ende-zu-Ende-verschlüsselt';
      case 'fr':
        return 'Chiffré de bout en bout';
      default:
        return 'Uçtan uca şifreli';
    }
  }

  String get findRandomOpponent {
    switch (languageCode.toLowerCase()) {
      case 'en':
        return 'Find Random Opponent';
      case 'es':
        return 'Buscar rival aleatorio';
      case 'de':
        return 'Zufälligen Gegner finden';
      case 'fr':
        return 'Trouver un adversaire';
      default:
        return 'Rastgele Rakip Bul';
    }
  }
}
