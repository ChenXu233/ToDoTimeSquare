import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'ai_provider.dart';

/// OpenAI 兼容接口配置（适用于 OpenAI、DeepSeek、Ollama、OneAPI 等兼容服务）。
class OpenAICompatibleConfig {
  static const String defaultBaseUrl = 'https://api.openai.com/v1';
  static const String defaultModel = 'gpt-4o-mini';
  static const Duration defaultTimeout = Duration(seconds: 60);

  static String baseUrl = defaultBaseUrl;
  static String apiKey = '';
  static String model = defaultModel;
  static Duration timeout = defaultTimeout;

  static void reset() {
    baseUrl = defaultBaseUrl;
    apiKey = '';
    model = defaultModel;
    timeout = defaultTimeout;
  }

  /// 兼容用户填写 `.../v1` 或完整 `.../v1/chat/completions` 两种情况。
  static Uri resolveEndpoint([String? overrideBaseUrl]) {
    var value = (overrideBaseUrl ?? baseUrl).trim();
    if (value.isEmpty) value = defaultBaseUrl;
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    if (value.endsWith('/chat/completions')) return Uri.parse(value);
    if (value.endsWith('/v1')) return Uri.parse('$value/chat/completions');
    return Uri.parse('$value/v1/chat/completions');
  }
}

/// OpenAI Chat Completions 兼容实现。
class OpenAICompatibleProvider implements AIProvider {
  final http.Client _client;

  OpenAICompatibleProvider({http.Client? client})
      : _client = client ?? http.Client();

  @override
  Future<String?> complete(String prompt) async {
    if (OpenAICompatibleConfig.apiKey.isEmpty) return null;
    try {
      final response = await _client
          .post(
            OpenAICompatibleConfig.resolveEndpoint(),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${OpenAICompatibleConfig.apiKey}',
            },
            body: jsonEncode({
              'model': OpenAICompatibleConfig.model,
              'max_tokens': 2048,
              'messages': [
                {'role': 'user', 'content': prompt},
              ],
            }),
          )
          .timeout(OpenAICompatibleConfig.timeout);
      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final choices = json['choices'] as List<dynamic>?;
        if (choices != null && choices.isNotEmpty) {
          final message =
              (choices.first as Map<String, dynamic>)['message']
                  as Map<String, dynamic>?;
          final content = message?['content'];
          if (content is String) return content;
        }
      } else {
        debugPrint(
          'OpenAI-compatible API request failed with status '
          '${response.statusCode}: '
          '${response.body.length > 200 ? response.body.substring(0, 200) : response.body}',
        );
      }
      return null;
    } catch (e) {
      debugPrint('OpenAI-compatible API request error: $e');
      return null;
    }
  }

  @override
  Stream<String> completeStream(String prompt) async* {
    final result = await complete(prompt);
    if (result != null) yield result;
  }
}
