// =====================================================================
// APP_SETTINGS.DART
// Stores user-level app settings (separate from the 5 strategies'
// tunable thresholds): currently just the user's own Gemini API key
// (BYOK - Bring Your Own Key). Persisted via shared_preferences.
// =====================================================================

import 'package:shared_preferences/shared_preferences.dart';

class AppSettingsStore {
  static const _keyGeminiApiKey = 'app_settings_gemini_api_key';

  String geminiApiKey = '';

  /// Whether the user has provided their own Gemini API key. When false,
  /// the app must skip the AI analysis step entirely and only show the
  /// math-based local report.
  bool get hasGeminiKey => geminiApiKey.trim().isNotEmpty;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    geminiApiKey = prefs.getString(_keyGeminiApiKey) ?? '';
  }

  Future<void> saveGeminiApiKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = key.trim();
    await prefs.setString(_keyGeminiApiKey, trimmed);
    geminiApiKey = trimmed;
  }
}
