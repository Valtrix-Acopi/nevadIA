import 'package:flutter_tts/flutter_tts.dart';

/// Lectura en voz alta con el motor de voz del sistema. El texto no se envía a internet:
/// la app no tiene permiso de red. Si el teléfono no tiene voz en español instalada, se informa.
class Speech {
  final FlutterTts _tts = FlutterTts();
  bool available = false;
  bool speaking = false;

  Future<void> init() async {
    try {
      for (final lang in ['es-CO', 'es-US', 'es-MX', 'es-ES']) {
        final ok = await _tts.isLanguageAvailable(lang);
        if (ok == true) {
          await _tts.setLanguage(lang);
          available = true;
          break;
        }
      }
      await _tts.setSpeechRate(0.47);
      _tts.setCompletionHandler(() => speaking = false);
    } catch (_) {
      available = false;
    }
  }

  Future<void> toggle(String text) async {
    if (speaking) {
      await _tts.stop();
      speaking = false;
      return;
    }
    speaking = true;
    await _tts.speak(text);
  }

  Future<void> stop() async {
    speaking = false;
    await _tts.stop();
  }
}

/// Restricción territorial (geocerca) local: punto-en-polígono, precisión y antigüedad de la lectura.
///
/// Solo se activa si UTON la autoriza y entrega el polígono oficial (no se inventan límites).
/// La ubicación se procesa en memoria: no se guarda ni se transmite.
class Geofence {
  Geofence({this.polygon = const [], this.enabled = false});
  final List<List<double>> polygon; // [[lat, lon], ...] oficial
  final bool enabled;

  static const maxAccuracyM = 50.0;
  static const maxAgeSeconds = 120;

  static bool pointInPolygon(double lat, double lon, List<List<double>> poly) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final yi = poly[i][0], xi = poly[i][1], yj = poly[j][0], xj = poly[j][1];
      final intersect = ((yi > lat) != (yj > lat)) && (lon < (xj - xi) * (lat - yi) / ((yj - yi) == 0 ? 1e-12 : (yj - yi)) + xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }

  /// Devuelve null si se permite; si no, el motivo para mostrar al visitante.
  String? check({required double lat, required double lon, required double accuracyM, required DateTime readAt}) {
    if (!enabled || polygon.length < 3) return null;
    if (accuracyM > maxAccuracyM) return 'La ubicación no es suficientemente precisa.';
    if (DateTime.now().difference(readAt).inSeconds > maxAgeSeconds) return 'La lectura de ubicación es antigua.';
    if (!pointInPolygon(lat, lon, polygon)) return 'NevadIA solo funciona dentro del parque.';
    return null;
  }
}
