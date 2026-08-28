import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeController extends ChangeNotifier {
  ThemeController._(this._mode, this._preferences);

  static const _preferenceKey = 'theme_mode';
  ThemeMode _mode;
  final SharedPreferences _preferences;

  ThemeMode get mode => _mode;
  bool get isDark => _mode == ThemeMode.dark;

  static Future<ThemeController> load() async {
    final preferences = await SharedPreferences.getInstance();
    final savedMode = preferences.getString(_preferenceKey);
    return ThemeController._(
      savedMode == 'dark' ? ThemeMode.dark : ThemeMode.light,
      preferences,
    );
  }

  Future<void> setDark(bool enabled) async {
    _mode = enabled ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
    await _preferences.setString(_preferenceKey, enabled ? 'dark' : 'light');
  }
}
