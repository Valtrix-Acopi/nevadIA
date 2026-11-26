// NevadIA offline engine (pure Dart): public API barrel.
//
//   final kb = KnowledgeData.fromKbJson(jsonDecode(kbJsonString));
//   final engine = NevadiaEngine(kb: kb, curated: {'stations': ..., 'graph': ..., 'discrepancies': ...,
//                                                  'faq': ..., 'policies': ..., 'synonyms': ...}, llm: myBackend);
//   final resp = await engine.ask('¿Qué papel cumple el frailejón?', station: 'aguacerales');
library;

export 'engine.dart';
export 'guardian.dart' show Guardian, Intent, Assessment, Validation, minCoverage, minSupport, strongCoverage;
export 'knowledge.dart' show KnowledgeData, KnowledgeBase, Chunk, Hit, QueryAnalysis, TermGroup;
export 'llm_backend.dart';
export 'text.dart' show norm, tokens, stem, stripAccents, sentences;
