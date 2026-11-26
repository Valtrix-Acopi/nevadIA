import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum AuthState { none, valid, expired, invalid, clock }

class AuthResult {
  const AuthResult(this.state, {this.issuedAt, this.expiresAt, this.message});
  final AuthState state;
  final DateTime? issuedAt;
  final DateTime? expiresAt;
  final String? message;

  Duration get remaining => expiresAt == null ? Duration.zero : expiresAt!.difference(DateTime.now());
}

/// Autorización anónima de 24 horas, validada sin conexión con la clave PÚBLICA de UTON.
///
/// Formato: `NV1.<carga base64url>.<firma Ed25519 base64url>`; carga = {v, iat, exp, n, z}.
/// No contiene datos personales. No se renueva sola. La clave privada nunca está en la app.
/// Límite conocido: no es inviolable (reloj manipulado, app modificada); se detecta reloj atrasado.
class AuthService {
  static const zone = 'pnn-nevados-norte';
  static const validitySeconds = 24 * 3600;

  late SimplePublicKey _publicKey;
  late File _store;
  String? _token;
  int _lastSeen = 0;

  Future<void> init() async {
    final b64 = (await rootBundle.loadString('assets/keys/uton_ed25519.pub')).trim();
    _publicKey = SimplePublicKey(base64.decode(b64), type: KeyPairType.ed25519);
    final dir = await getApplicationSupportDirectory();
    _store = File(p.join(dir.path, 'autorizacion.json'));
    if (await _store.exists()) {
      try {
        final d = jsonDecode(await _store.readAsString()) as Map<String, dynamic>;
        _token = d['token'] as String?;
        _lastSeen = (d['last_seen'] as num?)?.toInt() ?? 0;
      } catch (_) {
        _token = null;
      }
    }
  }

  static int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  static List<int> _b64u(String s) => base64Url.decode(s.padRight(s.length + (4 - s.length % 4) % 4, '='));

  Future<AuthResult> current() async {
    final t = _token;
    if (t == null) return const AuthResult(AuthState.none);
    return verify(t, persist: false);
  }

  /// Valida y, si es vigente, guarda la autorización.
  Future<AuthResult> verify(String raw, {bool persist = true}) async {
    final token = raw.trim().replaceAll(RegExp(r'\s'), '');
    final r = await check(token, _publicKey, now: _now(), lastSeen: _lastSeen);
    if (r.state == AuthState.valid && (persist || token == _token)) {
      _token = token;
      await _save(_now());
    }
    return r;
  }

  /// Validación pura (sin estado ni archivos): firma Ed25519, zona, vigencia EXACTA de 24 h,
  /// emisión no futura, vencimiento y reloj atrasado respecto al último instante visto.
  static Future<AuthResult> check(String token, SimplePublicKey publicKey, {required int now, int lastSeen = 0}) async {
    final parts = token.split('.');
    if (parts.length != 3 || parts[0] != 'NV1') {
      return const AuthResult(AuthState.invalid, message: 'El código no tiene el formato de una autorización de UTON.');
    }
    Map<String, dynamic> payload;
    try {
      final ok = await Ed25519().verify(utf8.encode('${parts[0]}.${parts[1]}'),
          signature: Signature(_b64u(parts[2]), publicKey: publicKey));
      if (!ok) return const AuthResult(AuthState.invalid, message: 'La firma no corresponde a una autorización emitida por UTON.');
      payload = jsonDecode(utf8.decode(_b64u(parts[1]))) as Map<String, dynamic>;
    } catch (_) {
      return const AuthResult(AuthState.invalid, message: 'No se pudo leer la autorización.');
    }
    final iat = (payload['iat'] as num?)?.toInt() ?? 0;
    final exp = (payload['exp'] as num?)?.toInt() ?? 0;
    final issued = DateTime.fromMillisecondsSinceEpoch(iat * 1000);
    final expires = DateTime.fromMillisecondsSinceEpoch(exp * 1000);
    if (payload['v'] != 1 || payload['z'] != zone) {
      return const AuthResult(AuthState.invalid, message: 'La autorización no es para el PNN Los Nevados.');
    }
    if (exp - iat != validitySeconds) {
      return const AuthResult(AuthState.invalid, message: 'La vigencia debe ser exactamente de 24 horas.');
    }
    if (lastSeen > 0 && now + 600 < lastSeen) {
      return AuthResult(AuthState.clock, issuedAt: issued, expiresAt: expires,
          message: 'La hora del teléfono retrocedió. Ajusta la fecha y hora automáticas.');
    }
    if (now + 300 < iat) {
      return AuthResult(AuthState.invalid, issuedAt: issued, expiresAt: expires,
          message: 'La autorización aún no es válida: revisa la fecha y hora del teléfono.');
    }
    if (now >= exp) {
      return AuthResult(AuthState.expired, issuedAt: issued, expiresAt: expires, message: 'Tu autorización de 24 horas terminó.');
    }
    return AuthResult(AuthState.valid, issuedAt: issued, expiresAt: expires);
  }

  Future<void> _save(int now) async {
    _lastSeen = max(_lastSeen, now);
    await _store.writeAsString(jsonEncode({'token': _token, 'last_seen': _lastSeen}), flush: true);
  }

  /// Verifica una firma Ed25519 de UTON (autorizaciones y paquetes de fichas).
  Future<bool> verifyUton(List<int> message, String signatureB64u) async {
    try {
      return await Ed25519().verify(message, signature: Signature(_b64u(signatureB64u), publicKey: _publicKey));
    } catch (_) {
      return false;
    }
  }

  /// Registra el instante más reciente visto (detección de reloj atrasado). No guarda ubicación ni actividad.
  Future<void> touch() async {
    if (_token != null) await _save(_now());
  }

  Future<void> clear() async {
    _token = null;
    if (await _store.exists()) await _store.delete();
  }
}
