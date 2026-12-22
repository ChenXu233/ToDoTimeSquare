import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo_time_square/providers/sync_settings_provider.dart';
import 'package:todo_time_square/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SyncSettingsProvider> loadedProvider() async {
    final provider = SyncSettingsProvider();
    final firstNotify = Completer<void>();
    provider.addListener(() {
      if (!firstNotify.isCompleted) firstNotify.complete();
    });
    await firstNotify.future.timeout(const Duration(seconds: 2));
    return provider;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthServiceConfig.resetBaseUrl();
  });

  tearDown(() {
    AuthServiceConfig.resetBaseUrl();
  });

  test('冷启动把已保存服务器地址同时应用到认证与同步默认值', () async {
    SharedPreferences.setMockInitialValues({
      'sync_server_url': 'http://192.168.1.20:9000/',
    });

    final provider = await loadedProvider();
    addTearDown(provider.dispose);

    expect(provider.serverUrl, 'http://192.168.1.20:9000');
    expect(AuthServiceConfig.baseUrl, 'http://192.168.1.20:9000');
  });

  test('setServerUrl 校验后同步更新认证地址并持久化，非法输入不污染现有地址', () async {
    final provider = await loadedProvider();
    addTearDown(provider.dispose);

    expect(await provider.setServerUrl('  http://example.com:8080/api/  '), isTrue);
    expect(provider.serverUrl, 'http://example.com:8080/api');
    expect(AuthServiceConfig.baseUrl, 'http://example.com:8080/api');

    // 用户在输入框里敲到一半的非法片段不得改动认证请求地址
    expect(await provider.setServerUrl('h'), isFalse);
    expect(await provider.setServerUrl(''), isFalse);
    expect(await provider.setServerUrl('ftp://example.com'), isFalse);
    expect(provider.serverUrl, 'http://example.com:8080/api');
    expect(AuthServiceConfig.baseUrl, 'http://example.com:8080/api');
    expect(provider.errorMessage, isNotNull);

    final recreated = await loadedProvider();
    addTearDown(recreated.dispose);
    expect(recreated.serverUrl, 'http://example.com:8080/api');
    expect(AuthServiceConfig.baseUrl, 'http://example.com:8080/api');
  });

  test('resetSyncSettings 同时恢复认证与同步默认地址', () async {
    final provider = await loadedProvider();
    addTearDown(provider.dispose);

    await provider.setServerUrl('http://custom.example.com:9000');
    expect(AuthServiceConfig.baseUrl, 'http://custom.example.com:9000');

    await provider.resetSyncSettings();
    expect(provider.serverUrl, provider.defaultServerUrl);
    expect(AuthServiceConfig.baseUrl, provider.defaultServerUrl);
  });
}
