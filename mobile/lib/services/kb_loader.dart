import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Conocimiento validado cargado desde la base SQLite incluida en la app (sin red).
class KbBundle {
  KbBundle(this.kb, this.curated, this.db);
  final Map<String, dynamic> kb;
  final Map<String, dynamic> curated;
  final Database db;
}

class KbLoader {
  static const curatedNames = ['stations', 'graph', 'discrepancies', 'faq', 'policies', 'synonyms'];

  static Future<KbBundle> load() async {
    final dir = await getApplicationSupportDirectory();
    final dbPath = p.join(dir.path, 'nevadia.db');
    final data = await rootBundle.load('assets/kb/nevadia.db');
    final bytes = data.buffer.asUint8List();
    final marker = File(p.join(dir.path, 'nevadia.db.asset'));
    final signature = '${bytes.length}:${bytes.fold<int>(0, (a, b) => (a * 31 + b) & 0x7fffffff)}';
    if (!File(dbPath).existsSync() || !marker.existsSync() || marker.readAsStringSync() != signature) {
      await File(dbPath).writeAsBytes(bytes, flush: true);
      await marker.writeAsString(signature);
    }
    final db = await openDatabase(dbPath);
    final docs = await db.query('documents');
    final pages = await db.query('pages');
    final chunks = await db.query('chunks', where: 'card_id IS NULL', orderBy: 'id');
    final vocab = await db.query('vocab');
    final rects = await db.query('sentence_rects');
    final meta = await db.query('meta', where: 'key = ?', whereArgs: ['kb_version']);
    final kb = <String, dynamic>{
      'kb_version': int.tryParse('${meta.isEmpty ? 1 : meta.first['value']}') ?? 1,
      'documents': docs.map((d) => Map<String, dynamic>.from(d)).toList(),
      'pages': pages.map((d) => Map<String, dynamic>.from(d)).toList(),
      'chunks': chunks
          .map((c) => <String, dynamic>{
                ...c,
                'rects': jsonDecode((c['rects'] as String?) ?? '[]'),
                'time_sensitive': ((c['time_sensitive'] as int?) ?? 0) == 1,
              })
          .toList(),
      'vocab': {for (final r in vocab) r['token'] as String: r['stem'] as String},
      'sentence_rects': {for (final r in rects) r['key'] as String: jsonDecode(r['rects'] as String)},
    };
    final curated = <String, dynamic>{};
    for (final name in curatedNames) {
      curated[name] = jsonDecode(await rootBundle.loadString('assets/kb/curated/$name.json'));
    }
    return KbBundle(kb, curated, db);
  }
}
