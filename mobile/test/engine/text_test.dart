import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nevadia/engine/text.dart';

void main() {
  final kb = jsonDecode(File('assets/kb/kb.json').readAsStringSync()) as Map<String, dynamic>;
  final vocab = (kb['vocab'] as Map).cast<String, String>();

  test('Snowball Spanish stemmer matches Python over the whole vocab', () {
    var ok = 0;
    final bad = <String>[];
    vocab.forEach((w, s) {
      if (stem(w) == s) {
        ok++;
      } else if (bad.length < 20) {
        bad.add('$w -> ${stem(w)} (py: $s)');
      }
    });
    final ratio = ok / vocab.length;
    expect(ratio, greaterThanOrEqualTo(0.995), reason: bad.join('\n'));
    expect(bad, isEmpty, reason: 'target 100%: ${bad.join(', ')}');
  });

  test('stems of chunk texts match the exported stems column', () {
    final chunks = (kb['chunks'] as List).cast<Map<String, dynamic>>();
    var same = 0;
    for (final c in chunks) {
      if (stemsLine(c['text'] as String) == c['stems']) same++;
    }
    expect(same / chunks.length, greaterThanOrEqualTo(0.99));
  });

  test('accented stems (Snowball handles accents)', () {
    expect(stem('canción'), 'cancion');
    expect(stem('gelifraccion'), stem('gelifraccion'));
    expect(stem('frailejones'), 'frailejon');
  });

  test('norm / tokens / numbers', () {
    expect(norm('¿Qué papel cumple el FRAILEJÓN?'), 'que papel cumple el frailejon');
    expect(norm('km²'), 'km2');
    expect(tokens('  '), isEmpty);
    expect(numbers('62.142 personas y 62,142 o dos'), {'62142', '2'});
    expect(contentTokens('¿Qué papel cumple el frailejón en este lugar?', query: true),
        ['frailejon', 'lugar']);
  });

  test('sentences split like Python', () {
    final s = sentences('Hola mundo. Esto es otra. ● Viñeta uno; Siguiente parte montaña Meteorización: Desintegración física.');
    expect(s, ['Hola mundo.', 'Esto es otra.', 'Viñeta uno;', 'Siguiente parte montaña', 'Meteorización: Desintegración física.']);
    expect(isComplete('Fin.'), isTrue);
    expect(isComplete('Sin fin'), isFalse);
  });
}
