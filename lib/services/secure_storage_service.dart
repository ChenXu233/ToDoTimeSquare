import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 敏感数据存储封装（token / API Key）。
/// 优先使用系统安全存储（Keychain / Keystore / Credential Manager / libsecret），
/// 并在首次读取时把旧的 SharedPreferences 明文数据迁移过去；
/// 若当前平台安全存储不可用，则退回 SharedPreferences 保证功能可用。
class SecureStorageService {
  const SecureStorageService({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  Future<String?> read(String key, {String? legacyPrefsKey}) async {
    try {
      final value = await _storage.read(key: key);
      if (value != null) return value;
    } catch (e) {
      debugPrint('SecureStorage read failed for $key: $e');
    }

    if (legacyPrefsKey != null) {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(legacyPrefsKey);
      if (legacy != null) {
        final migrated = await _tryWriteSecure(key, legacy);
        if (migrated) {
          await prefs.remove(legacyPrefsKey);
        }
        return legacy;
      }
    }
    return null;
  }

  Future<void> write(
    String key,
    String value, {
    String? legacyPrefsKey,
  }) async {
    final ok = await _tryWriteSecure(key, value);
    if (legacyPrefsKey == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (ok) {
      // 写入安全存储后清除可能残留的旧明文值
      await prefs.remove(legacyPrefsKey);
    } else {
      await prefs.setString(legacyPrefsKey, value);
    }
  }

  Future<void> delete(String key, {String? legacyPrefsKey}) async {
    try {
      await _storage.delete(key: key);
    } catch (e) {
      debugPrint('SecureStorage delete failed for $key: $e');
    }
    if (legacyPrefsKey != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(legacyPrefsKey);
    }
  }

  Future<bool> _tryWriteSecure(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
      return true;
    } catch (e) {
      debugPrint('SecureStorage write failed for $key: $e');
      return false;
    }
  }
}
