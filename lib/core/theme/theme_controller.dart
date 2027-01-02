import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';

/// Persistence contract so SharedPreferences can be plugged in seamlessly
/// without blocking offline/web/test builds.
abstract class ThemeStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class DeviceThemeStorage implements ThemeStorage {
  @override
  Future<String?> read(String key) async {
    try {
      return (await SharedPreferences.getInstance()).getString(key) ?? 'dark';
    } catch (_) {
      return 'dark';
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await (await SharedPreferences.getInstance()).setString(key, value);
    } catch (e) {
      debugPrint('Theme preferences unavailable: $e');
    }
  }
}

class MemoryThemeStorage implements ThemeStorage {
  final Map<String, String> _map = {};

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> write(String key, String value) async {
    _map[key] = value;
  }
}

/// Manages Light (default) / Dark / System theme mode with persistence.
class ThemeModeController extends ChangeNotifier {
  ThemeModeController({ThemeStorage? storage})
    : _storage = storage ?? MemoryThemeStorage();

  static final ThemeModeController instance = ThemeModeController(
    storage: DeviceThemeStorage(),
  );
  static const _storageKey = 'quizapp_theme_mode';

  final ThemeStorage _storage;
  Future<void> _pendingWrite = Future.value();
  ThemeMode _mode = ThemeMode.light;

  ThemeMode get mode => _mode;
  bool get isDark => _mode == ThemeMode.dark;

  Future<void> load() async {
    await _pendingWrite;
    final saved = await _storage.read(_storageKey);
    if (saved == 'dark') {
      _mode = ThemeMode.dark;
    } else if (saved == 'system') {
      _mode = ThemeMode.system;
    } else {
      _mode = ThemeMode.light;
    }
    notifyListeners();
  }

  Future<void> setMode(ThemeMode next) async {
    if (_mode == next) return _pendingWrite;
    _mode = next;
    final raw = switch (next) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    // Keep rapid taps ordered even when platform writes take different times.
    final write = _pendingWrite.then((_) => _storage.write(_storageKey, raw));
    _pendingWrite = write.catchError((Object e) {
      debugPrint('Theme persistence failed: $e');
    });
    notifyListeners();
    await write;
  }

  Future<void> toggleLightDark() {
    return setMode(_mode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark);
  }
}
