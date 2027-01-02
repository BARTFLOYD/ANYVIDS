import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide settings backed by SharedPreferences. Notifies listeners so the
/// shell can rebuild theme changes live.
class SettingsService extends ChangeNotifier {
  SettingsService._();

  static final SettingsService instance = SettingsService._();

  late final SharedPreferences _prefs;
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _prefs = await SharedPreferences.getInstance();
    _loaded = true;
  }

  bool get _ready => _loaded;

  // ---- keys ----
  static const _kOnboarding = 'onboarding_done';
  static const _kResume = 'resume_enabled';
  static const _kAutoplay = 'autoplay_next';
  static const _kHwDecode = 'hw_decode_default';
  static const _kBioGate = 'biometric_gate';
  static const _kThemeMode = 'theme_mode';
  static const _kAccent = 'accent_argb';
  static const _kDeepScan = 'deep_scan_enabled';

  // ---- getters / setters ----

  bool get onboardingDone => _ready && (_prefs.getBool(_kOnboarding) ?? false);
  Future<void> setOnboardingDone(bool v) async {
    await _prefs.setBool(_kOnboarding, v);
    notifyListeners();
  }

  bool get resumeEnabled => _ready && (_prefs.getBool(_kResume) ?? true);
  Future<void> setResumeEnabled(bool v) async {
    await _prefs.setBool(_kResume, v);
    notifyListeners();
  }

  bool get autoplayNext => _ready && (_prefs.getBool(_kAutoplay) ?? true);
  Future<void> setAutoplayNext(bool v) async {
    await _prefs.setBool(_kAutoplay, v);
    notifyListeners();
  }

  bool get hwDecodeDefault => _ready && (_prefs.getBool(_kHwDecode) ?? true);
  Future<void> setHwDecodeDefault(bool v) async {
    await _prefs.setBool(_kHwDecode, v);
    notifyListeners();
  }

  bool get biometricGate => _ready && (_prefs.getBool(_kBioGate) ?? false);
  Future<void> setBiometricGate(bool v) async {
    await _prefs.setBool(_kBioGate, v);
    notifyListeners();
  }

  ThemeMode get themeMode {
    if (!_ready) return ThemeMode.system;
    switch (_prefs.getString(_kThemeMode)) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final s = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await _prefs.setString(_kThemeMode, s);
    notifyListeners();
  }

  /// Accent color as ARGB int. Default: indigo.
  int get accentArgb => _ready ? (_prefs.getInt(_kAccent) ?? 0xFFE25B2A) : 0xFFE25B2A;

  Future<void> setAccentArgb(int argb) async {
    await _prefs.setInt(_kAccent, argb);
    notifyListeners();
  }

  /// When true, library uses Rust recursive full-filesystem scan (All-files).
  /// Single-user build: default ON — no capability restrictions.
  bool get deepScanEnabled =>
      _ready && (_prefs.getBool(_kDeepScan) ?? true);
  Future<void> setDeepScanEnabled(bool v) async {
    await _prefs.setBool(_kDeepScan, v);
    notifyListeners();
  }
}

