// Contract for the on-device generative model used by NevadiaEngine (pure Dart).

abstract class LlmBackend {
  bool get ready;

  String get label; // e.g. "Qwen3 1.7B · llama.cpp (CPU)"

  /// Returns the decoded JSON object (must follow [schema]) or null on any failure.
  Future<Map<String, dynamic>?> chatJson(String system, String user, Map<String, dynamic> schema,
      {int maxTokens = 170, double temperature = 0});
}
