// Compares the Dart port against outputs recorded from the Python engine (use_llm=False).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  final golden = jsonDecode(File('test/engine/golden_python.json').readAsStringSync()) as Map<String, dynamic>;
  final engine = loadEngine();

  test('search ranking matches Python (BM25 + rerank)', () {
    final diffs = <String>[];
    for (final s in (golden['search'] as List).cast<Map<String, dynamic>>()) {
      final qa = engine.kb.analyze(s['q'] as String);
      final hits = engine.kb.search(qa, station: s['station'] as String?);
      final pyIds = [for (final h in s['hits'] as List) (h as List)[0]];
      final ids = [for (final h in hits) h.id];
      final pyGroups = [for (final g in s['groups'] as List) '${g[1]}:${(g[3] as num).toStringAsFixed(4)}'];
      final groups = [for (final g in qa.groups) '${g.corrected}:${g.weight.toStringAsFixed(4)}'];
      if (pyGroups.join(',') != groups.join(',')) diffs.add('${s['q']}\n  groups py=$pyGroups\n  dart=$groups');
      final pyHits = (s['hits'] as List).cast<List>();
      var scoresOk = pyHits.length == hits.length;
      for (var i = 0; scoresOk && i < hits.length; i++) {
        scoresOk = ((pyHits[i][1] as num) - hits[i].score).abs() < 2e-6 &&
            ((pyHits[i][2] as num) - hits[i].bm25).abs() < 2e-6 &&
            ((pyHits[i][3] as num) - hits[i].coverage).abs() < 2e-6;
      }
      if (pyIds.join(',') != ids.join(',') || !scoresOk) {
        final pyScores = [for (final h in s['hits'] as List) '${h[0]}:${(h[1] as num).toStringAsFixed(3)}/${(h[2] as num).toStringAsFixed(3)}'];
        final dScores = [for (final h in hits) '${h.id}:${h.score.toStringAsFixed(3)}/${h.bm25.toStringAsFixed(3)}'];
        diffs.add('${s['q']}\n  py=$pyScores\n  dart=$dScores');
      }
    }
    expect(diffs, isEmpty, reason: diffs.join('\n'));
  });

  test('responses match Python (status, mode, citations, text)', () async {
    final diffs = <String>[];
    for (final g in (golden['responses'] as List).cast<Map<String, dynamic>>()) {
      final r = await engine.ask(g['q'] as String,
          station: g['station'] as String?, detail: g['detail'] as String, useLlm: false, useCache: false);
      final cits = [for (final c in r['citations'] as List) '${c['doc_id']}|${c['page']}|${c['quote']}'];
      final pyCits = [for (final c in g['citations'] as List) '${c[0]}|${c[1]}|${c[2]}'];
      final problems = <String>[];
      if (r['status'] != g['status']) problems.add('status ${r['status']} != ${g['status']}');
      if (r['mode'] != g['mode']) problems.add('mode ${r['mode']} != ${g['mode']}');
      if (r['intent'] != g['intent']) problems.add('intent ${r['intent']} != ${g['intent']}');
      if (answerText(r) != g['text']) problems.add('text:\n    dart=${answerText(r)}\n    py  =${g['text']}');
      if (cits.join('\n') != pyCits.join('\n')) problems.add('citations:\n    dart=$cits\n    py  =$pyCits');
      if ((r['badges'] as List).join(',') != (g['badges'] as List).join(',')) {
        problems.add('badges ${r['badges']} != ${g['badges']}');
      }
      final notices = [for (final n in r['notices'] as List) n['type']];
      if (notices.join(',') != (g['notices'] as List).join(',')) problems.add('notices $notices != ${g['notices']}');
      if (r['more_available'] != g['more']) problems.add('more ${r['more_available']} != ${g['more']}');
      final gd = r['guardian'] as Map;
      final pg = g['guardian'] as Map;
      if (gd['coverage'] != pg['coverage'] || gd['reason'] != pg['reason']) {
        problems.add('guardian ${gd['coverage']}/${gd['reason']} != ${pg['coverage']}/${pg['reason']}');
      }
      if (jsonEncode(gd['unknown_terms']) != jsonEncode(pg['unknown_terms']) ||
          jsonEncode(gd['corrections']) != jsonEncode(pg['corrections'])) {
        problems.add('unknown/corrections ${gd['unknown_terms']}/${gd['corrections']} != '
            '${pg['unknown_terms']}/${pg['corrections']}');
      }
      final ctx = r['context'] as Map?;
      final pctx = g['context'] as Map?;
      String ctxSig(Map? c) => c == null ? '-' : '${c['title']}|${[for (final s in c['sentences'] as List) '${s['text']}#${s['cite']}'].join('/')}';
      if (ctxSig(ctx) != ctxSig(pctx)) problems.add('context ${ctxSig(ctx)} != ${ctxSig(pctx)}');
      final kinds = [for (final s in (r['answer'] as Map)['sentences'] as List) s['kind']];
      final cites = [for (final s in (r['answer'] as Map)['sentences'] as List) s['cite']];
      if (jsonEncode(kinds) != jsonEncode(g['kinds']) || jsonEncode(cites) != jsonEncode(g['cites'])) {
        problems.add('sentence kinds/cites $kinds/$cites != ${g['kinds']}/${g['cites']}');
      }
      final citKinds = [for (final c in r['citations'] as List) c['kind']];
      final pyCitKinds = [for (final c in g['citations'] as List) c[3]];
      if (jsonEncode(citKinds) != jsonEncode(pyCitKinds)) problems.add('citation kinds $citKinds != $pyCitKinds');
      if (problems.isNotEmpty) diffs.add('${g['q']} [${g['station']}/${g['detail']}]\n  ${problems.join('\n  ')}');
    }
    expect(diffs, isEmpty, reason: '${diffs.length} diffs\n${diffs.join('\n')}');
  });

  test('explore and identify match Python', () {
    final x = engine.explore(text: 'Quiero conocer los frailejones y me gustaría observar un cóndor de los Andes');
    final got = [for (final s in x['stops'] as List) [s['station']['id'], [for (final it in s['items'] as List) it['entity']]]];
    expect(jsonEncode(got), jsonEncode(golden['explore']));
    final ident = golden['identify'] as Map<String, dynamic>;
    ident.forEach((obs, ents) {
      final r = engine.identify(obs);
      expect([for (final c in r['candidates'] as List) c['entity']], ents, reason: obs);
    });
  });
}
