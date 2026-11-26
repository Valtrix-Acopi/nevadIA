// Port of tests/test_references.py: every citation exists on the page it shows.
// The kb has no raw page text, so the reference is the concatenated text of the page's chunks.
import 'package:flutter_test/flutter_test.dart';
import 'package:nevadia/engine/nevadia_engine.dart';

import 'helpers.dart';

void main() {
  final engine = loadEngine();
  final curated = loadCurated();
  String pageText(String doc, int page) => engine.kb.pageChunkText(doc, page);

  test('curated quotes exist on their cited page', () {
    final quotes = <List<dynamic>>[];
    for (final s in (curated['stations'] as Map)['stations'] as List) {
      final inv = ((s['inventory'] as Map?) ?? const {}).values;
      for (final x in [...s['facts'] as List, ...s['cards'] as List, ...inv]) {
        quotes.add(['estacion:${s['id']}', x['doc'], x['page'], x['quote']]);
      }
    }
    final g = curated['graph'] as Map;
    for (final e in g['entities'] as List) {
      for (final x in [...(e['recognize'] as List? ?? const []), if (e['note'] != null) e['note']]) {
        quotes.add(['entidad:${e['id']}', x['doc'], x['page'], x['quote']]);
      }
    }
    for (final r in g['relations'] as List) {
      quotes.add(['relacion:${r['entity']}@${r['station']}', r['doc'], r['page'], r['quote']]);
    }
    for (final it in (curated['discrepancies'] as Map)['items'] as List) {
      for (final v in it['versions'] as List) {
        quotes.add(['discrepancia:${it['id']}', v['doc'], v['page'], v['quote']]);
      }
    }
    for (final f in (curated['faq'] as Map)['items'] as List) {
      for (final p in f['parts'] as List) {
        quotes.add(['faq:${f['id']}', p['doc'], p['page'], p['quote']]);
      }
    }
    for (final c in (curated['policies'] as Map)['current_info_context'] as List) {
      quotes.add(['contexto', c['doc'], c['page'], c['quote']]);
    }
    final missing = [
      for (final q in quotes)
        if (!pageText(q[1] as String, q[2] as int).contains(norm(q[3] as String))) '${q[0]}: ${q[1]} p.${q[2]}'
    ];
    expect(quotes.length, greaterThan(50));
    expect(missing, isEmpty, reason: missing.join('\n'));
  });

  const questions = <List<String?>>[
    ['¿Qué papel cumple el frailejón en este lugar?', 'aguacerales'],
    ['¿Por qué debemos evitar pisar las dunas?', 'arenales'],
    ['¿Qué proceso explica las fracturas y cuál explica el color?', 'lunares'],
    ['¿Por qué se llama Valle de las Tumbas?', null],
    ['¿Qué significa Kumanday?', null],
    ['¿Cuántas personas murieron en la erupción de 1985?', null],
    ['¿Qué son las estrías glaciares?', null],
    ['¿Por qué se acabó el esquí en el Ruiz?', null],
    ['¿Qué animales hay en Aguacerales?', null],
    ['¿Dónde puedo ver un cóndor?', null],
    ['¿Cuánto mide el glaciar?', null],
    ['¿Qué es el páramo?', null],
  ];
  for (final qs in questions) {
    test('engine citations are real: ${qs[0]}', () async {
      final r = await engine.ask(qs[0]!, station: qs[1], useLlm: false, useCache: false);
      expect(r['status'], 'answered', reason: answerText(r));
      expect(r['citations'], isNotEmpty, reason: 'una respuesta sin citas no es válida');
      for (final c in r['citations'] as List) {
        expect(['uton2024', 'norte'], contains(c['doc_id']));
        expect(c['page'] is int && (c['page'] as int) >= 1, isTrue);
        expect(pageText(c['doc_id'] as String, c['page'] as int), contains(norm(c['quote'] as String)),
            reason: 'cita inventada: ${c['quote']}');
      }
      for (final s in (r['answer'] as Map)['sentences'] as List) {
        if (s['kind'] == 'literal') expect(s['cite'], isNotNull, reason: 'toda oración literal debe tener su cita');
      }
    });
  }

  test('citation highlight rectangles', () async {
    final r = await engine.ask('¿Por qué debemos evitar pisar las dunas?',
        station: 'arenales', useLlm: false, useCache: false);
    final c = (r['citations'] as List).first as Map;
    expect(c['page'], 7);
    expect(c['rects'], isNotEmpty, reason: 'debe resaltarse el pasaje en la página');
    for (final rect in c['rects'] as List) {
      final x0 = rect[0] as double, y0 = rect[1] as double, x1 = rect[2] as double, y1 = rect[3] as double;
      expect(0 <= x0 && x0 < x1 && x1 <= (c['width'] as double), isTrue);
      expect(0 <= y0 && y0 < y1 && y1 <= (c['height'] as double), isTrue);
    }
    expect(c['image'], 'assets/pages/uton2024_007.jpg');
  });

  test('curated citations get precise rects from sentence_rects', () {
    final cit = engine.citation('uton2024', 10,
        'Por seguridad, el ascenso a la parte alta del Nevado del Ruiz está restringido debido al alto riesgo de lahares');
    expect(cit['rects'], isNotEmpty);
  });

  test('findChunkForQuote', () {
    final h = engine.kb.findChunkForQuote('uton2024', 7, 'intangible');
    expect(h, isNotNull);
    expect(h!.page, 7);
  });
}
