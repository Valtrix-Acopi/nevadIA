import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:llamadart/llamadart.dart';
import 'package:path_provider/path_provider.dart';

import '../engine/nevadia_engine.dart' show LlmBackend;

enum LlmState { absent, loading, ready, error }

/// Modelo de lenguaje local con llama.cpp dentro del proceso de la app (sin servidor, sin red).
///
/// El modelo GGUF se prepara antes de la visita en la carpeta privada de la app
/// (`Android/data/co.uton.nevadia/files/models/`). Si no hay modelo o el equipo no alcanza,
/// la app funciona en modo Lite (respuestas literales verificadas) y lo dice.
class LocalLlm implements LlmBackend {
  LlamaEngine? _engine;
  LlmState state = LlmState.absent;
  String? modelPath;
  String? error;
  double? loadSeconds;
  int ramMb = 0;
  String _label = 'Sin modelo generativo';
  String? modelsFolder; // dónde copiar el .gguf durante la preparación
  Future<void> _queue = Future.value();

  @override
  bool get ready => state == LlmState.ready;

  @override
  String get label => _label;

  static Future<List<Directory>> modelDirs() async {
    final dirs = <Directory>[];
    try {
      final ext = await getExternalStorageDirectory();
      if (ext != null) {
        final d = Directory('${ext.path}/models');
        if (!await d.exists()) await d.create(recursive: true);
        dirs.add(d);
      }
    } catch (_) {}
    final sup = await getApplicationSupportDirectory();
    dirs.add(Directory('${sup.path}/models'));
    return dirs;
  }

  static Future<int> deviceRamMb() async {
    try {
      final s = await File('/proc/meminfo').readAsString();
      final m = RegExp(r'MemTotal:\s+(\d+)').firstMatch(s);
      return m == null ? 0 : int.parse(m.group(1)!) ~/ 1024;
    } catch (_) {
      return 0;
    }
  }

  /// Perfil adaptativo: con ≥ 6 GB de RAM usa el modelo más capaz disponible; si no, el más liviano.
  Future<String?> findModel() async {
    ramMb = await deviceRamMb();
    final files = <File>[];
    final dirs = await modelDirs();
    modelsFolder = dirs.first.path;
    for (final d in dirs) {
      if (await d.exists()) {
        files.addAll(d.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.gguf')));
      }
    }
    if (files.isEmpty) return null;
    files.sort((a, b) => a.lengthSync().compareTo(b.lengthSync()));
    if (ramMb >= 6000) {
      final fit = files.where((f) => f.lengthSync() < 2600000000).toList();
      return (fit.isEmpty ? files.first : fit.last).path;
    }
    return files.first.path;
  }

  static String prettyName(String path) {
    final name = path.split(Platform.pathSeparator).last.replaceAll('.gguf', '');
    return name.replaceAll('-Q4_K_M', ' · Q4_K_M').replaceAll('-Instruct-2507', ' Instruct');
  }

  Future<void> load() async {
    if (state == LlmState.loading || state == LlmState.ready) return;
    final path = await findModel();
    if (path == null) {
      state = LlmState.absent;
      return;
    }
    state = LlmState.loading;
    final sw = Stopwatch()..start();
    try {
      _engine = await LlamaEngine.load(LlamaModel(ModelSource.path(path)));
      loadSeconds = sw.elapsedMilliseconds / 1000;
      modelPath = path;
      _label = '${prettyName(path)} · llama.cpp en el teléfono';
      state = LlmState.ready;
    } catch (e) {
      error = '$e';
      state = LlmState.error;
    }
  }

  @override
  Future<Map<String, dynamic>?> chatJson(String system, String user, Map<String, dynamic> schema,
      {int maxTokens = 170, double temperature = 0}) {
    final completer = Completer<Map<String, dynamic>?>();
    _queue = _queue.then((_) async {
      completer.complete(await _run(system, user, schema, maxTokens, temperature));
    }).catchError((Object _) {
      if (!completer.isCompleted) completer.complete(null);
    });
    return completer.future;
  }

  Future<Map<String, dynamic>?> _run(String system, String user, Map<String, dynamic> schema, int maxTokens, double temperature) async {
    final e = _engine;
    if (e == null) return null;
    try {
      final text = await e
          .create(
            [
              LlamaChatMessage.fromText(role: LlamaChatRole.system, text: system),
              LlamaChatMessage.fromText(role: LlamaChatRole.user, text: user),
            ],
            params: GenerationParams(maxTokens: maxTokens, temp: temperature, topP: 0.9),
            enableThinking: false,
            responseFormat: {
              'type': 'json_schema',
              'json_schema': {'name': 'respuesta', 'schema': schema},
            },
          )
          .text();
      final start = text.indexOf('{');
      final end = text.lastIndexOf('}');
      if (start < 0 || end <= start) return null;
      final obj = jsonDecode(text.substring(start, end + 1));
      return obj is Map<String, dynamic> ? obj : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> dispose() async {
    await _engine?.dispose();
    _engine = null;
    state = LlmState.absent;
  }
}
