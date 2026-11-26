import 'dart:convert';
import 'dart:io';

import 'package:nevadia/engine/nevadia_engine.dart';

const curatedNames = ['stations', 'graph', 'discrepancies', 'faq', 'policies', 'synonyms'];

Map<String, dynamic> loadKbJson() =>
    jsonDecode(File('assets/kb/kb.json').readAsStringSync()) as Map<String, dynamic>;

Map<String, dynamic> loadCurated() => {
      for (final n in curatedNames)
        n: jsonDecode(File('assets/kb/curated/$n.json').readAsStringSync()) as Map<String, dynamic>
    };

NevadiaEngine loadEngine({LlmBackend? llm}) =>
    NevadiaEngine(kb: KnowledgeData.fromKbJson(loadKbJson()), curated: loadCurated(), llm: llm);

Set<String> pages(Map<String, dynamic> r) =>
    {for (final c in r['citations'] as List) '${(c as Map)['doc_id']}:${c['page']}'};

String answerText(Map<String, dynamic> r) => (r['answer'] as Map)['text'] as String;
