import 'package:http/http.dart' as http;
import 'ai_claude_provider.dart';
import 'ai_openai_provider.dart';
import 'ai_provider.dart';

/// 设置页可选择的 AI 服务类型。
enum AIProviderKind { claude, openAICompatible }

/// 全局运行时 AI 配置。设置页更新后，各 Agent/分析服务通过
/// [AIConfig.createProvider] 获取与当前配置匹配的提供方。
class AIConfig {
  static AIProviderKind kind = AIProviderKind.claude;

  static String defaultBaseUrlFor(AIProviderKind kind) =>
      kind == AIProviderKind.claude
      ? ClaudeConfig.defaultBaseUrl
      : OpenAICompatibleConfig.defaultBaseUrl;

  static String defaultModelFor(AIProviderKind kind) =>
      kind == AIProviderKind.claude
      ? ClaudeConfig.defaultModel
      : OpenAICompatibleConfig.defaultModel;

  static void configure({
    required AIProviderKind providerKind,
    required String apiKey,
    String baseUrl = '',
    String model = '',
  }) {
    kind = providerKind;
    final resolvedBaseUrl = baseUrl.trim().isEmpty
        ? defaultBaseUrlFor(providerKind)
        : baseUrl.trim();
    final resolvedModel = model.trim().isEmpty
        ? defaultModelFor(providerKind)
        : model.trim();

    // 只有当前启用的提供方持有密钥，避免切换后误用旧提供方。
    if (providerKind == AIProviderKind.claude) {
      ClaudeConfig.baseUrl = resolvedBaseUrl;
      ClaudeConfig.apiKey = apiKey;
      ClaudeConfig.model = resolvedModel;
      OpenAICompatibleConfig.apiKey = '';
    } else {
      OpenAICompatibleConfig.baseUrl = resolvedBaseUrl;
      OpenAICompatibleConfig.apiKey = apiKey;
      OpenAICompatibleConfig.model = resolvedModel;
      ClaudeConfig.apiKey = '';
    }
  }

  static AIProvider createProvider({http.Client? client}) {
    switch (kind) {
      case AIProviderKind.claude:
        return ClaudeProvider(client: client);
      case AIProviderKind.openAICompatible:
        return OpenAICompatibleProvider(client: client);
    }
  }

  static void reset() {
    kind = AIProviderKind.claude;
    ClaudeConfig.reset();
    OpenAICompatibleConfig.reset();
  }
}
