import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persisted user preferences (UI locale, theme mode, audio/haptics).
@immutable
class AppPreferences {
  const AppPreferences({
    this.localeCode = 'en',
    this.themeMode = ThemeMode.system,
    this.soundEnabled = true,
    this.hapticsEnabled = true,
  });

  final String localeCode;
  final ThemeMode themeMode;
  final bool soundEnabled;
  final bool hapticsEnabled;

  Locale get locale => Locale(localeCode == 'ar' ? 'ar' : 'en');

  AppPreferences copyWith({
    String? localeCode,
    ThemeMode? themeMode,
    bool? soundEnabled,
    bool? hapticsEnabled,
  }) {
    return AppPreferences(
      localeCode: localeCode ?? this.localeCode,
      themeMode: themeMode ?? this.themeMode,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
    );
  }
}

/// Abstract repository for encrypted local preferences so storage can be swapped
/// or mocked cleanly in unit and widget tests.
abstract class PreferencesRepository {
  Future<AppPreferences> loadPreferences();
  Future<void> saveLocaleCode(String localeCode);
  Future<void> saveThemeMode(ThemeMode mode);
  Future<void> saveSoundEnabled(bool enabled);
  Future<void> saveHapticsEnabled(bool enabled);
  Future<void> saveCachedNickname(String nickname);
  Future<String?> loadCachedNickname();
  Future<void> clearAll();
}

/// Encrypted local storage backed by `flutter_secure_storage`.
class SecurePreferencesRepository implements PreferencesRepository {
  SecurePreferencesRepository({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
              webOptions: WebOptions(),
            );

  static const String _keyLocale = 'pref_ui_locale';
  static const String _keyTheme = 'pref_theme_mode';
  static const String _keySound = 'pref_sound_enabled';
  static const String _keyHaptics = 'pref_haptics_enabled';
  static const String _keyNickname = 'pref_cached_nickname';

  final FlutterSecureStorage _storage;

  @override
  Future<AppPreferences> loadPreferences() async {
    final locale = await _storage.read(key: _keyLocale);
    final themeRaw = await _storage.read(key: _keyTheme);
    final soundRaw = await _storage.read(key: _keySound);
    final hapticsRaw = await _storage.read(key: _keyHaptics);

    return AppPreferences(
      localeCode: locale == 'ar' ? 'ar' : 'en',
      themeMode: _parseThemeMode(themeRaw),
      soundEnabled: soundRaw != 'false',
      hapticsEnabled: hapticsRaw != 'false',
    );
  }

  @override
  Future<void> saveLocaleCode(String localeCode) async {
    final normalized = localeCode == 'ar' ? 'ar' : 'en';
    await _storage.write(key: _keyLocale, value: normalized);
  }

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    await _storage.write(key: _keyTheme, value: mode.name);
  }

  @override
  Future<void> saveSoundEnabled(bool enabled) async {
    await _storage.write(key: _keySound, value: enabled.toString());
  }

  @override
  Future<void> saveHapticsEnabled(bool enabled) async {
    await _storage.write(key: _keyHaptics, value: enabled.toString());
  }

  @override
  Future<void> saveCachedNickname(String nickname) async {
    await _storage.write(key: _keyNickname, value: nickname);
  }

  @override
  Future<String?> loadCachedNickname() async {
    return _storage.read(key: _keyNickname);
  }

  @override
  Future<void> clearAll() async {
    await _storage.deleteAll();
  }

  ThemeMode _parseThemeMode(String? raw) {
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }
}

final preferencesRepositoryProvider = Provider<PreferencesRepository>((ref) {
  return SecurePreferencesRepository();
});

/// Riverpod notifier managing UI language, theme mode, sound, and haptics.
class PreferencesNotifier extends StateNotifier<AppPreferences> {
  PreferencesNotifier(this._repository) : super(const AppPreferences());

  final PreferencesRepository _repository;

  Future<void> initialize() async {
    state = await _repository.loadPreferences();
  }

  Future<void> setLocaleCode(String localeCode) async {
    final normalized = localeCode == 'ar' ? 'ar' : 'en';
    state = state.copyWith(localeCode: normalized);
    await _repository.saveLocaleCode(normalized);
  }

  Future<void> toggleLocale() async {
    final next = state.localeCode == 'ar' ? 'en' : 'ar';
    await setLocaleCode(next);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _repository.saveThemeMode(mode);
  }

  Future<void> setSoundEnabled(bool enabled) async {
    state = state.copyWith(soundEnabled: enabled);
    await _repository.saveSoundEnabled(enabled);
  }

  Future<void> setHapticsEnabled(bool enabled) async {
    state = state.copyWith(hapticsEnabled: enabled);
    await _repository.saveHapticsEnabled(enabled);
  }

  Future<void> resetAll() async {
    await _repository.clearAll();
    state = const AppPreferences();
  }
}

final preferencesProvider =
    StateNotifierProvider<PreferencesNotifier, AppPreferences>((ref) {
  final repo = ref.watch(preferencesRepositoryProvider);
  return PreferencesNotifier(repo);
});
