// Normalización de texto en español: minúsculas, sin tildes, tokens, raíces y números.
// Port of nevadia/text.py (pure Dart).

import 'spanish_stemmer.dart';

const Map<String, String> _accentMap = {
  'À': 'A', 'Á': 'A', 'Â': 'A', 'Ã': 'A', 'Ä': 'A', 'Å': 'A', 'Ā': 'A', 'Ă': 'A', 'Ą': 'A',
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a', 'ă': 'a', 'ą': 'a',
  'Ç': 'C', 'Ć': 'C', 'Č': 'C', 'ç': 'c', 'ć': 'c', 'č': 'c',
  'Ď': 'D', 'ď': 'd',
  'È': 'E', 'É': 'E', 'Ê': 'E', 'Ë': 'E', 'Ē': 'E', 'Ė': 'E', 'Ę': 'E', 'Ě': 'E',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ė': 'e', 'ę': 'e', 'ě': 'e',
  'Ğ': 'G', 'ğ': 'g',
  'Ì': 'I', 'Í': 'I', 'Î': 'I', 'Ï': 'I', 'Ī': 'I', 'Į': 'I', 'İ': 'I',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'į': 'i',
  'Ñ': 'N', 'Ń': 'N', 'Ň': 'N', 'ñ': 'n', 'ń': 'n', 'ň': 'n',
  'Ò': 'O', 'Ó': 'O', 'Ô': 'O', 'Õ': 'O', 'Ö': 'O', 'Ō': 'O', 'Ő': 'O',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ō': 'o', 'ő': 'o',
  'Ř': 'R', 'ř': 'r', 'Ś': 'S', 'Š': 'S', 'Ş': 'S', 'ś': 's', 'š': 's', 'ş': 's',
  'Ť': 'T', 'ť': 't',
  'Ù': 'U', 'Ú': 'U', 'Û': 'U', 'Ü': 'U', 'Ū': 'U', 'Ů': 'U', 'Ű': 'U',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ů': 'u', 'ű': 'u',
  'Ý': 'Y', 'Ÿ': 'Y', 'ý': 'y', 'ÿ': 'y',
  'Ź': 'Z', 'Ż': 'Z', 'Ž': 'Z', 'ź': 'z', 'ż': 'z', 'ž': 'z',
  // Compatibility decompositions (NFKD) that matter for tokens.
  '²': '2', '³': '3', '¹': '1', 'º': 'o', 'ª': 'a', '´': ' ', '\u00a0': ' ',
  'ﬁ': 'fi', 'ﬂ': 'fl', '…': '...',
};

/// Removes diacritics (NFKD + drop combining marks), like Python's strip_accents.
String stripAccents(String text) {
  final sb = StringBuffer();
  for (final r in text.runes) {
    if (r < 0x80) {
      sb.writeCharCode(r);
      continue;
    }
    if (r >= 0x300 && r <= 0x36F) continue; // combining marks
    final ch = String.fromCharCode(r);
    sb.write(_accentMap[ch] ?? ch);
  }
  return sb.toString();
}

final RegExp _nonAlnum = RegExp(r'[^a-z0-9]+');
final RegExp _ws = RegExp(r'\s+');

final Set<String> stopwords = '''a al algo algun alguna algunas alguno algunos ante antes aqui asi aun aunque bajo bien cada casi
    como con contra cual cuales cualquier cuando cuanto cuantos cuantas de del desde donde dos e el ella ellas ello ellos
    en entre era eran es esa esas ese eso esos esta estaba estan estar este esto estos fue fueron ha han
    hasta hay la las le les lo los mas me mi mis mucho muchos muy nada ni no nos nosotros o os otra otras
    otro otros para pero poco por porque que quien quienes se sea segun ser si sido sin sobre son su sus
    tal tambien tan tanto te ti tiene tienen todo todos tu tus un una unas uno unos usted ustedes y ya yo
    del lo las cuyo cuya donde mientras tras via cual hacia pues entonces'''
    .trim()
    .split(_ws)
    .toSet();

/// Palabras que aparecen en preguntas pero no aportan al tema buscado.
final Set<String> queryNoise = '''puedo puede pueden podemos podria debo debe debemos deberia quiero queria quisiera saber conocer
    explica explicame explicar dime decir cuentame contar favor gustaria hola nevadia pregunta preguntar
    informacion acerca tema cosa cosas ver hacer hace pasa ocurre sucede aca alli ahi oye bueno vale
    papel cumple cumplen funcion sirve sirven importancia rol tiene tienen existe existen exactamente'''
    .trim()
    .split(_ws)
    .toSet();

final Set<String> _stopAndNoise = {...stopwords, ...queryNoise};

const Map<String, String> _spelledNumbers = {
  'uno': '1', 'dos': '2', 'tres': '3', 'cuatro': '4', 'cinco': '5', 'seis': '6', 'siete': '7',
  'ocho': '8', 'nueve': '9', 'diez': '10', 'once': '11', 'doce': '12', 'quince': '15', 'veinte': '20',
  'treinta': '30', 'cuarenta': '40', 'cincuenta': '50', 'sesenta': '60', 'setenta': '70',
  'ochenta': '80', 'noventa': '90', 'cien': '100', 'ciento': '100', 'mil': '1000',
};

/// Minúsculas, sin tildes, solo letras/dígitos separados por espacio.
String norm(String text) {
  final t = stripAccents(text.toLowerCase()).replaceAll(_nonAlnum, ' ');
  return t.trim();
}

List<String> tokens(String text) {
  final n = norm(text);
  if (n.isEmpty) return <String>[];
  return n.split(' ');
}

final SpanishStemmer _stemmer = SpanishStemmer();
final Map<String, String> _stemCache = <String, String>{};

/// Snowball Spanish stem of an (already normalized) word.
String stem(String word) {
  final cached = _stemCache[word];
  if (cached != null) return cached;
  final s = _stemmer.stemWord(word);
  if (_stemCache.length > 50000) _stemCache.clear();
  _stemCache[word] = s;
  return s;
}

/// Stem using a precomputed vocabulary first (same results, faster).
String stemWithVocab(String word, Map<String, String>? vocab) {
  if (vocab != null) {
    final s = vocab[word];
    if (s != null) return s;
  }
  return stem(word);
}

final RegExp _allDigits = RegExp(r'^[0-9]+$');

bool isDigits(String t) => t.isNotEmpty && _allDigits.hasMatch(t);

List<String> contentTokens(String text, {bool query = false}) {
  final stop = query ? _stopAndNoise : stopwords;
  return [
    for (final t in tokens(text))
      if (!stop.contains(t) && t.length > 2 && !isDigits(t)) t
  ];
}

List<String> contentStems(String text, {bool query = false}) =>
    [for (final t in contentTokens(text, query: query)) stem(t)];

/// Texto indexable: todas las raíces (sin stopwords) separadas por espacio.
String stemsLine(String text) =>
    [for (final t in tokens(text)) if (!stopwords.contains(t)) stem(t)].join(' ');

final RegExp _numRe = RegExp(r'\d+(?:[.,]\d+)*');
final RegExp _dotComma = RegExp(r'[.,]');

String _lstripZeros(String n) {
  var i = 0;
  while (i < n.length && n[i] == '0') {
    i++;
  }
  return n.substring(i);
}

/// Números normalizados a su secuencia de dígitos ("62.142" == "62,142" == "62142").
Set<String> numbers(String text) {
  final found = <String>{
    for (final m in _numRe.allMatches(text)) m.group(0)!.replaceAll(_dotComma, '')
  };
  for (final tok in tokens(text)) {
    final v = _spelledNumbers[tok];
    if (v != null) found.add(v);
  }
  return {
    for (final n in found) _lstripZeros(n).isEmpty ? '0' : _lstripZeros(n)
  };
}

/// Raw digit sequences as used by the Guardián (`lstrip("0")` without the "0" fallback).
Set<String> rawNumbers(String text) => {
      for (final m in _numRe.allMatches(text))
        _lstripZeros(m.group(0)!.replaceAll(_dotComma, ''))
    };

final RegExp _sentSplit = RegExp('(?<=[.!?;])\\s+(?=[A-ZÁÉÍÓÚÑ¿¡“"(0-9●•])');
// Encabezados tipo glosario o ficha: "... montaña Meteorización: Desintegración" -> corta antes de "Meteorización:"
final RegExp _headSplit = RegExp(
    '(?<=[a-záéíóúñ)”"])\\s+(?=(?:[A-ZÁÉÍÓÚÑ][a-záéíóúñ]+)(?:\\s[a-záéíóúñ]+){0,2}:\\s)');
final RegExp _bullets = RegExp('\\s*[●•]\u200b?\\s*');

List<String> sentences(String text) {
  text = text.replaceAll(_bullets, ' ');
  final parts = <String>[];
  for (final p in text.split(_sentSplit)) {
    for (final x in p.split(_headSplit)) {
      parts.add(pyStrip(x));
    }
  }
  return [for (final p in parts) if (p.length > 2) p];
}

final RegExp _complete = RegExp('[.!?»”")]\\s*\$');

bool isComplete(String sentence) => _complete.hasMatch(sentence);

String cleanSpaces(String text) => text.replaceAll(_ws, ' ').trim();

// ------------------------------------------------------------ Python helpers

/// Python `str.strip()` (whitespace).
String pyStrip(String s) => s.trim();

/// Python `len(s.split())`.
int wordCount(String s) {
  final t = s.trim();
  if (t.isEmpty) return 0;
  return t.split(_ws).length;
}

/// Python `s.split()`.
List<String> pySplit(String s) {
  final t = s.trim();
  if (t.isEmpty) return <String>[];
  return t.split(_ws);
}

/// Python `s[:1].islower()`.
bool startsLower(String s) {
  if (s.isEmpty) return false;
  final c = String.fromCharCode(s.runes.first);
  return c != c.toUpperCase() && c == c.toLowerCase();
}

/// Python `s[:1].upper() + s[1:]`.
String capitalizeFirst(String s) {
  if (s.isEmpty) return s;
  return s[0].toUpperCase() + s.substring(1);
}

/// Set of stems of every token (Python `{stem(t) for t in tokens(s)}`).
Set<String> stemSet(String s) => {for (final t in tokens(s)) stem(t)};
