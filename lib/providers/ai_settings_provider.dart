import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../services/ai_claude_provider.dart';
import '../services/secure_storage_service.dart';

class AISettingsProvider extends ChangeNotifier {
  static const String _apiKeyPrefKey = 'claude_api_key';

  final SecureStorageService _secureStorage;

  String _apiKey = '';
  bool _isLoaded = false;

  String get apiKey => _apiKey;
  bool get isLoaded => _isLoaded;
  bool get hasApiKey => _apiKey.isNotEmpty;

  /// 保持可无参构造，同时允许测试注入 mock 存储。
  AISettingsProvider({
    FlutterSecureStorage? storage,
    SecureStorageService? secureStorage,
  }) : _secureStorage = secureStorage ?? SecureStorageService(storage: storage) {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    _apiKey = await _secureStorage.read(
          _apiKeyPrefKey,
          legacyPrefsKey: _apiKeyPrefKey,
        ) ??
        '';

    // Apply to ClaudeConfig if we have a key
    if (_apiKey.isNotEmpty) {
      ClaudeConfig.setApiKey(_apiKey);
    }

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
      ClaudeConfig.reset();
    } else {
      await _secureStorage.write(
        _apiKeyPrefKey,
        key,
        legacyPrefsKey: _apiKeyPrefKey,
      );
      ClaudeConfig.setApiKey(key);
    }

    notifyListeners();
  }

  Future<void> clearApiKey() async {
    await setApiKey('');
  }
}
