import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('probe', () async {
    final engine = loadEngine();
    final qs = <List<String?>>[
      ['¿Qué papel cumple el frailejón en este lugar?', null],
      ['¿Qué papel cumple el frailejón en este lugar?', 'aguacerales'],
      ['¿Qué animales hay aquí?', 'arenales'],
      ['¿Qué animales hay en Arenales?', null],
      ['¿Por qué las rocas son rojizas aquí?', 'lunares'],
      ['¿Por qué las rocas son rojizas en Lunares?', null],
      ['¿De dónde viene el nombre de esta estación?', 'tumbas'],
      ['¿De dónde viene el nombre Valle de las Tumbas?', null],
      ['¿Dónde podría observar un cóndor?', null],
      ['¿Qué puedo ver en esta estación?', 'brisas'],
      ['¿Qué hay en este lugar?', 'aguacerales'],
      ['¿Qué plantas hay aquí?', 'arenales'],
    ];
    for (final q in qs) {
      final r = await engine.ask(q[0]!, station: q[1], useLlm: false, useCache: false);
      final cits = [for (final c in r['citations'] as List) '${c['doc_id']}:p${c['page']}:${c['station'] ?? ''}'];
      // ignore: avoid_print
      print('Q: ${q[0]}  [st=${q[1]}]\n  status=${r['status']} mode=${r['mode']} cits=$cits\n  A: ${answerText(r).replaceAll('\n', ' ')}\n');
    }
  });
}
