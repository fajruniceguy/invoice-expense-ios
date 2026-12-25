import 'package:shared_preferences/shared_preferences.dart';

class ApiSettings {
  const ApiSettings({
    this.baseUrl = defaultBaseUrl,
    this.bearerToken = '',
  });

  static const String defaultBaseUrl = 'http://localhost:8000';

  final String baseUrl;
  final String bearerToken;

  String get normalizedBaseUrl {
    final trimmed = baseUrl.trim();
    if (trimmed.isEmpty) return defaultBaseUrl;
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  bool get hasBearerToken => bearerToken.trim().isNotEmpty;

  ApiSettings copyWith({
    String? baseUrl,
    String? bearerToken,
  }) {
    return ApiSettings(
      baseUrl: baseUrl ?? this.baseUrl,
      bearerToken: bearerToken ?? this.bearerToken,
    );
  }
}

class ApiSettingsStorage {
  ApiSettingsStorage({this._preferences});

  static const String baseUrlKey = 'api_base_url_v1';
  static const String bearerTokenKey = 'api_bearer_token_v1';

  SharedPreferences? _preferences;

  Future<SharedPreferences> _getPrefs() async {
    return _preferences ??= await SharedPreferences.getInstance();
  }

  Future<ApiSettings> load() async {
    final prefs = await _getPrefs();
    final savedUrl = prefs.getString(baseUrlKey)?.trim();
    final savedToken = prefs.getString(bearerTokenKey) ?? '';

    return ApiSettings(
      baseUrl: (savedUrl != null && savedUrl.isNotEmpty)
          ? savedUrl
          : ApiSettings.defaultBaseUrl,
      bearerToken: savedToken,
    );
  }

  Future<void> save(ApiSettings settings) async {
    final prefs = await _getPrefs();
    await prefs.setString(baseUrlKey, settings.normalizedBaseUrl);
    await prefs.setString(bearerTokenKey, settings.bearerToken.trim());
  }
}
