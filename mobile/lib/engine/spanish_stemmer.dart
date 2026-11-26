// Port of the Snowball Spanish stemmer (snowballstemmer 3.1.1, generated from spanish.sbl).
// Mechanical translation of spanish_stemmer.py + among.py + basestemmer.py.
// Pure Dart: no Flutter imports.

class _Among {
  final String s;
  final int substringI;
  final int result;
  const _Among(this.s, this.substringI, this.result);
}

/// Snowball Spanish stemmer. Not thread-safe; create one per isolate.
class SpanishStemmer {
  String _current = '';
  int _cursor = 0;
  int _limit = 0;
  int _limitBackward = 0;
  int _bra = 0;
  int _ket = 0;
  int _iP2 = 0;
  int _iP1 = 0;
  int _iPV = 0;

  static const Set<int> _gV = {97, 101, 105, 111, 117, 225, 233, 237, 243, 250, 252};

  String stemWord(String word) {
    _setCurrent(word);
    _stem();
    return _current;
  }

  // ------------------------------------------------------------ base stemmer
  void _setCurrent(String value) {
    _current = value;
    _cursor = 0;
    _limit = value.length;
    _limitBackward = 0;
    _bra = _cursor;
    _ket = _limit;
  }

  bool _inGrouping(Set<int> s) {
    if (_cursor >= _limit) return false;
    if (!s.contains(_current.codeUnitAt(_cursor))) return false;
    _cursor += 1;
    return true;
  }

  bool _goInGrouping(Set<int> s) {
    while (_cursor < _limit) {
      if (!s.contains(_current.codeUnitAt(_cursor))) return true;
      _cursor += 1;
    }
    return false;
  }

  bool _outGrouping(Set<int> s) {
    if (_cursor >= _limit) return false;
    if (!s.contains(_current.codeUnitAt(_cursor))) {
      _cursor += 1;
      return true;
    }
    return false;
  }

  bool _goOutGrouping(Set<int> s) {
    while (_cursor < _limit) {
      if (s.contains(_current.codeUnitAt(_cursor))) return true;
      _cursor += 1;
    }
    return false;
  }

  bool _eqSB(String s) {
    // current.endswith(s, limit_backward, cursor)
    final start = _cursor - s.length;
    if (start < _limitBackward) return false;
    if (_current.substring(start, _cursor) != s) return false;
    _cursor -= s.length;
    return true;
  }

  int _findAmong(List<_Among> v) {
    var i = 0;
    var j = v.length;
    final c = _cursor;
    final l = _limit;
    var commonI = 0;
    var commonJ = 0;
    var firstKeyInspected = false;
    while (true) {
      final k = i + ((j - i) >> 1);
      var diff = 0;
      var common = commonI < commonJ ? commonI : commonJ;
      final w = v[k];
      for (var i2 = common; i2 < w.s.length; i2++) {
        if (c + common == l) {
          diff = -1;
          break;
        }
        diff = _current.codeUnitAt(c + common) - w.s.codeUnitAt(i2);
        if (diff != 0) break;
        common += 1;
      }
      if (diff < 0) {
        j = k;
        commonJ = common;
      } else {
        i = k;
        commonI = common;
      }
      if (j - i <= 1) {
        if (i > 0) break;
        if (j == i) break;
        if (firstKeyInspected) break;
        firstKeyInspected = true;
      }
    }
    while (true) {
      final w = v[i];
      if (commonI >= w.s.length) {
        _cursor = c + w.s.length;
        return w.result;
      }
      i = w.substringI;
      if (i < 0) return 0;
    }
  }

  int _findAmongB(List<_Among> v) {
    var i = 0;
    var j = v.length;
    final c = _cursor;
    final lb = _limitBackward;
    var commonI = 0;
    var commonJ = 0;
    var firstKeyInspected = false;
    while (true) {
      final k = i + ((j - i) >> 1);
      var diff = 0;
      var common = commonI < commonJ ? commonI : commonJ;
      final w = v[k];
      for (var i2 = w.s.length - 1 - common; i2 >= 0; i2--) {
        if (c - common == lb) {
          diff = -1;
          break;
        }
        diff = _current.codeUnitAt(c - 1 - common) - w.s.codeUnitAt(i2);
        if (diff != 0) break;
        common += 1;
      }
      if (diff < 0) {
        j = k;
        commonJ = common;
      } else {
        i = k;
        commonI = common;
      }
      if (j - i <= 1) {
        if (i > 0) break;
        if (j == i) break;
        if (firstKeyInspected) break;
        firstKeyInspected = true;
      }
    }
    while (true) {
      final w = v[i];
      if (commonI >= w.s.length) {
        _cursor = c - w.s.length;
        return w.result;
      }
      i = w.substringI;
      if (i < 0) return 0;
    }
  }

  int _replaceS(int cBra, int cKet, String s) {
    final adjustment = s.length - (cKet - cBra);
    _current = _current.substring(0, cBra) + s + _current.substring(cKet);
    _limit += adjustment;
    if (_cursor >= cKet) {
      _cursor += adjustment;
    } else if (_cursor > cBra) {
      _cursor = cBra;
    }
    return adjustment;
  }

  void _sliceFrom(String s) {
    _replaceS(_bra, _ket, s);
    _ket = _bra + s.length;
  }

  void _sliceDel() => _sliceFrom('');

  bool _prevCharIs(String ch) =>
      !(_cursor <= _limitBackward || _current[_cursor - 1] != ch);

  // --------------------------------------------------------------- routines
  void _markRegions() {
    _iPV = _limit;
    _iP1 = _limit;
    _iP2 = _limit;
    final v1 = _cursor;
    lab0:
    {
      labOuter:
      {
        final v2 = _cursor;
        lab1:
        {
          if (!_inGrouping(_gV)) break lab1;
          labInner:
          {
            final v3 = _cursor;
            lab2:
            {
              if (!_outGrouping(_gV)) break lab2;
              if (!_goOutGrouping(_gV)) break lab2;
              _cursor += 1;
              break labInner;
            }
            _cursor = v3;
            if (!_inGrouping(_gV)) break lab1;
            if (!_goInGrouping(_gV)) break lab1;
            _cursor += 1;
          }
          break labOuter;
        }
        _cursor = v2;
        if (!_outGrouping(_gV)) break lab0;
        labInner2:
        {
          final v4 = _cursor;
          lab1b:
          {
            if (!_outGrouping(_gV)) break lab1b;
            if (!_goOutGrouping(_gV)) break lab1b;
            _cursor += 1;
            break labInner2;
          }
          _cursor = v4;
          if (!_inGrouping(_gV)) break lab0;
          if (_cursor >= _limit) break lab0;
          _cursor += 1;
        }
      }
      _iPV = _cursor;
    }
    _cursor = v1;
    final v5 = _cursor;
    lab0b:
    {
      if (!_goOutGrouping(_gV)) break lab0b;
      _cursor += 1;
      if (!_goInGrouping(_gV)) break lab0b;
      _cursor += 1;
      _iP1 = _cursor;
      if (!_goOutGrouping(_gV)) break lab0b;
      _cursor += 1;
      if (!_goInGrouping(_gV)) break lab0b;
      _cursor += 1;
      _iP2 = _cursor;
    }
    _cursor = v5;
  }

  void _postlude() {
    while (true) {
      final v1 = _cursor;
      var ok = true;
      _bra = _cursor;
      final amongVar = _findAmong(_a0);
      _ket = _cursor;
      switch (amongVar) {
        case 1:
          _sliceFrom('a');
          break;
        case 2:
          _sliceFrom('e');
          break;
        case 3:
          _sliceFrom('i');
          break;
        case 4:
          _sliceFrom('o');
          break;
        case 5:
          _sliceFrom('u');
          break;
        default:
          if (_cursor >= _limit) {
            ok = false;
          } else {
            _cursor += 1;
          }
      }
      if (ok) continue;
      _cursor = v1;
      break;
    }
  }

  bool _rRV() => _iPV <= _cursor;

  bool _rR2() => _iP2 <= _cursor;

  bool _attachedPronoun() {
    _ket = _cursor;
    if (_findAmongB(_a1) == 0) return false;
    _bra = _cursor;
    final amongVar = _findAmongB(_a2);
    if (amongVar == 0) return false;
    if (!_rRV()) return false;
    switch (amongVar) {
      case 1:
        _bra = _cursor;
        _sliceFrom('iendo');
        break;
      case 2:
        _bra = _cursor;
        _sliceFrom('ando');
        break;
      case 3:
        _bra = _cursor;
        _sliceFrom('ar');
        break;
      case 4:
        _bra = _cursor;
        _sliceFrom('er');
        break;
      case 5:
        _bra = _cursor;
        _sliceFrom('ir');
        break;
      case 6:
        _sliceDel();
        break;
      default:
        if (!_prevCharIs('u')) return false;
        _cursor -= 1;
        _sliceDel();
    }
    return true;
  }

  bool _standardSuffix() {
    _ket = _cursor;
    var amongVar = _findAmongB(_a6);
    if (amongVar == 0) return false;
    _bra = _cursor;
    switch (amongVar) {
      case 1:
        if (!_rR2()) return false;
        _sliceDel();
        break;
      case 2:
        if (!_rR2()) return false;
        _sliceDel();
        final v1 = _limit - _cursor;
        lab0:
        {
          _ket = _cursor;
          if (!_eqSB('ic')) {
            _cursor = _limit - v1;
            break lab0;
          }
          _bra = _cursor;
          if (!_rR2()) {
            _cursor = _limit - v1;
            break lab0;
          }
          _sliceDel();
        }
        break;
      case 3:
        if (!_rR2()) return false;
        _sliceFrom('log');
        break;
      case 4:
        if (!_rR2()) return false;
        _sliceFrom('u');
        break;
      case 5:
        if (!_rR2()) return false;
        _sliceFrom('ente');
        break;
      case 6:
        if (_iP1 > _cursor) return false;
        _sliceDel();
        final v2 = _limit - _cursor;
        lab0:
        {
          _ket = _cursor;
          amongVar = _findAmongB(_a3);
          if (amongVar == 0) {
            _cursor = _limit - v2;
            break lab0;
          }
          _bra = _cursor;
          if (!_rR2()) {
            _cursor = _limit - v2;
            break lab0;
          }
          _sliceDel();
          if (amongVar == 1) {
            _ket = _cursor;
            if (!_eqSB('at')) {
              _cursor = _limit - v2;
              break lab0;
            }
            _bra = _cursor;
            if (!_rR2()) {
              _cursor = _limit - v2;
              break lab0;
            }
            _sliceDel();
          }
        }
        break;
      case 7:
        if (!_rR2()) return false;
        _sliceDel();
        final v3 = _limit - _cursor;
        lab0:
        {
          _ket = _cursor;
          if (_findAmongB(_a4) == 0) {
            _cursor = _limit - v3;
            break lab0;
          }
          _bra = _cursor;
          if (!_rR2()) {
            _cursor = _limit - v3;
            break lab0;
          }
          _sliceDel();
        }
        break;
      case 8:
        if (!_rR2()) return false;
        _sliceDel();
        final v4 = _limit - _cursor;
        lab0:
        {
          _ket = _cursor;
          if (_findAmongB(_a5) == 0) {
            _cursor = _limit - v4;
            break lab0;
          }
          _bra = _cursor;
          if (!_rR2()) {
            _cursor = _limit - v4;
            break lab0;
          }
          _sliceDel();
        }
        break;
      default:
        if (!_rR2()) return false;
        _sliceDel();
        final v5 = _limit - _cursor;
        lab0:
        {
          _ket = _cursor;
          if (!_eqSB('at')) {
            _cursor = _limit - v5;
            break lab0;
          }
          _bra = _cursor;
          if (!_rR2()) {
            _cursor = _limit - v5;
            break lab0;
          }
          _sliceDel();
        }
    }
    return true;
  }

  bool _yVerbSuffix() {
    if (_cursor < _iPV) return false;
    final v2 = _limitBackward;
    _limitBackward = _iPV;
    _ket = _cursor;
    if (_findAmongB(_a7) == 0) {
      _limitBackward = v2;
      return false;
    }
    _bra = _cursor;
    _limitBackward = v2;
    if (!_prevCharIs('u')) return false;
    _cursor -= 1;
    _sliceDel();
    return true;
  }

  bool _verbSuffix() {
    if (_cursor < _iPV) return false;
    final v2 = _limitBackward;
    _limitBackward = _iPV;
    _ket = _cursor;
    final amongVar = _findAmongB(_a8);
    if (amongVar == 0) {
      _limitBackward = v2;
      return false;
    }
    _bra = _cursor;
    _limitBackward = v2;
    if (amongVar == 1) {
      final v3 = _limit - _cursor;
      lab0:
      {
        if (!_prevCharIs('u')) {
          _cursor = _limit - v3;
          break lab0;
        }
        _cursor -= 1;
        final v4 = _limit - _cursor;
        if (!_prevCharIs('g')) {
          _cursor = _limit - v3;
          break lab0;
        }
        _cursor -= 1;
        _cursor = _limit - v4;
      }
      _bra = _cursor;
      _sliceDel();
    } else {
      _sliceDel();
    }
    return true;
  }

  bool _residualSuffix() {
    _ket = _cursor;
    final amongVar = _findAmongB(_a9);
    if (amongVar == 0) return false;
    _bra = _cursor;
    if (amongVar == 1) {
      if (!_rRV()) return false;
      _sliceDel();
    } else {
      if (!_rRV()) return false;
      _sliceDel();
      final v1 = _limit - _cursor;
      lab0:
      {
        _ket = _cursor;
        if (!_prevCharIs('u')) {
          _cursor = _limit - v1;
          break lab0;
        }
        _cursor -= 1;
        _bra = _cursor;
        final v2 = _limit - _cursor;
        if (!_prevCharIs('g')) {
          _cursor = _limit - v1;
          break lab0;
        }
        _cursor -= 1;
        _cursor = _limit - v2;
        if (!_rRV()) {
          _cursor = _limit - v1;
          break lab0;
        }
        _sliceDel();
      }
    }
    return true;
  }

  void _stem() {
    _markRegions();
    _limitBackward = _cursor;
    _cursor = _limit;
    final v1 = _limit - _cursor;
    _attachedPronoun();
    _cursor = _limit - v1;
    final v2 = _limit - _cursor;
    final v3 = _limit - _cursor;
    if (!_standardSuffix()) {
      _cursor = _limit - v3;
      if (!_yVerbSuffix()) {
        _cursor = _limit - v3;
        _verbSuffix();
      }
    }
    _cursor = _limit - v2;
    final v4 = _limit - _cursor;
    _residualSuffix();
    _cursor = _limit - v4;
    _cursor = _limitBackward;
    final v5 = _cursor;
    _postlude();
    _cursor = v5;
  }

  // ------------------------------------------------------------------ tables
  static const List<_Among> _a0 = [
    _Among('', -1, 6),
    _Among('á', 0, 1),
    _Among('é', 0, 2),
    _Among('í', 0, 3),
    _Among('ó', 0, 4),
    _Among('ú', 0, 5),
  ];

  static const List<_Among> _a1 = [
    _Among('la', -1, -1),
    _Among('sela', 0, -1),
    _Among('le', -1, -1),
    _Among('me', -1, -1),
    _Among('se', -1, -1),
    _Among('lo', -1, -1),
    _Among('selo', 5, -1),
    _Among('las', -1, -1),
    _Among('selas', 7, -1),
    _Among('les', -1, -1),
    _Among('los', -1, -1),
    _Among('selos', 10, -1),
    _Among('nos', -1, -1),
  ];

  static const List<_Among> _a2 = [
    _Among('ando', -1, 6),
    _Among('iendo', -1, 6),
    _Among('yendo', -1, 7),
    _Among('ándo', -1, 2),
    _Among('iéndo', -1, 1),
    _Among('ar', -1, 6),
    _Among('er', -1, 6),
    _Among('ir', -1, 6),
    _Among('ár', -1, 3),
    _Among('ér', -1, 4),
    _Among('ír', -1, 5),
  ];

  static const List<_Among> _a3 = [
    _Among('ic', -1, -1),
    _Among('ad', -1, -1),
    _Among('os', -1, -1),
    _Among('iv', -1, 1),
  ];

  static const List<_Among> _a4 = [
    _Among('able', -1, 1),
    _Among('ible', -1, 1),
    _Among('ante', -1, 1),
  ];

  static const List<_Among> _a5 = [
    _Among('ic', -1, 1),
    _Among('abil', -1, 1),
    _Among('iv', -1, 1),
  ];

  static const List<_Among> _a6 = [
    _Among('ica', -1, 1),
    _Among('ancia', -1, 2),
    _Among('encia', -1, 5),
    _Among('adora', -1, 2),
    _Among('osa', -1, 1),
    _Among('ista', -1, 1),
    _Among('iva', -1, 9),
    _Among('anza', -1, 1),
    _Among('logía', -1, 3),
    _Among('idad', -1, 8),
    _Among('able', -1, 1),
    _Among('ible', -1, 1),
    _Among('ante', -1, 2),
    _Among('mente', -1, 7),
    _Among('amente', 13, 6),
    _Among('acion', -1, 2),
    _Among('ucion', -1, 4),
    _Among('ación', -1, 2),
    _Among('ución', -1, 4),
    _Among('ico', -1, 1),
    _Among('ismo', -1, 1),
    _Among('oso', -1, 1),
    _Among('amiento', -1, 1),
    _Among('imiento', -1, 1),
    _Among('ivo', -1, 9),
    _Among('ador', -1, 2),
    _Among('icas', -1, 1),
    _Among('ancias', -1, 2),
    _Among('encias', -1, 5),
    _Among('adoras', -1, 2),
    _Among('osas', -1, 1),
    _Among('istas', -1, 1),
    _Among('ivas', -1, 9),
    _Among('anzas', -1, 1),
    _Among('logías', -1, 3),
    _Among('idades', -1, 8),
    _Among('ables', -1, 1),
    _Among('ibles', -1, 1),
    _Among('aciones', -1, 2),
    _Among('uciones', -1, 4),
    _Among('adores', -1, 2),
    _Among('antes', -1, 2),
    _Among('icos', -1, 1),
    _Among('ismos', -1, 1),
    _Among('osos', -1, 1),
    _Among('amientos', -1, 1),
    _Among('imientos', -1, 1),
    _Among('ivos', -1, 9),
  ];

  static const List<_Among> _a7 = [
    _Among('ya', -1, 1),
    _Among('ye', -1, 1),
    _Among('yan', -1, 1),
    _Among('yen', -1, 1),
    _Among('yeron', -1, 1),
    _Among('yendo', -1, 1),
    _Among('yo', -1, 1),
    _Among('yas', -1, 1),
    _Among('yes', -1, 1),
    _Among('yais', -1, 1),
    _Among('yamos', -1, 1),
    _Among('yó', -1, 1),
  ];

  static const List<_Among> _a8 = [
    _Among('aba', -1, 2),
    _Among('ada', -1, 2),
    _Among('ida', -1, 2),
    _Among('ara', -1, 2),
    _Among('iera', -1, 2),
    _Among('ía', -1, 2),
    _Among('aría', 5, 2),
    _Among('ería', 5, 2),
    _Among('iría', 5, 2),
    _Among('ad', -1, 2),
    _Among('ed', -1, 2),
    _Among('id', -1, 2),
    _Among('ase', -1, 2),
    _Among('iese', -1, 2),
    _Among('aste', -1, 2),
    _Among('iste', -1, 2),
    _Among('an', -1, 2),
    _Among('aban', 16, 2),
    _Among('aran', 16, 2),
    _Among('ieran', 16, 2),
    _Among('ían', 16, 2),
    _Among('arían', 20, 2),
    _Among('erían', 20, 2),
    _Among('irían', 20, 2),
    _Among('en', -1, 1),
    _Among('asen', 24, 2),
    _Among('iesen', 24, 2),
    _Among('aron', -1, 2),
    _Among('ieron', -1, 2),
    _Among('arán', -1, 2),
    _Among('erán', -1, 2),
    _Among('irán', -1, 2),
    _Among('ado', -1, 2),
    _Among('ido', -1, 2),
    _Among('ando', -1, 2),
    _Among('iendo', -1, 2),
    _Among('ar', -1, 2),
    _Among('er', -1, 2),
    _Among('ir', -1, 2),
    _Among('as', -1, 2),
    _Among('abas', 39, 2),
    _Among('adas', 39, 2),
    _Among('idas', 39, 2),
    _Among('aras', 39, 2),
    _Among('ieras', 39, 2),
    _Among('ías', 39, 2),
    _Among('arías', 45, 2),
    _Among('erías', 45, 2),
    _Among('irías', 45, 2),
    _Among('es', -1, 1),
    _Among('ases', 49, 2),
    _Among('ieses', 49, 2),
    _Among('abais', -1, 2),
    _Among('arais', -1, 2),
    _Among('ierais', -1, 2),
    _Among('íais', -1, 2),
    _Among('aríais', 55, 2),
    _Among('eríais', 55, 2),
    _Among('iríais', 55, 2),
    _Among('aseis', -1, 2),
    _Among('ieseis', -1, 2),
    _Among('asteis', -1, 2),
    _Among('isteis', -1, 2),
    _Among('áis', -1, 2),
    _Among('éis', -1, 1),
    _Among('aréis', 64, 2),
    _Among('eréis', 64, 2),
    _Among('iréis', 64, 2),
    _Among('ados', -1, 2),
    _Among('idos', -1, 2),
    _Among('amos', -1, 2),
    _Among('ábamos', 70, 2),
    _Among('áramos', 70, 2),
    _Among('iéramos', 70, 2),
    _Among('íamos', 70, 2),
    _Among('aríamos', 74, 2),
    _Among('eríamos', 74, 2),
    _Among('iríamos', 74, 2),
    _Among('emos', -1, 1),
    _Among('aremos', 78, 2),
    _Among('eremos', 78, 2),
    _Among('iremos', 78, 2),
    _Among('ásemos', 78, 2),
    _Among('iésemos', 78, 2),
    _Among('imos', -1, 2),
    _Among('arás', -1, 2),
    _Among('erás', -1, 2),
    _Among('irás', -1, 2),
    _Among('ís', -1, 2),
    _Among('ará', -1, 2),
    _Among('erá', -1, 2),
    _Among('irá', -1, 2),
    _Among('aré', -1, 2),
    _Among('eré', -1, 2),
    _Among('iré', -1, 2),
    _Among('ió', -1, 2),
  ];

  static const List<_Among> _a9 = [
    _Among('a', -1, 1),
    _Among('e', -1, 2),
    _Among('o', -1, 1),
    _Among('os', -1, 1),
    _Among('á', -1, 1),
    _Among('é', -1, 2),
    _Among('í', -1, 1),
    _Among('ó', -1, 1),
  ];
}
