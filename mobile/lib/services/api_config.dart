import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:shared_preferences/shared_preferences.dart';

/// Stores and resolves the Django backend base URL.
/// Defaults to 10.0.2.2:8000 on Android emulator and 127.0.0.1:8000 on Web/Desktop.
class ApiConfig {
  ApiConfig._();

  static const String _prefKey = 'wea_api_base_url';

  static String get defaultBaseUrl {
    if (kIsWeb) return 'http://127.0.0.1:8000';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  static Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey)?.trim();
    if (saved != null && saved.isNotEmpty) {
      return saved.endsWith('/') ? saved.substring(0, saved.length - 1) : saved;
    }
    return defaultBaseUrl;
  }

  static Future<void> setBaseUrl(String url) async {
    final clean = url.trim();
    final normalized =
        clean.endsWith('/') ? clean.substring(0, clean.length - 1) : clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, normalized);
  }
}
