import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nevadia/services/auth_service.dart';

String _b64u(List<int> b) => base64Url.encode(b).replaceAll('=', '');

/// Emite una autorización como lo hace la taquilla (scripts/emitir_autorizacion.py), con una clave de prueba.
Future<String> _issue(SimpleKeyPair kp, {required int iat, int? exp, String zone = 'pnn-nevados-norte'}) async {
  final payload = jsonEncode({'v': 1, 'iat': iat, 'exp': exp ?? iat + 86400, 'n': 'abc123', 'z': zone});
  final body = 'NV1.${_b64u(utf8.encode(payload))}';
  final sig = await Ed25519().sign(utf8.encode(body), keyPair: kp);
  return '$body.${_b64u(sig.bytes)}';
}

void main() {
  late SimpleKeyPair uton;
  late SimplePublicKey pub;
  const now = 1795718000; // 26-nov-2026

  setUpAll(() async {
    uton = await Ed25519().newKeyPair();
    pub = await uton.extractPublicKey();
  });

  test('Autorización recién emitida: vigente durante 24 horas', () async {
    final t = await _issue(uton, iat: now);
    final r = await AuthService.check(t, pub, now: now + 60);
    expect(r.state, AuthState.valid);
    expect(r.expiresAt!.difference(r.issuedAt!), const Duration(hours: 24));
  });

  test('Expira exactamente a las 24 horas y no se renueva', () async {
    final t = await _issue(uton, iat: now);
    expect((await AuthService.check(t, pub, now: now + 86399)).state, AuthState.valid);
    expect((await AuthService.check(t, pub, now: now + 86400)).state, AuthState.expired);
    expect((await AuthService.check(t, pub, now: now + 90000)).state, AuthState.expired);
  });

  test('Rechaza vigencias distintas de 24 horas', () async {
    final t = await _issue(uton, iat: now, exp: now + 48 * 3600);
    expect((await AuthService.check(t, pub, now: now)).state, AuthState.invalid);
  });

  test('Rechaza firmas que no son de UTON (la clave privada no está en la app)', () async {
    final otra = await Ed25519().newKeyPair();
    final falsa = await _issue(otra, iat: now);
    expect((await AuthService.check(falsa, pub, now: now)).state, AuthState.invalid);
    final valida = await _issue(uton, iat: now);
    final alterada = valida.replaceRange(10, 11, valida[10] == 'A' ? 'B' : 'A');
    expect((await AuthService.check(alterada, pub, now: now)).state, AuthState.invalid);
  });

  test('Rechaza otra zona, formato desconocido y emisión futura', () async {
    expect((await AuthService.check(await _issue(uton, iat: now, zone: 'otro-parque'), pub, now: now)).state, AuthState.invalid);
    expect((await AuthService.check('hola', pub, now: now)).state, AuthState.invalid);
    expect((await AuthService.check(await _issue(uton, iat: now + 3600), pub, now: now)).state, AuthState.invalid);
  });

  test('Detecta el reloj atrasado respecto al último instante visto', () async {
    final t = await _issue(uton, iat: now);
    final r = await AuthService.check(t, pub, now: now + 100, lastSeen: now + 5000);
    expect(r.state, AuthState.clock);
  });

  test('La carga útil no contiene datos personales', () async {
    final t = await _issue(uton, iat: now);
    final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(t.split('.')[1])))) as Map;
    expect(payload.keys.toSet(), {'v', 'iat', 'exp', 'n', 'z'});
  });
}
