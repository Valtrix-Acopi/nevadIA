// LLM path (Nivel 5) with a fake backend: kept output, hallucination rejection, literal fallbacks, events.
import 'package:flutter_test/flutter_test.dart';
import 'package:nevadia/engine/nevadia_engine.dart';

import 'helpers.dart';

class FakeLlm implements LlmBackend {
  FakeLlm(this.reply, {this.isReady = true, this.throwError = false});

  final Map<String, dynamic>? Function(String system, String user) reply;
  final bool isReady;
  final bool throwError;
  final calls = <Map<String, dynamic>>[];

  @override
  bool get ready => isReady;

  @override
  String get label => 'Fake LLM · test';

  @override
  Future<Map<String, dynamic>?> chatJson(String system, String user, Map<String, dynamic> schema,
      {int maxTokens = 170, double temperature = 0}) async {
    calls.add({'system': system, 'user': user, 'schema': schema, 'maxTokens': maxTokens});
    if (throwError) throw StateError('boom');
    return reply(system, user);
  }
}

const q = '¿Por qué se fracturan las rocas en Lunares?';

void main() {
  test('valid generated sentences are kept, verified and cited', () async {
    final llm = FakeLlm((s, u) => {
          'suficiente': true,
          'oraciones': [
            {'texto': 'El agua se congela en las grietas, aumenta su volumen y rompe las rocas.', 'fragmento': 1}
          ]
        });
    final engine = loadEngine(llm: llm);
    final r = await engine.ask(q, useCache: false);
    expect(llm.calls, hasLength(1));
    expect(llm.calls.first['maxTokens'], 170);
    expect((llm.calls.first['user'] as String), contains('EVIDENCIA:'));
    expect((llm.calls.first['system'] as String), contains('máximo 2 oraciones cortas y 45 palabras'));
    expect(r['status'], 'answered');
    expect(r['mode'], 'ia_local_verificada');
    expect(r['badges'], contains('ia_verificada'));
    expect(r['profile'], 'inteligente');
    expect(r['model'], 'Fake LLM · test');
    final sents = (r['answer'] as Map)['sentences'] as List;
    expect(sents.first['kind'], 'ia');
    expect(sents.first['support'], greaterThanOrEqualTo(0.6));
    expect(sents.first['cite'], 1);
    expect((r['citations'] as List), isNotEmpty);
    expect(r['llm'], isNotNull);
    expect((r['llm'] as Map)['model'], 'Fake LLM · test');
  });

  test('ampliar uses 380 tokens and kids rule is added for ninos', () async {
    final llm = FakeLlm((s, u) => null);
    final engine = loadEngine(llm: llm);
    await engine.ask(q, detail: 'ampliar', level: 'ninos', useCache: false);
    expect(llm.calls.first['maxTokens'], 380);
    expect(llm.calls.first['system'] as String, contains('niño o niña de 8 años'));
    final schema = llm.calls.first['schema'] as Map;
    expect(((schema['properties'] as Map)['oraciones'] as Map)['maxItems'], 4);
  });

  test('hallucinated number is rejected -> literal fallback (never abstains)', () async {
    final llm = FakeLlm((s, u) => {
          'suficiente': true,
          'oraciones': [
            {'texto': 'El agua rompe las rocas de Lunares en 4567 pedazos cada noche de invierno.', 'fragmento': 1}
          ]
        });
    final engine = loadEngine(llm: llm);
    final r = await engine.ask(q, useCache: false);
    expect(r['status'], 'answered');
    expect(r['mode'], 'literal');
    expect(r['badges'], isNot(contains('ia_verificada')));
    expect(answerText(r).contains('4567'), isFalse);
    expect(((r['guardian'] as Map)['rejected'] as List), isNotEmpty);
    expect((r['notices'] as List).any((n) => (n['text'] as String).contains('Guardián')), isTrue);
    final literal = await loadEngine().ask(q, useLlm: false, useCache: false);
    expect(answerText(r), answerText(literal));
  });

  test('null reply -> literal fallback', () async {
    final engine = loadEngine(llm: FakeLlm((s, u) => null));
    final r = await engine.ask(q, useCache: false);
    expect(r['status'], 'answered');
    expect(r['mode'], 'literal');
    expect((r['llm'] as Map)['error'], isNotNull);
  });

  test('backend exception -> literal fallback', () async {
    final engine = loadEngine(llm: FakeLlm((s, u) => null, throwError: true));
    final r = await engine.ask(q, useCache: false);
    expect(r['mode'], 'literal');
    expect(r['status'], 'answered');
  });

  test('model says insufficient -> literal fallback', () async {
    final engine = loadEngine(llm: FakeLlm((s, u) => {'suficiente': false, 'oraciones': []}));
    final r = await engine.ask(q, useCache: false);
    expect(r['mode'], 'literal');
    expect((r['guardian'] as Map)['llm_said'], 'evidencia insuficiente');
  });

  test('unsafe generated claim is rejected', () async {
    final engine = loadEngine(
        llm: FakeLlm((s, u) => {
              'suficiente': true,
              'oraciones': [
                {'texto': 'Es seguro caminar sobre las rocas fracturadas de Lunares.', 'fragmento': 1}
              ]
            }));
    final r = await engine.ask(q, useCache: false);
    expect(r['mode'], 'literal');
  });

  test('not-ready model is never claimed', () async {
    final llm = FakeLlm((s, u) => {'suficiente': true, 'oraciones': []}, isReady: false);
    final engine = loadEngine(llm: llm);
    final r = await engine.ask(q, useCache: false);
    expect(llm.calls, isEmpty);
    expect(r['profile'], 'lite');
    expect(r['model'], 'Sin modelo generativo (extractivo)');
    expect(r['mode'], 'literal');
    expect(r['llm'], isNull);
    expect((r['notices'] as List).any((n) => (n['text'] as String).contains('cargando')), isTrue);
  });

  test('askEvents emits evidence then final', () async {
    final engine = loadEngine(
        llm: FakeLlm((s, u) => {
              'suficiente': true,
              'oraciones': [
                {'texto': 'El agua se congela en las grietas, aumenta su volumen y rompe las rocas.', 'fragmento': 1}
              ]
            }));
    final events = await engine.askEvents(q, useCache: false).toList();
    expect(events.map((e) => e['event']).toList(), ['evidence', 'final']);
    expect(events.first['llm_pending'], isTrue);
    expect(events.first['citations'], isNotEmpty);
    expect((events.first['answer'] as Map)['text'], isNotEmpty);
    expect((events.last['response'] as Map)['mode'], 'ia_local_verificada');

    final policy = await engine.askEvents('Hola').toList();
    expect(policy.map((e) => e['event']).toList(), ['final']);
  });

  test('policies never reach the model', () async {
    final llm = FakeLlm((s, u) => {'suficiente': true, 'oraciones': []});
    final engine = loadEngine(llm: llm);
    await engine.ask('Me duele la cabeza, ¿qué me tomo?');
    await engine.ask('¿Cuál es la alerta del volcán hoy?');
    await engine.ask('¿Cuántas personas murieron en la erupción de 1985?');
    expect(llm.calls, isEmpty);
  });
}
