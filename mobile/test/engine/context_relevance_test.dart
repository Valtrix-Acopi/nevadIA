// Relevancia contextual: «esta estación», «este lugar», «aquí», «así» se resuelven con la estación elegida,
// solo para respuestas verificadas de ESA estación (nunca de otra).
import 'package:flutter_test/flutter_test.dart';
import 'package:nevadia/engine/nevadia_engine.dart';

import 'helpers.dart';

void main() {
  final engine = loadEngine();

  Future<Map<String, dynamic>> ask(String q, String? st) => engine.ask(q, station: st, useLlm: false, useCache: false);

  test('«esta estación» en Valle de las Tumbas usa la respuesta verificada del nombre', () async {
    final r = await ask('¿De dónde viene el nombre de esta estación?', 'tumbas');
    expect(r['status'], 'answered');
    expect(r['mode'], 'verificada');
    expect(pages(r), contains('uton2024:9'));
    expect(answerText(r), contains('lajas'));
  });

  test('«¿Por qué se llama así?» con estación elegida', () async {
    final r = await ask('¿Por qué se llama así?', 'aguacerales');
    expect(r['status'], 'answered');
    expect(r['mode'], 'verificada');
  });

  test('sin estación elegida no se adivina la estación', () async {
    final r = await ask('¿De dónde viene el nombre de esta estación?', null);
    expect(r['mode'], isNot('verificada'));
  });

  test('una deixis nunca trae la respuesta verificada de otra estación', () async {
    final r = await ask('¿De dónde viene el nombre de esta estación?', 'brisas');
    expect(r['mode'], isNot('verificada'));
  });

  test('sin deixis no se fuerza la estación (otra entidad nombrada)', () async {
    final r = await ask('¿De dónde viene el nombre Kumanday?', 'tumbas');
    expect(answerText(r).contains('ataúdes'), isFalse);
  });

  test('las preguntas contextuales ya correctas siguen igual', () async {
    final rojo = await ask('¿Por qué las rocas son rojizas aquí?', 'lunares');
    expect(norm(answerText(rojo)), contains('oxidacion del hierro'));
    final frailejon = await ask('¿Qué papel cumple el frailejón en este lugar?', 'aguacerales');
    expect(pages(frailejon), contains('uton2024:5'));
    final animales = await ask('¿Qué animales hay aquí?', 'arenales');
    expect(answerText(animales), contains('tigrillo'));
  });
}
