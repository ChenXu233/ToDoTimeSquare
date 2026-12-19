import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo_time_square/providers/ai_settings_provider.dart';
import 'package:todo_time_square/services/ai_claude_provider.dart';
import 'package:todo_time_square/services/ai_config.dart';
import 'package:todo_time_square/services/ai_openai_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OpenAI compatible provider', () {
    tearDown(() {
      OpenAICompatibleConfig.reset();
    });

    test('resolves endpoint variants', () {
      expect(
        OpenAICompatibleConfig.resolveEndpoint('https://api.openai.com/v1').toString(),
        'https://api.openai.com/v1/chat/completions',
      );
      expect(
        OpenAICompatibleConfig.resolveEndpoint('https://api.openai.com/v1/').toString(),
        'https://api.openai.com/v1/chat/completions',
      );
      expect(
        OpenAICompatibleConfig.resolveEndpoint('https://api.openai.com/v1/chat/completions').toString(),
        'https://api.openai.com/v1/chat/completions',
      );
      expect(
        OpenAICompatibleConfig.resolveEndpoint('http://localhost:11434').toString(),
        'http://localhost:11434/v1/chat/completions',
      );
      expect(
        OpenAICompatibleConfig.resolveEndpoint('').toString(),
        'https://api.openai.com/v1/chat/completions',
      );
    });

    test('complete returns content and sends auth/model payload', () async {
      OpenAICompatibleConfig.apiKey = 'test-key';
      OpenAICompatibleConfig.baseUrl = 'https://example.test/v1';
      OpenAICompatibleConfig.model = 'test-model';
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'hello from model'},
              },
            ],
          }),
          200,
        );
      });
      final provider = OpenAICompatibleProvider(client: client);
      expect(await provider.complete('hi'), 'hello from model');
      expect(captured.url.toString(), 'https://example.test/v1/chat/completions');
      expect(captured.headers['Authorization'], 'Bearer test-key');
      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['model'], 'test-model');
      expect((body['messages'] as List).first['content'], 'hi');
    });

    test('complete returns null on missing key, error status and malformed body', () async {
      OpenAICompatibleConfig.apiKey = '';
      expect(await OpenAICompatibleProvider().complete('hi'), isNull);

      OpenAICompatibleConfig.apiKey = 'key';
      final failed = OpenAICompatibleProvider(
        client: MockClient((_) async => http.Response('error', 500)),
      );
      expect(await failed.complete('hi'), isNull);
      final malformed = OpenAICompatibleProvider(
        client: MockClient((_) async => http.Response('{"choices":[]}', 200)),
      );
      expect(await malformed.complete('hi'), isNull);
    });

    test('completeStream yields complete result', () async {
      OpenAICompatibleConfig.apiKey = 'key';
      final provider = OpenAICompatibleProvider(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'streamed'},
                },
              ],
            }),
            200,
          ),
        ),
      );
      expect(await provider.completeStream('hi').toList(), ['streamed']);
    });
  });

  group('AISettingsProvider configuration', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      AIConfig.reset();
    });

    tearDown(() {
      AIConfig.reset();
    });

    test('defaults to Claude with default URL and model', () async {
      final provider = AISettingsProvider();
      await provider.initialized;
      expect(provider.providerKind, AIProviderKind.claude);
      expect(provider.baseUrl, ClaudeConfig.defaultBaseUrl);
      expect(provider.model, ClaudeConfig.defaultModel);
      expect(provider.hasApiKey, isFalse);
      expect(AIConfig.kind, AIProviderKind.claude);
      expect(provider.usesCustomBaseUrl, isFalse);
      expect(provider.usesCustomModel, isFalse);
      provider.dispose();
    });

    test('persists provider, key, base URL and model across reloads', () async {
      final provider = AISettingsProvider();
      await provider.initialized;
      await provider.setProviderKind(AIProviderKind.openAICompatible);
      expect(provider.baseUrl, OpenAICompatibleConfig.defaultBaseUrl);
      expect(provider.model, OpenAICompatibleConfig.defaultModel);
      await provider.setBaseUrl('https://proxy.example/v1');
      await provider.setModel('deepseek-chat');
      await provider.setApiKey('secret-key');
      expect(provider.hasApiKey, isTrue);
      expect(provider.usesCustomBaseUrl, isTrue);
      expect(provider.usesCustomModel, isTrue);
      expect(OpenAICompatibleConfig.apiKey, 'secret-key');
      expect(OpenAICompatibleConfig.baseUrl, 'https://proxy.example/v1');
      expect(OpenAICompatibleConfig.model, 'deepseek-chat');
      expect(ClaudeConfig.apiKey, isEmpty);
      expect(AIConfig.createProvider(), isA<OpenAICompatibleProvider>());
      provider.dispose();

      final reloaded = AISettingsProvider();
      await reloaded.initialized;
      expect(reloaded.providerKind, AIProviderKind.openAICompatible);
      expect(reloaded.apiKey, 'secret-key');
      expect(reloaded.baseUrl, 'https://proxy.example/v1');
      expect(reloaded.model, 'deepseek-chat');
      reloaded.dispose();
    });

    test('switching back to Claude restores Claude defaults and clears old key', () async {
      final provider = AISettingsProvider();
      await provider.initialized;
      await provider.setProviderKind(AIProviderKind.openAICompatible);
      await provider.setBaseUrl('https://proxy.example/v1');
      await provider.setModel('custom');
      await provider.setApiKey('key');
      await provider.setProviderKind(AIProviderKind.claude);
      expect(provider.baseUrl, ClaudeConfig.defaultBaseUrl);
      expect(provider.model, ClaudeConfig.defaultModel);
      expect(provider.apiKey, 'key');
      expect(ClaudeConfig.apiKey, 'key');
      expect(OpenAICompatibleConfig.apiKey, isEmpty);
      expect(AIConfig.createProvider(), isA<ClaudeProvider>());
      await provider.clearApiKey();
      expect(provider.hasApiKey, isFalse);
      expect(ClaudeConfig.apiKey, isEmpty);
      provider.dispose();
    });

    test('switching provider kind resets provider-specific URL and model', () async {
      final provider = AISettingsProvider();
      await provider.initialized;
      await provider.setBaseUrl('https://custom.example');
      await provider.setModel('custom-model');
      await provider.setProviderKind(AIProviderKind.openAICompatible);
      expect(provider.baseUrl, OpenAICompatibleConfig.defaultBaseUrl);
      expect(provider.model, OpenAICompatibleConfig.defaultModel);
      provider.dispose();
    });
  });
}
