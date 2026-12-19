import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/ai_config.dart';
import '../services/secure_storage_service.dart';

class AISettingsProvider extends ChangeNotifier {
  static const String _apiKeyPrefKey = 'claude_api_key';
  static const String _providerKindKey = 'ai_provider_kind';
  static const String _baseUrlKey = 'ai_base_url';
  static const String _modelKey = 'ai_model';

  final SecureStorageService _secureStorage;

  String _apiKey = '';
  AIProviderKind _providerKind = AIProviderKind.claude;
  String _baseUrl = '';
  String _model = '';
  bool _isLoaded = false;
  late final Future<void> _initialization;

  String get apiKey => _apiKey;
  bool get isLoaded => _isLoaded;
  bool get hasApiKey => _apiKey.isNotEmpty;
  AIProviderKind get providerKind => _providerKind;
  bool get usesCustomBaseUrl => _baseUrl.isNotEmpty;
  bool get usesCustomModel => _model.isNotEmpty;
  String get baseUrl => _baseUrl.isNotEmpty
      ? _baseUrl
      : AIConfig.defaultBaseUrlFor(_providerKind);
  String get model => _model.isNotEmpty
      ? _model
      : AIConfig.defaultModelFor(_providerKind);

  /// 保持可无参构造，同时允许测试注入 mock 存储。
  AISettingsProvider({
    FlutterSecureStorage? storage,
    SecureStorageService? secureStorage,
  }) : _secureStorage = secureStorage ?? SecureStorageService(storage: storage) {
    _initialization = _loadSettings();
  }

  /// 首次配置加载完成，供测试或启动逻辑等待。
  Future<void> get initialized => _initialization;

  Future<void> _loadSettings() async {
    _apiKey = await _secureStorage.read(
          _apiKeyPrefKey,
          legacyPrefsKey: _apiKeyPrefKey,
        ) ??
        '';

    final prefs = await SharedPreferences.getInstance();
    final kindIndex = prefs.getInt(_providerKindKey);
    if (kindIndex != null &&
        kindIndex >= 0 &&
        kindIndex < AIProviderKind.values.length) {
      _providerKind = AIProviderKind.values[kindIndex];
    }
    _baseUrl = prefs.getString(_baseUrlKey) ?? '';
    _model = prefs.getString(_modelKey) ?? '';

    _applyConfig();

    _isLoaded = true;
    notifyListeners();
  }

  Future<void> setApiKey(String key) async {
    _apiKey = key;

    if (key.isEmpty) {
      await _secureStorage.delete(
        _apiKeyPrefKey,
        legacyPrefsKey: _apiKeyPrefKey,
      );
      _apiKey = '';
      _applyConfig();
    } else {
      await _secureStorage.write(
        _apiKeyPrefKey,
        key,
        legacyPrefsKey: _apiKeyPrefKey,
      );
      _applyConfig();
    }

    notifyListeners();
  }

  Future<void> clearApiKey() async {
    await setApiKey('');
  }

  Future<void> setProviderKind(AIProviderKind kind) async {
    if (_providerKind == kind) return;
    _providerKind = kind;
    // URL 与模型名是各服务提供方专属配置，切换时回到新提供方默认值。
    _baseUrl = '';
    _model = '';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_providerKindKey, kind.index);
    await prefs.setString(_baseUrlKey, _baseUrl);
    await prefs.setString(_modelKey, _model);
    _applyConfig();
    notifyListeners();
  }

  Future<void> setBaseUrl(String value) async {
    _baseUrl = value.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseUrlKey, _baseUrl);
    _applyConfig();
    notifyListeners();
  }

  Future<void> setModel(String value) async {
    _model = value.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modelKey, _model);
    _applyConfig();
    notifyListeners();
  }

  void _applyConfig() {
    AIConfig.configure(
      providerKind: _providerKind,
      apiKey: _apiKey,
      baseUrl: _baseUrl,
      model: _model,
    );
  }
}
