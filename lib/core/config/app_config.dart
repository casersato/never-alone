import 'package:shared_preferences/shared_preferences.dart';

/// Настройки подключения. Адрес Supabase и публичный anon-ключ передаются при
/// сборке (--dart-define из GitHub Secrets). Секретный service_role ключ
/// в приложении НЕ используется и не хранится.
class AppConfig {
  const AppConfig({required this.supabaseUrl, required this.supabaseKey, required this.builtIn});

  static const String _envUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _envKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static const String appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');

  static const String firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const String firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const String firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const String firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

  static bool get firebaseConfigured =>
      firebaseApiKey.isNotEmpty && firebaseAppId.isNotEmpty && firebaseSenderId.isNotEmpty && firebaseProjectId.isNotEmpty;

  final String supabaseUrl;
  final String supabaseKey;

  /// true — адрес и ключ вшиты при сборке и не меняются в приложении.
  final bool builtIn;

  bool get isConfigured => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;

  String get host => Uri.tryParse(supabaseUrl)?.host ?? supabaseUrl;

  static const String _prefsUrl = 'server_url';
  static const String _prefsKey = 'server_key';

  static Future<AppConfig> load() async {
    if (_envUrl.isNotEmpty && _envKey.isNotEmpty) {
      return const AppConfig(supabaseUrl: _envUrl, supabaseKey: _envKey, builtIn: true);
    }
    final prefs = await SharedPreferences.getInstance();
    return AppConfig(
      supabaseUrl: prefs.getString(_prefsUrl) ?? '',
      supabaseKey: prefs.getString(_prefsKey) ?? '',
      builtIn: false,
    );
  }

  static Future<AppConfig> save(String url, String key) async {
    final prefs = await SharedPreferences.getInstance();
    final normalized = normalizeUrl(url);
    await prefs.setString(_prefsUrl, normalized);
    await prefs.setString(_prefsKey, key.trim());
    return AppConfig(supabaseUrl: normalized, supabaseKey: key.trim(), builtIn: false);
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsUrl);
    await prefs.remove(_prefsKey);
  }

  static String normalizeUrl(String raw) {
    var url = raw.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (url.isNotEmpty && !url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    return url;
  }
}
