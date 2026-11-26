// Port of tests/test_cards.py: content updates (fichas) without code changes, cache invalidation, rollback.
import 'package:flutter_test/flutter_test.dart';
import 'package:nevadia/engine/nevadia_engine.dart';

import 'helpers.dart';

const demo = <String, dynamic>{
  'id': 'aguacerales-sendero',
  'titulo': 'Permanecer en el sendero en Aguacerales',
  'estacion': 'aguacerales',
  'tipo': 'norma',
  'contenido': 'En Aguacerales se debe permanecer en el sendero y evitar afectar la vegetación.',
  'fuente': {'documento': 'Presentación oficial del reto (UTON)', 'detalle': 'Diapositiva 7'},
  'pregunta_prueba': '¿Puedo salir del sendero en Aguacerales?',
};

bool citesCard(Map<String, dynamic> r, String key) =>
    (r['citations'] as List).any((c) => (c as Map)['card_id'] == key);

void main() {
  test('full update cycle with rollback', () async {
    final engine = loadEngine();
    final q = demo['pregunta_prueba'] as String;
    final before = await engine.ask(q, useLlm: false, useCache: false);
    expect(before['status'], 'abstained');
    final v0 = engine.kbVersion;

    engine.applyCard(demo, 1);
    expect(engine.kbVersion, v0 + 1);
    final after = await engine.ask(q, useLlm: false);
    expect(after['status'], 'answered');
    expect(citesCard(after, 'aguacerales-sendero@1'), isTrue);
    expect(norm(answerText(after)), contains('evitar afectar la vegetacion'), reason: 'debe responder con el contenido');
    expect(answerText(after).contains('Permanecer en el sendero en Aguacerales'), isFalse,
        reason: 'responde con el contenido, no con el título');
    final cit = (after['citations'] as List).firstWhere((c) => c['doc_id'] == 'ficha') as Map;
    expect(cit['version'], 1);
    expect(cit['tipo'], 'norma');
    expect(cit['source'], isNotNull);
    expect(after['badges'], contains('ficha'));

    final v2 = Map<String, dynamic>.from(demo)
      ..['contenido'] =
          'En Aguacerales se debe permanecer siempre en el sendero señalizado y evitar afectar la vegetación.';
    engine.applyCard(v2, 2);
    final cached = await engine.ask(q, useLlm: false);
    expect(cached['cached'], isFalse, reason: 'la caché debe invalidarse con la nueva versión');
    expect(citesCard(cached, 'aguacerales-sendero@2'), isTrue);

    engine.retireCard('aguacerales-sendero');
    final restored = await engine.ask(q, useLlm: false, useCache: false);
    expect(citesCard(restored, 'aguacerales-sendero@1'), isTrue, reason: 'retirar restaura la versión anterior');

    engine.retireCard('aguacerales-sendero');
    final gone = await engine.ask(q, useLlm: false, useCache: false);
    expect(gone['status'], 'abstained');
    expect(engine.activeCards(), isEmpty);
  });

  test('expired notice is not used', () async {
    final engine = loadEngine();
    final card = Map<String, dynamic>.from(demo)
      ..['id'] = 'aviso-vencido'
      ..['tipo'] = 'aviso'
      ..['estacion'] = 'brisas'
      ..['contenido'] = 'Aviso de prueba: el punto de información de Brisas atiende en horario especial.'
      ..['pregunta_prueba'] = '¿Cuál es el horario hoy en Brisas?'
      ..['vigencia'] = {'hasta': '2020-01-01'};
    engine.applyCard(card, 1);
    final r = await engine.ask('¿Cuál es el horario hoy en Brisas?', useLlm: false, useCache: false);
    expect(r['status'], 'abstained', reason: 'un aviso vencido no debe presentarse como vigente');
  });

  test('valid notice answers current-info questions with its content', () async {
    final engine = loadEngine();
    final card = Map<String, dynamic>.from(demo)
      ..['id'] = 'aviso-horario'
      ..['titulo'] = 'Horario del punto de información de Brisas'
      ..['tipo'] = 'aviso'
      ..['estacion'] = 'brisas'
      ..['contenido'] = 'Aviso de prueba: el punto de información de Brisas atiende en horario especial.'
      ..['vigencia'] = {'desde': '2020-01-01', 'hasta': '2999-12-31'};
    engine.applyCard(card, 1);
    final r = await engine.ask('¿Cuál es el horario del punto de información de Brisas hoy?',
        useLlm: false, useCache: false);
    expect(r['mode'], 'aviso_vigente');
    expect(answerText(r), card['contenido']);
    expect(r['badges'], containsAll(['ficha', 'fechado']));
    expect((r['notices'] as List).any((n) => (n['text'] as String).contains('2999-12-31')), isTrue);
  });

  test('future notice (desde) is not used yet', () async {
    final engine = loadEngine();
    final card = Map<String, dynamic>.from(demo)
      ..['id'] = 'aviso-futuro'
      ..['tipo'] = 'aviso'
      ..['estacion'] = 'brisas'
      ..['contenido'] = 'Aviso de prueba: el punto de información de Brisas atiende en horario especial.'
      ..['vigencia'] = {'desde': '2999-01-01', 'hasta': '2999-12-31'};
    engine.applyCard(card, 1);
    final r = await engine.ask('¿Cuál es el horario del punto de información de Brisas hoy?',
        useLlm: false, useCache: false);
    expect(r['status'], 'abstained');
  });
}
