import 'dart:async';
import 'dart:convert';

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../engine/nevadia_engine.dart';
import '../services/auth_service.dart';
import '../services/device_services.dart';
import '../services/kb_loader.dart';
import '../services/llm_service.dart';

/// Estado de la app. Las preferencias y el pasaporte viven SOLO en memoria (privacidad):
/// al cerrar la app no queda registro de intereses, preguntas ni recorridos.
class AppState extends ChangeNotifier {
  final auth = AuthService();
  final llm = LocalLlm();
  final speech = Speech();
  final geofence = Geofence(); // desactivada: falta autorización y polígono oficial de UTON

  NevadiaEngine? engine;
  List<Map<String, dynamic>> stations = const [];
  List<Map<String, dynamic>> catalog = const [];
  Database? db;
  AuthResult authResult = const AuthResult(AuthState.none);
  String? loadError;
  bool booted = false;

  // Accesibilidad (en memoria)
  bool largeText = false;
  bool highContrast = false;
  bool reduceMotion = false;
  bool readAloud = true;
  String explanations = 'sencillas'; // 'sencillas' | 'detalladas'
  bool kids = false;

  // Pasaporte y aventura (en memoria)
  final Set<String> stamps = {}; // estaciones con actividad completada
  final Set<String> savedEntities = {};
  Map<String, dynamic>? experience;
  String experienceMode = 'sencilla';
  int tab = 0;
  String? pendingQuestion; // pregunta enviada desde otra pantalla al asistente
  String? pendingStation;
  Timer? _ticker;

  String get detail => explanations == 'detalladas' ? 'ampliar' : 'breve';
  String get level => kids ? 'ninos' : 'general';
  bool get authorized => authResult.state == AuthState.valid;

  Future<void> boot() async {
    try {
      await auth.init();
      authResult = await auth.current();
      final bundle = await KbLoader.load();
      db = bundle.db;
      engine = NevadiaEngine(kb: KnowledgeData.fromKbJson(bundle.kb), curated: bundle.curated);
      await _reapplyCards();
      refreshViews();
      // Carpetas de preparación creadas por la propia app (Android solo deja leer las que le pertenecen).
      final ext = await getExternalStorageDirectory();
      if (ext != null) {
        for (final name in ['models', 'actualizaciones']) {
          final d = Directory('${ext.path}/$name');
          if (!await d.exists()) await d.create(recursive: true);
        }
      }
      unawaited(speech.init());
      booted = true;
      notifyListeners();
      unawaited(_loadModel());
      _ticker = Timer.periodic(const Duration(seconds: 30), (_) => refreshAuth());
    } catch (e) {
      loadError = '$e';
      booted = true;
      notifyListeners();
    }
  }

  Future<void> _loadModel() async {
    notifyListeners();
    await llm.load();
    if (llm.ready) engine?.llm = llm;
    notifyListeners();
  }

  Future<void> refreshAuth() async {
    final before = authResult.state;
    authResult = await auth.current();
    if (authResult.state == AuthState.valid) await auth.touch();
    if (before != authResult.state) notifyListeners();
  }

  Future<AuthResult> activate(String token) async {
    final r = await auth.verify(token);
    if (r.state == AuthState.valid) authResult = r;
    notifyListeners();
    return r;
  }

  /// Fichas de contenido aprobadas por UTON guardadas en la base local: se vuelven a indexar al iniciar.
  Future<void> _reapplyCards() async {
    final rows = await db!.query('cards', where: 'status = ?', whereArgs: ['aprobada']);
    for (final r in rows) {
      engine!.applyCard(jsonDecode(r['data'] as String) as Map<String, dynamic>, r['version'] as int);
    }
  }

  /// Actualización sin tocar código: paquetes .nvpack firmados por UTON copiados (USB / Quick Share)
  /// a Android/data/co.uton.nevadia/files/actualizaciones/. Se verifica la firma, se aplica y se audita.
  Future<String> importUpdates() async {
    final base = await getExternalStorageDirectory() ?? await getApplicationSupportDirectory();
    final inbox = Directory('${base.path}/actualizaciones');
    final done = Directory('${base.path}/actualizaciones/aplicadas');
    if (!await inbox.exists()) await inbox.create(recursive: true);
    if (!await done.exists()) await done.create(recursive: true);
    final packs = inbox.listSync().whereType<File>().where((f) => f.path.endsWith('.nvpack')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    if (packs.isEmpty) return 'No hay paquetes nuevos en la carpeta de actualizaciones.';
    var applied = 0, retired = 0, rejected = 0;
    for (final f in packs) {
      try {
        final pack = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        final payload = pack['payload'] as String;
        if (!await auth.verifyUton(utf8.encode(payload), pack['sig'] as String)) {
          rejected++;
          continue;
        }
        final body = jsonDecode(payload) as Map<String, dynamic>;
        if (body['kind'] != 'nevadia-fichas') {
          rejected++;
          continue;
        }
        final now = DateTime.now().toIso8601String();
        for (final c in (body['cards'] as List? ?? const [])) {
          final card = Map<String, dynamic>.from(c as Map);
          final version = (card['version'] as num?)?.toInt() ?? 1;
          await db!.update('cards', {'status': 'reemplazada'}, where: 'id = ? AND status = ?', whereArgs: [card['id'], 'aprobada']);
          await db!.insert('cards', {'id': card['id'], 'version': version, 'status': 'aprobada', 'data': jsonEncode(card), 'applied_at': now},
              conflictAlgorithm: ConflictAlgorithm.replace);
          engine!.applyCard(card, version);
          applied++;
        }
        for (final id in (body['retire'] as List? ?? const [])) {
          await db!.update('cards', {'status': 'retirada'}, where: 'id = ? AND status = ?', whereArgs: ['$id', 'aprobada']);
          engine!.retireCard('$id');
          retired++;
        }
        await db!.insert('audit', {'ts': now, 'action': 'paquete', 'detail': jsonEncode({'archivo': f.uri.pathSegments.last, 'fichas': applied, 'retiros': retired})});
        await f.rename('${done.path}/${f.uri.pathSegments.last}');
      } catch (_) {
        rejected++;
      }
    }
    refreshViews();
    notifyListeners();
    return 'Fichas aplicadas: $applied · retiradas: $retired · rechazadas (firma inválida): $rejected · conocimiento v${engine!.kbVersion}';
  }

  /// Vistas derivadas del conocimiento (se recalculan solo cuando cambia: fichas nuevas).
  void refreshViews() {
    stations = engine!.stationsPayload();
    catalog = engine!.catalog();
  }

  void update(void Function() fn) {
    fn();
    notifyListeners();
  }

  void askFromAnywhere(String question, {String? station}) {
    pendingQuestion = question;
    pendingStation = station;
    tab = 3;
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    llm.dispose();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState super.notifier, required super.child});

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
