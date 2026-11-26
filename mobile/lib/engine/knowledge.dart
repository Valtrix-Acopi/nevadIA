// NevadIA Knowledge: BM25 (réplica de SQLite FTS5) + cobertura ponderada por IDF + grafo curado.
// Port of nevadia/knowledge.py (pure Dart, in memory).

import 'dart:convert';
import 'dart:math' as math;

import 'text.dart';

/// Incisos con datos que cambian (nivel de alerta): se omiten con «[…]» en citas y evidencia.
final RegExp redact = RegExp(r'\s*\(\s*actualmente en nivel de estado de alerta [^)]*\)', caseSensitive: false);
const double unknownWeight = 3.0;
const Map<String, double> sectionAdjust = {
  'Estructura de estaciones (zona norte)': -0.25,
  'Nodos del diagrama': -0.3,
};
final RegExp definitionQ = RegExp(r'^(que|quien|quienes) (es|son|significa) ');
const Map<String, double> kindAdjust = {
  'intro': -0.45,
  'glosario': 0.05,
  'salud': -0.2,
  'cultural': 0.0,
  'cientifico': 0.0,
  'ficha': 0.15,
};
const Set<String> excludedKinds = {'referencias'};

// FTS5 bm25 constants.
const double _k1 = 1.2;
const double _b = 0.75;
const int _ftsLimit = 60;

// ------------------------------------------------------------ parse helpers
int? asInt(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

double? asDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

bool asBool(dynamic v) {
  if (v == null) return false;
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v == '1' || v.toLowerCase() == 'true';
  return false;
}

List<List<double>> parseRects(dynamic v) {
  if (v == null) return <List<double>>[];
  dynamic raw = v;
  if (raw is String) {
    if (raw.trim().isEmpty) return <List<double>>[];
    try {
      raw = jsonDecode(raw);
    } catch (_) {
      return <List<double>>[];
    }
  }
  if (raw is! List) return <List<double>>[];
  final out = <List<double>>[];
  for (final r in raw) {
    if (r is List && r.length >= 4) {
      out.add([for (final x in r.take(4)) asDouble(x) ?? 0.0]);
    }
  }
  return out;
}

List<List<double>> copyRects(List<List<double>> r) => [for (final x in r) List<double>.from(x)];

/// Stable sort (Dart's List.sort is not guaranteed stable; Python's is).
void stableSort<T>(List<T> list, int Function(T a, T b) compare) {
  final indexed = [for (var i = 0; i < list.length; i++) MapEntry(i, list[i])];
  indexed.sort((x, y) {
    final c = compare(x.value, y.value);
    return c != 0 ? c : x.key.compareTo(y.key);
  });
  for (var i = 0; i < list.length; i++) {
    list[i] = indexed[i].value;
  }
}

// ------------------------------------------------------------------- model
class Chunk {
  final int id;
  final String docId;
  final int? page;
  final String? station;
  final String section;
  final String kind;
  final bool timeSensitive;
  final String text;
  final List<List<double>> rects;
  final String? cardId;
  final String stems;
  final String plain;
  late final List<String> stemList = pySplit(stems);
  late final Set<String> stemSetCache = stemList.toSet();
  late final Map<String, int> tf = () {
    final m = <String, int>{};
    for (final s in stemList) {
      m[s] = (m[s] ?? 0) + 1;
    }
    return m;
  }();

  /// Tokens in all FTS columns (stems + plain), as FTS5 `xColumnSize(-1)`.
  late final int ftsLength = stemList.length + pySplit(plain).length;

  Chunk({
    required this.id,
    required this.docId,
    required this.page,
    required this.station,
    required this.section,
    required this.kind,
    required this.timeSensitive,
    required this.text,
    required this.rects,
    required this.cardId,
    required this.stems,
    required this.plain,
  });

  factory Chunk.fromMap(Map<String, dynamic> r) {
    final text = (r['text'] ?? '').toString();
    final stems = r['stems'] as String?;
    final plain = r['plain'] as String?;
    final kind = r['kind'] as String?;
    return Chunk(
      id: asInt(r['id']) ?? 0,
      docId: (r['doc_id'] ?? '').toString(),
      page: asInt(r['page']),
      station: r['station'] as String?,
      section: (r['section'] as String?) ?? '',
      kind: (kind == null || kind.isEmpty) ? 'cientifico' : kind,
      timeSensitive: asBool(r['time_sensitive']),
      text: text,
      rects: parseRects(r['rects']),
      cardId: r['card_id'] as String?,
      stems: (stems == null || stems.isEmpty) ? stemsLine(text) : stems,
      plain: (plain == null || plain.isEmpty) ? norm(text) : plain,
    );
  }
}

class TermGroup {
  final String token; // palabra original de la pregunta
  final String corrected; // tras corrección ortográfica (si aplica)
  final List<String> stems; // raíz + sinónimos
  final double weight;
  final bool known;
  final bool generic;
  TermGroup(this.token, this.corrected, this.stems, this.weight, this.known, this.generic);
}

class QueryAnalysis {
  final String question;
  final List<TermGroup> groups;
  final List<String> stations;
  final List<String> unknown;
  final Map<String, String> corrections;
  QueryAnalysis(this.question, this.groups, this.stations, this.unknown, this.corrections);

  double get totalWeight => groups.fold(0.0, (a, g) => a + g.weight);
  List<TermGroup> get informative => [for (final g in groups) if (!g.generic) g];
}

class Hit {
  final Chunk chunk;
  double bm25 = 0.0;
  double coverage = 0.0;
  double matchedWeight = 0.0;
  double score = 0.0;
  List<String> matched = <String>[];
  Hit(this.chunk);

  int get id => chunk.id;
  String get docId => chunk.docId;
  int? get page => chunk.page;
  String? get station => chunk.station;
  String get section => chunk.section;
  String get kind => chunk.kind;
  bool get timeSensitive => chunk.timeSensitive;
  String get text => chunk.text;
  List<List<double>> get rects => chunk.rects;
  String? get cardId => chunk.cardId;
  Set<String> get stemSet => chunk.stemSetCache;
}

/// Raw knowledge data (exported kb.json or rows from the SQLite copy).
class KnowledgeData {
  final int kbVersion;
  final List<Map<String, dynamic>> documents;
  final List<Map<String, dynamic>> pages;
  final List<Chunk> chunks;
  final Map<String, String> vocab;
  final Map<String, List<List<double>>> sentenceRects;

  KnowledgeData({
    required List<Map<String, dynamic>> documents,
    required List<Map<String, dynamic>> pages,
    required List<Map<String, dynamic>> chunks,
    Map<String, dynamic>? vocab,
    Map<String, dynamic>? sentenceRects,
    this.kbVersion = 1,
  })  : documents = [for (final d in documents) Map<String, dynamic>.from(d)],
        pages = [for (final p in pages) Map<String, dynamic>.from(p)],
        chunks = [for (final c in chunks) Chunk.fromMap(c)],
        vocab = {for (final e in (vocab ?? const {}).entries) e.key: e.value.toString()},
        sentenceRects = {for (final e in (sentenceRects ?? const {}).entries) e.key: parseRects(e.value)};

  factory KnowledgeData.fromKbJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> rows(String k) =>
        [for (final r in (json[k] as List? ?? const [])) (r as Map).cast<String, dynamic>()];
    return KnowledgeData(
      documents: rows('documents'),
      pages: rows('pages'),
      chunks: rows('chunks'),
      vocab: (json['vocab'] as Map?)?.cast<String, dynamic>(),
      sentenceRects: (json['sentence_rects'] as Map?)?.cast<String, dynamic>(),
      kbVersion: asInt(json['kb_version']) ?? 1,
    );
  }
}

// --------------------------------------------------------- difflib port
/// difflib.SequenceMatcher(None, a, b).ratio() (no junk; autojunk only applies to len(b) >= 200).
double sequenceRatio(String a, String b) {
  final b2j = <int, List<int>>{};
  for (var j = 0; j < b.length; j++) {
    b2j.putIfAbsent(b.codeUnitAt(j), () => <int>[]).add(j);
  }
  var matches = 0;
  final queue = <List<int>>[
    [0, a.length, 0, b.length]
  ];
  while (queue.isNotEmpty) {
    final q = queue.removeLast();
    final alo = q[0], ahi = q[1], blo = q[2], bhi = q[3];
    var besti = alo, bestj = blo, bestsize = 0;
    var j2len = <int, int>{};
    for (var i = alo; i < ahi; i++) {
      final newj2len = <int, int>{};
      for (final j in b2j[a.codeUnitAt(i)] ?? const <int>[]) {
        if (j < blo) continue;
        if (j >= bhi) break;
        final k = (j2len[j - 1] ?? 0) + 1;
        newj2len[j] = k;
        if (k > bestsize) {
          besti = i - k + 1;
          bestj = j - k + 1;
          bestsize = k;
        }
      }
      j2len = newj2len;
    }
    while (besti > alo && bestj > blo && a.codeUnitAt(besti - 1) == b.codeUnitAt(bestj - 1)) {
      besti--;
      bestj--;
      bestsize++;
    }
    while (besti + bestsize < ahi &&
        bestj + bestsize < bhi &&
        a.codeUnitAt(besti + bestsize) == b.codeUnitAt(bestj + bestsize)) {
      bestsize++;
    }
    if (bestsize > 0) {
      matches += bestsize;
      if (alo < besti && blo < bestj) queue.add([alo, besti, blo, bestj]);
      if (besti + bestsize < ahi && bestj + bestsize < bhi) {
        queue.add([besti + bestsize, ahi, bestj + bestsize, bhi]);
      }
    }
  }
  final t = a.length + b.length;
  return t == 0 ? 1.0 : 2.0 * matches / t;
}

/// difflib.get_close_matches(word, possibilities, n=1, cutoff).
String? closeMatch(String word, Iterable<String> possibilities, double cutoff) {
  String? best;
  var bestScore = -1.0;
  for (final x in possibilities) {
    final r = sequenceRatio(x, word);
    if (r < cutoff) continue;
    if (r > bestScore || (r == bestScore && best != null && x.compareTo(best) > 0)) {
      best = x;
      bestScore = r;
    }
  }
  return best;
}

// ------------------------------------------------------------ knowledge base
class KnowledgeBase {
  final KnowledgeData data;
  final List<Chunk> chunks;
  late final Map<String, List<String>> expandMap;
  late final Set<String> generic;
  late final List<Map<String, dynamic>> stations;
  late final Map<String, Map<String, dynamic>> stationById;
  late final List<MapEntry<String, String>> stationAliases; // (alias normalizado, station id)
  final Map<String, Map<String, dynamic>> docs = {};
  final Map<String, Map<String, dynamic>> _pages = {};
  final Map<String, List<MapEntry<List<String>, List<List<double>>>>> _rectsByPage = {};
  int kbVersion;

  // índice
  int N = 1;
  Map<String, int> df = {};
  Set<String> vocab = {};
  Map<String, List<String>> _vocabIndex = {};
  double _avgdl = 1.0;
  final Map<int, Chunk> _byId = {};

  KnowledgeBase(this.data, {required Map<String, dynamic> stationsJson, required Map<String, dynamic> synonymsJson})
      : chunks = List<Chunk>.from(data.chunks),
        kbVersion = data.kbVersion {
    expandMap = {
      for (final e in ((synonymsJson['expand'] as Map?) ?? const {}).entries)
        e.key.toString(): [for (final w in (e.value as List)) w.toString()]
    };
    generic = {for (final g in (synonymsJson['generic_terms'] as List? ?? const [])) g.toString()};
    stations = [for (final s in (stationsJson['stations'] as List? ?? const [])) (s as Map).cast<String, dynamic>()];
    stationById = {for (final s in stations) s['id'] as String: s};
    final aliasSet = <String>{};
    final aliases = <MapEntry<String, String>>[];
    for (final s in stations) {
      final names = <String>[
        for (final a in (s['aliases'] as List? ?? const [])) a.toString(),
        s['name'].toString(),
        if (s['alt_name'] != null && s['alt_name'].toString().isNotEmpty) s['alt_name'].toString(),
      ];
      for (final a in names) {
        final n = norm(a);
        final key = '$n|${s['id']}';
        if (n.isNotEmpty && aliasSet.add(key)) aliases.add(MapEntry(n, s['id'] as String));
      }
    }
    aliases.sort((x, y) {
      final c = y.key.length.compareTo(x.key.length);
      if (c != 0) return c;
      final c2 = x.key.compareTo(y.key);
      return c2 != 0 ? c2 : x.value.compareTo(y.value);
    });
    stationAliases = aliases;
    for (final d in data.documents) {
      docs[d['id'].toString()] = d;
    }
    for (final p in data.pages) {
      _pages['${p['doc_id']}|${asInt(p['page'])}'] = p;
    }
    data.sentenceRects.forEach((key, rects) {
      final parts = key.split('|');
      if (parts.length < 3) return;
      final pageKey = '${parts[0]}|${parts[1]}';
      final words = pySplit(parts.sublist(2).join('|'));
      _rectsByPage.putIfAbsent(pageKey, () => []).add(MapEntry(words, rects));
    });
    refresh();
  }

  // ------------------------------------------------------------------ estado
  void refresh() {
    N = math.max(chunks.length, 1);
    df = {};
    vocab = {};
    _byId.clear();
    var totalLen = 0;
    for (final c in chunks) {
      _byId[c.id] = c;
      for (final s in c.stemSetCache) {
        df[s] = (df[s] ?? 0) + 1;
      }
      vocab.addAll(pySplit(c.plain));
      totalLen += c.ftsLength;
    }
    _avgdl = chunks.isEmpty ? 1.0 : totalLen / chunks.length;
    _vocabIndex = {};
    for (final w in vocab) {
      if (w.length >= 4) _vocabIndex.putIfAbsent(w[0], () => <String>[]).add(w);
    }
  }

  int get nextChunkId => chunks.fold<int>(0, (m, c) => c.id > m ? c.id : m) + 1;

  void addChunk(Chunk c) {
    chunks.add(c);
  }

  void removeChunksWhere(bool Function(Chunk c) test) {
    chunks.removeWhere(test);
  }

  double idf(String s) {
    final n = df[s] ?? 0;
    return math.log(1 + (N - n + 0.5) / (n + 0.5));
  }

  // --------------------------------------------------------------- consulta
  /// Corrige errores de digitación solo en palabras largas y muy parecidas (evita 'comen' -> 'comenzo').
  String? correct(String tok) {
    if (tok.length < 6) return null;
    final cands = [
      for (final w in _vocabIndex[tok[0]] ?? const <String>[])
        if ((w.length - tok.length).abs() <= 1) w
    ];
    return closeMatch(tok, cands, 0.86);
  }

  List<String> detectStations(String question) {
    final q = ' ${norm(question)} ';
    final found = <String>[];
    for (final a in stationAliases) {
      if (q.contains(' ${a.key} ') && !found.contains(a.value)) found.add(a.value);
    }
    return found;
  }

  QueryAnalysis analyze(String question) {
    final qNorm = ' ${norm(question)} ';
    final stationTokens = <String>{};
    final stationsFound = <String>[];
    for (final a in stationAliases) {
      if (qNorm.contains(' ${a.key} ')) {
        if (!stationsFound.contains(a.value)) stationsFound.add(a.value);
        stationTokens.addAll(a.key.split(' '));
      }
    }
    final groups = <TermGroup>[];
    final unknown = <String>[];
    final corrections = <String, String>{};
    final seen = <String>{};
    for (final tok in contentTokens(question, query: true)) {
      if (stationTokens.contains(tok) || seen.contains(tok)) continue;
      seen.add(tok);
      var corrected = tok;
      if (!vocab.contains(tok) && tok.length >= 5 && !isDigits(tok)) {
        final fix = correct(tok);
        if (fix != null) {
          corrected = fix;
          corrections[tok] = fix;
        }
      }
      final words = <String>[corrected, ...?expandMap[corrected], ...?expandMap[tok]];
      final stems = <String>[];
      for (final w in words) {
        for (final t in tokens(w)) {
          final s = stem(t);
          if (!stems.contains(s)) stems.add(s);
        }
      }
      final knownStems = [for (final s in stems) if ((df[s] ?? 0) > 0) s];
      final known = knownStems.isNotEmpty;
      final base = stem(corrected);
      double weight;
      if ((df[base] ?? 0) > 0) {
        weight = idf(base);
      } else if (known) {
        weight = knownStems.map(idf).reduce(math.max);
      } else {
        weight = unknownWeight;
        unknown.add(tok);
      }
      final isGeneric = generic.contains(tok) || generic.contains(corrected);
      if (isGeneric) weight *= 0.05;
      groups.add(TermGroup(tok, corrected, stems, weight, known, isGeneric));
    }
    if (groups.isEmpty && stationTokens.isNotEmpty) {
      final sorted = stationTokens.toList()..sort();
      for (final tok in sorted) {
        if (const {'valle', 'de', 'las', 'sector'}.contains(tok)) continue;
        final s = stem(tok);
        groups.add(TermGroup(tok, tok, [s], idf(s), (df[s] ?? 0) > 0, false));
      }
    }
    return QueryAnalysis(question, groups, stationsFound, unknown, corrections);
  }

  void scoreHit(QueryAnalysis qa, Hit h) {
    var total = qa.totalWeight;
    if (total == 0) total = 1.0;
    final matched = <String>[];
    var mw = 0.0;
    for (final g in qa.groups) {
      if (g.stems.any(h.stemSet.contains)) {
        matched.add(g.token);
        mw += g.weight;
      }
    }
    h.matched = matched;
    h.matchedWeight = mw;
    h.coverage = mw / total;
  }

  static final RegExp _stemToken = RegExp(r'^[a-z0-9]+$');

  /// FTS5 `bm25(chunks_fts, 1.0, 0.0)` over `stems : (s1 OR s2 ...)`, best first, LIMIT 60.
  List<MapEntry<Chunk, double>> bm25(List<String> stems) {
    final idfs = <String, double>{};
    for (final s in stems) {
      final n = df[s] ?? 0;
      var v = math.log((N - n + 0.5) / (n + 0.5));
      if (v <= 0.0) v = 1e-6;
      idfs[s] = v;
    }
    final out = <MapEntry<Chunk, double>>[];
    for (final c in chunks) {
      var score = 0.0;
      var any = false;
      final d = c.ftsLength.toDouble();
      for (final s in stems) {
        final f = c.tf[s];
        if (f == null || f == 0) continue;
        any = true;
        score += idfs[s]! * ((f * (_k1 + 1.0)) / (f + _k1 * (1 - _b + _b * d / _avgdl)));
      }
      if (any) out.add(MapEntry(c, score));
    }
    out.sort((x, y) {
      final cmp = y.value.compareTo(x.value);
      return cmp != 0 ? cmp : x.key.id.compareTo(y.key.id);
    });
    return out.length > _ftsLimit ? out.sublist(0, _ftsLimit) : out;
  }

  List<Hit> search(QueryAnalysis qa, {String? station, int k = 8, Set<String>? includeKinds}) {
    final stems = <String>[];
    for (final g in qa.groups) {
      for (final s in g.stems) {
        if ((df[s] ?? 0) > 0 && !stems.contains(s) && _stemToken.hasMatch(s)) stems.add(s);
      }
    }
    if (stems.isEmpty) return <Hit>[];
    final rows = bm25(stems);
    final hits = <Hit>[];
    final targetStations = qa.stations.isNotEmpty ? qa.stations.toSet() : (station != null ? {station} : <String>{});
    for (final r in rows) {
      final h = Hit(r.key);
      if (excludedKinds.contains(h.kind)) continue;
      if (includeKinds != null && !includeKinds.contains(h.kind)) continue;
      h.bm25 = r.value;
      scoreHit(qa, h);
      hits.add(h);
    }
    if (hits.isEmpty) return <Hit>[];
    var topBm = hits.map((h) => h.bm25).reduce(math.max);
    if (topBm == 0) topBm = 1.0;
    final definitional = definitionQ.hasMatch(norm(qa.question));
    final defTerms = definitional ? [for (final g in qa.groups) if (!g.generic) g.corrected] : <String>[];
    final stationNames = [for (final a in stationAliases) if (qa.stations.contains(a.value)) a.key];
    for (final h in hits) {
      var boost = 0.0;
      if (targetStations.isNotEmpty) {
        if (targetStations.contains(h.station)) {
          boost = 0.35;
        } else if (h.station != null) {
          boost = -0.15;
        }
      }
      if (definitional && h.kind == 'glosario') boost += 0.35;
      if (defTerms.isNotEmpty && defines(h.text, defTerms)) boost += 0.45;
      if (qa.stations.isNotEmpty) {
        final nt = ' ${norm(h.text)} ';
        if (stationNames.any((a) => nt.contains(' $a '))) boost += 0.2;
      }
      h.score = 1.6 * h.coverage +
          0.6 * (h.bm25 / topBm) +
          boost +
          (kindAdjust[h.kind] ?? 0.0) +
          (sectionAdjust[h.section] ?? 0.0);
    }
    stableSort<Hit>(hits, (a, b) => b.score.compareTo(a.score));
    return hits.length > k ? hits.sublist(0, k) : hits;
  }

  static final Map<String, List<RegExp>> _defineCache = {};

  /// ¿El fragmento define el término? ("Páramo: ...", "el páramo es ...", "páramo propiamente dicho: Es ...").
  static bool defines(String text, List<String> terms) {
    final low = stripAccents(text.toLowerCase());
    for (final t in terms) {
      final res = _defineCache.putIfAbsent(t, () {
        final stemT = RegExp.escape(t.length > 4 ? t.substring(0, t.length - 1) : t);
        return [
          RegExp('\\b$stemT\\w*(\\s+\\w+){0,2}\\s*:\\s'),
          RegExp('\\b$stemT\\w*(\\s+\\w+){0,2}\\s+(es|son|se define|funciona como|actua como)\\s'),
        ];
      });
      if (res[0].hasMatch(low) || res[1].hasMatch(low)) return true;
    }
    return false;
  }

  // ------------------------------------------------------------- evidencia
  /// Texto previo/siguiente en la misma página, para completar oraciones cortadas.
  List<String> neighbors(Hit h) {
    if (h.cardId != null || h.page == null) return ['', ''];
    String find(int id) {
      final c = _byId[id];
      if (c == null || c.docId != h.docId || c.page != h.page || c.section != h.section) return '';
      return c.text;
    }

    return [find(h.id - 1), find(h.id + 1)];
  }

  static final RegExp _afterStop = RegExp(r'(?<=[.!?])\s+');
  static final RegExp _endsSentence = RegExp('[.!?»”"]\\s*\$');
  static final RegExp _bareNumber = RegExp(r'^\d+\.?$');

  /// Fragmento con su oración inicial y final completas (sin salir de la página).
  String fullText(Hit h) {
    var text = h.text;
    final nb = neighbors(h);
    final prev = nb[0], nxt = nb[1];
    if (prev.isNotEmpty && startsLower(text)) {
      final tail = prev.split(_afterStop).last;
      text = '$tail $text';
    }
    if (nxt.isNotEmpty && !_endsSentence.hasMatch(text)) {
      final head = nxt.split(_afterStop).first;
      if (wordCount(head) < 60 && !_bareNumber.hasMatch(head.trim())) {
        text = '$text $head';
      }
    }
    return text;
  }

  /// Oraciones del pasaje que mejor responden la pregunta (texto literal, en su orden original).
  List<String> bestSentences(QueryAnalysis qa, String text,
      {int maxSentences = 2, int maxWords = 70, RegExp? prefer, RegExp? exclude}) {
    text = text.replaceAll(redact, ' […]');
    final sents = [
      for (final s in sentences(text))
        if (!(exclude != null && exclude.hasMatch(norm(s)))) s
    ];
    if (sents.isEmpty) return <String>[];
    final stationNames = [for (final a in stationAliases) if (qa.stations.contains(a.value)) a.key];
    final scored = <_Scored>[];
    for (var i = 0; i < sents.length; i++) {
      final s = sents[i];
      final st = stemSet(s);
      var w = 0.0;
      for (final g in qa.groups) {
        if (g.stems.any(st.contains)) w += g.weight;
      }
      final ns = ' ${norm(s)} ';
      if (stationNames.isNotEmpty && stationNames.any((a) => ns.contains(' $a '))) w += 1.0;
      if (prefer != null && prefer.hasMatch(ns)) w += 2.0;
      if (!isComplete(s)) w *= 0.6;
      if (startsLower(s)) w *= 0.6;
      if (wordCount(s) > 75) w *= 0.7;
      scored.add(_Scored(w, i, s));
    }
    // Python: scored.sort(reverse=True) over (w, -i, s)
    scored.sort((a, b) {
      final c = b.w.compareTo(a.w);
      if (c != 0) return c;
      final c2 = a.i.compareTo(b.i);
      if (c2 != 0) return c2;
      return b.s.compareTo(a.s);
    });
    final best = scored.first;
    final chosen = <_Scored>[best];
    var used = wordCount(best.s);
    for (final sc in scored.skip(1)) {
      if (chosen.length >= maxSentences) break;
      if (sc.w < 0.5 * best.w || sc.w <= 0 || !isComplete(sc.s) || used + wordCount(sc.s) > maxWords) continue;
      chosen.add(sc);
      used += wordCount(sc.s);
    }
    chosen.sort((a, b) => a.i.compareTo(b.i));
    return [for (final c in chosen) c.s];
  }

  // -------------------------------------------------------------- páginas
  /// Rectángulos del pasaje citado (precalculados por oración) para resaltarlo en la página.
  List<List<double>> locate(String docId, int? page, String quote, {List<List<double>>? fallback}) {
    if (page == null || page == 0) return copyRects(fallback ?? const []);
    final words = pySplit(norm(quote));
    final key = '$docId|$page|${words.take(8).join(' ')}';
    final exact = data.sentenceRects[key];
    if (exact != null && exact.isNotEmpty) return copyRects(exact);
    if (words.length >= 3) {
      for (final e in _rectsByPage['$docId|$page'] ?? const <MapEntry<List<String>, List<List<double>>>>[]) {
        final head = e.key;
        if (head.length < 3 || e.value.isEmpty) continue;
        final n = math.min(head.length, words.length);
        var same = true;
        for (var i = 0; i < n; i++) {
          if (head[i] != words[i]) {
            same = false;
            break;
          }
        }
        if (same) return copyRects(e.value);
      }
    }
    return copyRects(fallback ?? const []);
  }

  Map<String, dynamic>? pageInfo(String docId, int? page) {
    if (page == null) return null;
    final p = _pages['$docId|$page'];
    if (p == null) return null;
    return {
      'doc_id': p['doc_id'],
      'page': asInt(p['page']),
      'width': asDouble(p['width']),
      'height': asDouble(p['height']),
      'image': p['image'],
    };
  }

  /// Concatenated normalized text of the chunks of a page (the kb has no raw page text).
  String pageChunkText(String docId, int page) {
    final rows = [for (final c in chunks) if (c.docId == docId && c.page == page) c]
      ..sort((a, b) => a.id.compareTo(b.id));
    return norm(rows.map((c) => c.text).join(' '));
  }

  Hit? findChunkForQuote(String docId, int page, String quote) {
    final qn = norm(quote);
    final head = pySplit(qn).take(7).join(' ');
    final rows = [for (final c in chunks) if (c.docId == docId && c.page == page) c]
      ..sort((a, b) => a.id.compareTo(b.id));
    for (final r in rows) {
      if (head.isNotEmpty && r.plain.contains(head)) return Hit(r);
    }
    return rows.isNotEmpty ? Hit(rows.first) : null;
  }
}

class _Scored {
  final double w;
  final int i;
  final String s;
  _Scored(this.w, this.i, this.s);
}
