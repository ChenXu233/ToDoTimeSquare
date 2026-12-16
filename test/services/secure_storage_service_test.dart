import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo_time_square/services/secure_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SecureStorageService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    service = const SecureStorageService();
  });

  test('write/read/delete roundtrip uses secure storage and clears legacy prefs', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_access_token', 'legacy-token');

    // 首次读取旧 prefs 值并迁移到安全存储
    expect(
      await service.read('auth_access_token', legacyPrefsKey: 'auth_access_token'),
      'legacy-token',
    );
    expect(prefs.getString('auth_access_token'), isNull);
    const storage = FlutterSecureStorage();
    expect(await storage.read(key: 'auth_access_token'), 'legacy-token');

    await service.write(
      'auth_access_token',
      'new-token',
      legacyPrefsKey: 'auth_access_token',
    );
    expect(await service.read('auth_access_token'), 'new-token');
    expect(prefs.getString('auth_access_token'), isNull);

    await service.delete('auth_access_token', legacyPrefsKey: 'auth_access_token');
    expect(await service.read('auth_access_token'), isNull);
  });

  test('prefers secure storage value over stale legacy prefs value', () async {
    SharedPreferences.setMockInitialValues({'claude_api_key': 'stale'});
    FlutterSecureStorage.setMockInitialValues({'claude_api_key': 'secure-key'});
    final prefs = await SharedPreferences.getInstance();

    expect(
      await service.read('claude_api_key', legacyPrefsKey: 'claude_api_key'),
      'secure-key',
    );
    expect(prefs.getString('claude_api_key'), 'stale');
  });
}
