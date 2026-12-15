import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device-wide presentation preference; no learner data or remote writes.
final themeModeProvider = StateNotifierProvider<ThemeModeController, ThemeMode>(
    (ref) => ThemeModeController()..load());

class ThemeModeController extends StateNotifier<ThemeMode> {
  ThemeModeController() : super(ThemeMode.system);
  static const preferenceKey = 'studydeck_theme_mode_v1';
  int _version = 0;

  Future<void> load() async {
    final version = _version;
    try {
      final value =
          (await SharedPreferences.getInstance()).getString(preferenceKey);
      if (!mounted || version != _version) return;
      state = ThemeMode.values.firstWhere((mode) => mode.name == value,
          orElse: () => ThemeMode.system);
    } catch (_) {
      // A presentation preference failure must not prevent app startup.
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    final version = ++_version;
    final saved = await (await SharedPreferences.getInstance())
        .setString(preferenceKey, mode.name);
    if (!saved) throw StateError('Theme preference could not be saved');
    if (mounted && version == _version) state = mode;
  }
}
