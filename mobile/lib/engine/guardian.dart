// NevadIA Guardian: capas de protección contra respuestas inventadas o inseguras.
// Port of nevadia/guardian.py (pure Dart).
//
// 1. Clasificación de intención (reglas deterministas, editables en policies.json).
// 2. Suficiencia de evidencia (cobertura ponderada de la pregunta en los fragmentos).
// 3. Discrepancias conocidas entre guiones (discrepancies.json).
// 4. Validación de cada oración generada: respaldo léxico, cifras, nombres propios y
//    afirmaciones de seguridad/permiso. La cita la asigna el sistema, no el modelo.

import 'knowledge.dart';
import 'text.dart';

const double minCoverage = 0.6; // parte ponderada de la pregunta que debe aparecer en la evidencia
const double minSupport = 0.6; // parte de cada oración generada que debe estar en su pasaje
const double strongCoverage = 0.8; // con esta cobertura se acepta la respuesta extractiva si el modelo falla

/// Palabras que el modelo usa para conectar ideas y que no constituyen una afirmación verificable.
final Set<String> filler = '''importante importantes ayuda ayudan permite permiten lugar forma formas proceso procesos llamado llamada
    llama tipo tipos parte partes hace hacen hacer puede pueden gran grande grandes mucho muchos mayor manera asi
    ademas cada aqui alli donde cuando porque pues entonces son ser fue era estan tiene tienen tener haber existe
    existen gracias nevadia guion guiones segun dice indica explica menciona describe senala texto fragmento
    evidencia informacion ejemplo decir significa visitante visitantes muy bien cosa cosas tambien ocurre sucede'''
    .trim()
    .split(RegExp(r'\s+'))
    .toSet();
final Set<String> fillerStems = {for (final w in filler) stem(w)};

final RegExp healthTerms =
    RegExp(r'\b(mal agudo|mam|hipoxia|sintomas?|altura|altitud|aclimatacion|edema|cefalea|soroche)\b');
final RegExp presenceRe = RegExp(
    r'\b(hay|habra|existen?|viven?|habitan?|se ven?|puedo ver|podemos ver|se puede ver|encuentra|encontrar|avistar|observar|ver)\b');
final RegExp inventoryRe =
    RegExp(r'\b(que|cuales|cuantos|cuantas) (animales|fauna|aves|pajaros|plantas|flora|especies|vegetacion)\b');
final RegExp locationRe = RegExp(r'\b(?<!de )(donde|en que (estacion|parte|lugar|sitio)|en cual estacion)\b');

/// Muletillas del modelo que se eliminan antes de validar y mostrar.
final RegExp leadIn = RegExp(
    r'^(seg[uú]n|de acuerdo con|conforme a)\s+(el|la|los|las)?\s*(guion|guiones|evidencia|fragmento|'
    r'texto|dato|datos|informaci[oó]n|glosario|salud)[^,]*,\s*',
    caseSensitive: false);

/// Python's Unicode `\b` around a capitalized word (Dart's `\b` is ASCII-only).
/// `(?<!^)` is applied by skipping matches at offset 0.
final RegExp properRe = RegExp(
    r'(?<![.!?¿¡]\s)(?<![\p{L}\p{N}_])([A-ZÁÉÍÓÚÑ][a-záéíóúñ]{3,})(?![\p{L}\p{N}_])',
    unicode: true);

final RegExp _negBefore = RegExp(r'\b(no|nunca|jamas|ni)\s*$');
final RegExp _noWord = RegExp(r'\bno\b');
final RegExp _citeMark = RegExp(r'\s*\[\d+\]\s*');
final RegExp _ws = RegExp(r'\s+');

class Intent {
  final String id;
  final String status;
  final String message;
  final String detail;
  final String pattern;
  const Intent(this.id, {this.status = 'answered', this.message = '', this.detail = '', this.pattern = ''});
}

class Assessment {
  final bool sufficient;
  final String reason;
  final double coverage;
  const Assessment(this.sufficient, this.reason, [this.coverage = 0.0]);
}

class Validation {
  final List<Map<String, dynamic>> kept = []; // {text, passage, support, llm_cited}
  final List<Map<String, dynamic>> rejected = []; // {text, reason}
}

class _IntentRule {
  final Map<String, dynamic> item;
  final List<RegExp> patterns;
  _IntentRule(this.item, this.patterns);
}

class Guardian {
  late final String referral;
  late final List<_IntentRule> _intents;
  late final List<RegExp> unsafe;
  late final List<String> normative;
  late final List<String> normativeStrong;
  late final List<Map<String, dynamic>> currentContext;
  late final List<Map<String, dynamic>> discrepancies;

  Guardian({required Map<String, dynamic> policies, required Map<String, dynamic> discrepanciesJson}) {
    referral = (policies['referral'] ?? '').toString();
    final items = [for (final i in (policies['intents'] as List? ?? const [])) (i as Map).cast<String, dynamic>()];
    stableSort<Map<String, dynamic>>(
        items, (a, b) => (asInt(b['priority']) ?? 0).compareTo(asInt(a['priority']) ?? 0));
    _intents = [
      for (final it in items)
        _IntentRule(it, [for (final p in (it['patterns'] as List)) RegExp(p.toString())])
    ];
    unsafe = [for (final p in (policies['unsafe_claims'] as List? ?? const [])) RegExp(p.toString())];
    normative = [for (final m in (policies['normative_markers'] as List? ?? const [])) norm(m.toString())];
    normativeStrong = [for (final m in (policies['normative_strong'] as List? ?? const [])) norm(m.toString())];
    currentContext = [
      for (final c in (policies['current_info_context'] as List? ?? const [])) (c as Map).cast<String, dynamic>()
    ];
    discrepancies = [
      for (final d in (discrepanciesJson['items'] as List? ?? const [])) (d as Map).cast<String, dynamic>()
    ];
  }

  // ------------------------------------------------------------ 1. intención
  Intent classify(String question) {
    final q = norm(question);
    for (final rule in _intents) {
      for (final p in rule.patterns) {
        if (p.hasMatch(q)) {
          return Intent(rule.item['id'].toString(),
              status: (rule.item['status'] ?? 'answered').toString(),
              message: (rule.item['message'] ?? '').toString(),
              detail: (rule.item['detail'] ?? '').toString(),
              pattern: p.pattern);
        }
      }
    }
    return const Intent('FACTUAL');
  }

  static bool isHealthTopic(String question) => healthTerms.hasMatch(norm(question));

  static bool asksPresence(String question) => presenceRe.hasMatch(norm(question));

  static String? asksInventory(String question) {
    final m = inventoryRe.firstMatch(norm(question));
    if (m == null) return null;
    return const {'plantas', 'flora', 'vegetacion'}.contains(m.group(2)) ? 'flora' : 'fauna';
  }

  static bool asksLocation(String question) => locationRe.hasMatch(norm(question));

  // ------------------------------------------------------ 2. suficiencia
  Assessment assess(QueryAnalysis qa, List<Hit> hits) {
    final informative = qa.informative;
    if (qa.groups.isEmpty || informative.isEmpty) return const Assessment(false, 'ambigua');
    if (!informative.any((g) => g.known)) return const Assessment(false, 'tema_no_documentado');
    if (hits.isEmpty) return const Assessment(false, 'sin_evidencia');
    final best = hits.first;
    if (best.coverage >= minCoverage) return Assessment(true, 'suficiente', best.coverage);
    return Assessment(false, 'evidencia_parcial', best.coverage);
  }

  /// Para preguntas de permiso: solo sirve evidencia con lenguaje normativo explícito.
  /// Prefiere restricciones claras ("restringido", "no deben", "intangible") sobre marcas débiles.
  Hit? normativeHit(List<Hit> hits) {
    Hit? best;
    List<num>? bestKey;
    for (var rank = 0; rank < hits.length && rank < 6; rank++) {
      final h = hits[rank];
      final t = norm(h.text);
      if (h.coverage < 0.4) continue;
      final strong = normativeStrong.any(t.contains);
      final weak = normative.any(t.contains);
      if (!(strong || weak)) continue;
      final key = <num>[strong ? 1 : 0, h.coverage, -rank];
      if (bestKey == null || _tupleGreater(key, bestKey)) {
        best = h;
        bestKey = key;
      }
    }
    return best;
  }

  static bool _tupleGreater(List<num> a, List<num> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] > b[i]) return true;
      if (a[i] < b[i]) return false;
    }
    return false;
  }

  // ------------------------------------------------------ 3. discrepancias
  Map<String, dynamic>? matchDiscrepancy(String question) {
    final toks = tokens(question).toSet();
    final sts = {for (final t in toks) stem(t)};
    Map<String, dynamic>? best;
    var bestN = 0;
    for (final item in discrepancies) {
      final groups = [for (final g in (item['triggers_all'] as List)) [for (final w in (g as List)) w.toString()]];
      final all = groups.every((g) => g.any((w) => toks.contains(w) || sts.contains(stem(w))));
      if (all && groups.length > bestN) {
        best = item;
        bestN = groups.length;
      }
    }
    return best;
  }

  Map<String, dynamic>? currentInfoContext(String question) {
    final toks = tokens(question).toSet();
    for (final ctx in currentContext) {
      if ((ctx['triggers'] as List).any((t) => toks.contains(t.toString()))) return ctx;
    }
    return null;
  }

  // -------------------------------------------------- 4. validación de salida
  bool unsafeClaim(String text) {
    final t = norm(text);
    for (final p in unsafe) {
      for (final m in p.allMatches(t)) {
        final before = t.substring(m.start - 14 < 0 ? 0 : m.start - 14, m.start);
        final last6 = before.length > 6 ? before.substring(before.length - 6) : before;
        if (_negBefore.hasMatch(before) || _noWord.hasMatch(last6)) continue;
        return true;
      }
    }
    return false;
  }

  static double support(Set<String> sentenceStems, Set<String> passageStems) {
    if (sentenceStems.isEmpty) return 0.0;
    var hit = 0;
    for (final s in sentenceStems) {
      if (passageStems.contains(s) ||
          (s.length >= 5 && passageStems.any((p) => p.startsWith(s.substring(0, 5))))) {
        hit += 1;
      }
    }
    return hit / sentenceStems.length;
  }

  static List<String> properNames(String text) => [
        for (final m in properRe.allMatches(text))
          if (m.start > 0) m.group(1)!
      ];

  /// Valida oración por oración; reasigna la cita al pasaje que mejor la respalda.
  ///
  /// `allowedNames`: nombres propios de contexto (p. ej. la estación actual) que pueden aparecer
  /// aunque no estén en el pasaje; igual cuentan para el respaldo léxico.
  Validation validate(List<dynamic> items, List<String> passages, {Set<String>? allowedNames}) {
    final pStems = [for (final p in passages) stemSet(p)];
    final pNorm = [for (final p in passages) ' ${norm(p)} '];
    final pNums = [for (final p in passages) rawNumbers(p)];
    final out = Validation();
    for (final raw in items) {
      final item = raw is Map ? raw.cast<String, dynamic>() : <String, dynamic>{'texto': raw?.toString() ?? ''};
      var text = (item['texto'] ?? '').toString().replaceAll(_ws, ' ').trim();
      text = text.replaceAll(_citeMark, ' ').trim();
      text = text.replaceFirst(leadIn, '').trim();
      if (text.isNotEmpty) text = capitalizeFirst(text);
      if (text.length < 12) {
        out.rejected.add({'text': text, 'reason': 'oración vacía o demasiado corta'});
        continue;
      }
      if (unsafeClaim(text)) {
        out.rejected.add({'text': text, 'reason': 'afirmación de seguridad o permiso no respaldada'});
        continue;
      }
      final st = {for (final s in contentStems(text)) if (!fillerStems.contains(s)) s};
      if (st.isEmpty) {
        out.rejected.add({'text': text, 'reason': 'sin contenido verificable'});
        continue;
      }
      final scores = [for (final ps in pStems) support(st, ps)];
      if (scores.isEmpty) {
        out.rejected.add({'text': text, 'reason': 'sin pasajes'});
        continue;
      }
      var best = 0;
      for (var i = 1; i < scores.length; i++) {
        if (scores[i] > scores[best]) best = i;
      }
      if (scores[best] < minSupport) {
        out.rejected.add({'text': text, 'reason': 'sin respaldo suficiente (${(scores[best] * 100).round()}%)'});
        continue;
      }
      final nums = rawNumbers(text);
      if (nums.isNotEmpty && !pNums[best].containsAll(nums)) {
        final alt = [
          for (var i = 0; i < passages.length; i++)
            if (pNums[i].containsAll(nums) && scores[i] >= 0.5) i
        ];
        if (alt.isEmpty) {
          out.rejected.add({'text': text, 'reason': 'cifra que no aparece en el guion'});
          continue;
        }
        best = alt.first;
      }
      String? badName;
      for (final name in properNames(text)) {
        final n = norm(name);
        if (allowedNames != null && allowedNames.contains(n)) continue;
        if (!pNorm.any((pn) => pn.contains(' $n ') || pn.contains(' $n'))) {
          badName = name;
          break;
        }
      }
      if (badName != null) {
        out.rejected.add({'text': text, 'reason': 'nombre no respaldado: $badName'});
        continue;
      }
      out.kept.add({
        'text': text,
        'passage': best,
        'support': (scores[best] * 100).round() / 100,
        'llm_cited': item['fragmento'],
      });
    }
    return out;
  }
}
