"""NevadIA Knowledge: búsqueda BM25 (SQLite FTS5) + cobertura ponderada por IDF + grafo curado.

La cobertura mide qué parte de la pregunta (ponderada por lo informativa que es cada
palabra) aparece en el fragmento. El Guardián la usa para decidir si hay evidencia
suficiente o si debe abstenerse.
"""
from __future__ import annotations

import difflib
import json
import math
import re
import threading
from collections import Counter, defaultdict
from dataclasses import dataclass, field

import pymupdf

from . import config, db
from .text import content_tokens, is_complete, norm, sentences, stem, strip_accents, tokens

# Incisos con datos que cambian (nivel de alerta): se omiten con «[…]» en citas y evidencia.
REDACT = re.compile(r"\s*\(\s*actualmente en nivel de estado de alerta [^)]*\)", re.IGNORECASE)
UNKNOWN_WEIGHT = 3.0  # palabra ausente del corpus: pesa como un término informativo medio
SECTION_ADJUST = {"Estructura de estaciones (zona norte)": -0.25, "Nodos del diagrama": -0.3}
DEFINITION_Q = re.compile(r"^(que|quien|quienes) (es|son|significa) ")
KIND_ADJUST = {"intro": -0.45, "glosario": 0.05, "salud": -0.2, "cultural": 0.0, "cientifico": 0.0, "ficha": 0.15}
EXCLUDED_KINDS = {"referencias"}


def _merge_line_rects(rects: list) -> list:
    """Une los rectángulos de palabras de una misma línea en uno solo (resaltado continuo)."""
    out: list = []
    for r in sorted(rects, key=lambda r: (round(r[1]), r[0])):
        if out:
            last = out[-1]
            same_line = abs(r[1] - last[1]) < 3 and abs(r[3] - last[3]) < 3
            if same_line and r[0] - last[2] < 14:
                last[2] = max(last[2], r[2])
                continue
        out.append(list(r))
    return [[round(v, 1) for v in r] for r in out]


@dataclass
class TermGroup:
    token: str            # palabra original de la pregunta
    corrected: str        # tras corrección ortográfica (si aplica)
    stems: list[str]      # raíz + sinónimos
    weight: float
    known: bool
    generic: bool


@dataclass
class QueryAnalysis:
    question: str
    groups: list[TermGroup]
    stations: list[str]
    unknown: list[str]
    corrections: dict

    @property
    def total_weight(self) -> float:
        return sum(g.weight for g in self.groups)

    @property
    def informative(self) -> list[TermGroup]:
        return [g for g in self.groups if not g.generic]


@dataclass
class Hit:
    id: int
    doc_id: str
    page: int | None
    station: str | None
    section: str
    kind: str
    time_sensitive: bool
    text: str
    rects: list
    card_id: str | None
    bm25: float = 0.0
    coverage: float = 0.0
    matched_weight: float = 0.0
    score: float = 0.0
    matched: list = field(default_factory=list)
    stem_set: set = field(default_factory=set)


class KnowledgeBase:
    def __init__(self, db_path=None):
        self.conn = db.connect(db_path or config.DB_PATH)
        self._lock = threading.RLock()
        syn = config.load_curated("synonyms.json")
        self.expand_map: dict = syn["expand"]
        self.generic = set(syn["generic_terms"])
        self.stations = config.load_curated("stations.json")["stations"]
        self.station_by_id = {s["id"]: s for s in self.stations}
        aliases = []
        for s in self.stations:
            for a in s["aliases"] + [s["name"]] + ([s["alt_name"]] if s.get("alt_name") else []):
                aliases.append((norm(a), s["id"]))
        self.station_aliases = sorted(set(aliases), key=lambda x: -len(x[0]))
        self.graph = config.load_curated("graph.json")
        self._pdfs: dict = {}
        self.refresh()

    # ------------------------------------------------------------------ estado
    def refresh(self) -> None:
        with self._lock:
            rows = self.conn.execute("SELECT stems, plain FROM chunks").fetchall()
            self.N = max(len(rows), 1)
            self.df = Counter()
            self.vocab = Counter()
            for r in rows:
                self.df.update(set((r["stems"] or "").split()))
                self.vocab.update((r["plain"] or "").split())
            self._vocab_index = defaultdict(list)
            for w in self.vocab:
                if len(w) >= 4:
                    self._vocab_index[w[0]].append(w)
            self.docs = {r["id"]: dict(r) for r in self.conn.execute("SELECT * FROM documents")}
            self.kb_version = int(db.get_meta(self.conn, "kb_version", "1"))

    def idf(self, s: str) -> float:
        n = self.df.get(s, 0)
        return math.log(1 + (self.N - n + 0.5) / (n + 0.5))

    # --------------------------------------------------------------- consulta
    def _correct(self, tok: str) -> str | None:
        """Corrige errores de digitación solo en palabras largas y muy parecidas (evita 'comen' -> 'comenzo')."""
        if len(tok) < 6:
            return None
        cands = [w for w in self._vocab_index.get(tok[0], []) if abs(len(w) - len(tok)) <= 1]
        best = difflib.get_close_matches(tok, cands, n=1, cutoff=0.86)
        return best[0] if best else None

    def detect_stations(self, question: str) -> list[str]:
        q = " " + norm(question) + " "
        found = []
        for alias, sid in self.station_aliases:
            if f" {alias} " in q and sid not in found:
                found.append(sid)
        return found

    def analyze(self, question: str) -> QueryAnalysis:
        q_norm = " " + norm(question) + " "
        station_tokens = set()
        stations = []
        for alias, sid in self.station_aliases:
            if f" {alias} " in q_norm:
                if sid not in stations:
                    stations.append(sid)
                station_tokens.update(alias.split())
        groups, unknown, corrections = [], [], {}
        seen = set()
        for tok in content_tokens(question, query=True):
            if tok in station_tokens or tok in seen:
                continue
            seen.add(tok)
            corrected = tok
            if tok not in self.vocab and len(tok) >= 5 and not tok.isdigit():
                fix = self._correct(tok)
                if fix:
                    corrected = fix
                    corrections[tok] = fix
            words = [corrected] + self.expand_map.get(corrected, []) + self.expand_map.get(tok, [])
            stems = []
            for w in words:
                for t in tokens(w):
                    s = stem(t)
                    if s not in stems:
                        stems.append(s)
            known_stems = [s for s in stems if self.df.get(s, 0) > 0]
            known = bool(known_stems)
            base = stem(corrected)
            if self.df.get(base, 0) > 0:
                weight = self.idf(base)
            elif known:
                weight = max(self.idf(s) for s in known_stems)
            else:
                weight = UNKNOWN_WEIGHT
                unknown.append(tok)
            generic = tok in self.generic or corrected in self.generic
            if generic:
                weight *= 0.05
            groups.append(TermGroup(tok, corrected, stems, weight, known, generic))
        if not groups and station_tokens:
            for tok in sorted(station_tokens):
                if tok in {"valle", "de", "las", "sector"}:
                    continue
                s = stem(tok)
                groups.append(TermGroup(tok, tok, [s], self.idf(s), self.df.get(s, 0) > 0, False))
        return QueryAnalysis(question, groups, stations, unknown, corrections)

    def _row_to_hit(self, r) -> Hit:
        return Hit(
            id=r["id"], doc_id=r["doc_id"], page=r["page"], station=r["station"], section=r["section"] or "",
            kind=r["kind"] or "cientifico", time_sensitive=bool(r["time_sensitive"]), text=r["text"],
            rects=json.loads(r["rects"] or "[]"), card_id=r["card_id"], stem_set=set((r["stems"] or "").split()),
        )

    def score_hit(self, qa: QueryAnalysis, h: Hit) -> None:
        total = qa.total_weight or 1.0
        matched, mw = [], 0.0
        for g in qa.groups:
            if any(s in h.stem_set for s in g.stems):
                matched.append(g.token)
                mw += g.weight
        h.matched, h.matched_weight = matched, mw
        h.coverage = mw / total

    def search(self, qa: QueryAnalysis, station: str | None = None, k: int = 8,
               include_kinds: set | None = None) -> list[Hit]:
        stems = []
        for g in qa.groups:
            for s in g.stems:
                if self.df.get(s, 0) > 0 and s not in stems and re.fullmatch(r"[a-z0-9]+", s):
                    stems.append(s)
        if not stems:
            return []
        match = "stems : (" + " OR ".join(stems) + ")"
        with self._lock:
            rows = self.conn.execute(
                "SELECT c.*, bm25(chunks_fts, 1.0, 0.0) AS bm FROM chunks_fts "
                "JOIN chunks c ON c.id = chunks_fts.rowid WHERE chunks_fts MATCH ? ORDER BY bm LIMIT 60",
                (match,),
            ).fetchall()
        hits = []
        target_stations = set(qa.stations) or ({station} if station else set())
        for r in rows:
            h = self._row_to_hit(r)
            if h.kind in EXCLUDED_KINDS:
                continue
            if include_kinds is not None and h.kind not in include_kinds:
                continue
            h.bm25 = -float(r["bm"])
            self.score_hit(qa, h)
            hits.append(h)
        if not hits:
            return []
        top_bm = max(h.bm25 for h in hits) or 1.0
        definitional = bool(DEFINITION_Q.match(norm(qa.question)))
        def_terms = [g.corrected for g in qa.groups if not g.generic] if definitional else []
        for h in hits:
            boost = 0.0
            if target_stations:
                if h.station in target_stations:
                    boost = 0.35
                elif h.station is not None:
                    boost = -0.15
            if definitional and h.kind == "glosario":
                boost += 0.35
            if def_terms and self._defines(h.text, def_terms):
                boost += 0.45
            if qa.stations and any(f" {a} " in f" {norm(h.text)} " for a, sid in self.station_aliases if sid in qa.stations):
                boost += 0.2
            h.score = (1.6 * h.coverage + 0.6 * (h.bm25 / top_bm) + boost + KIND_ADJUST.get(h.kind, 0.0)
                       + SECTION_ADJUST.get(h.section, 0.0))
        hits.sort(key=lambda h: -h.score)
        return hits[:k]

    @staticmethod
    def _defines(text: str, terms: list[str]) -> bool:
        """¿El fragmento define el término? ("Páramo: ...", "el páramo es ...", "páramo propiamente dicho: Es ...")."""
        low = strip_accents(text.lower())
        for t in terms:
            stem_t = re.escape(t[:-1] if len(t) > 4 else t)
            if re.search(rf"\b{stem_t}\w*(\s+\w+){{0,2}}\s*:\s", low) or \
               re.search(rf"\b{stem_t}\w*(\s+\w+){{0,2}}\s+(es|son|se define|funciona como|actua como)\s", low):
                return True
        return False

    # ------------------------------------------------------------- evidencia
    def neighbors(self, h: Hit) -> tuple[str, str]:
        """Texto previo/siguiente en la misma página, para completar oraciones cortadas."""
        if h.card_id or h.page is None:
            return "", ""
        with self._lock:
            prev = self.conn.execute("SELECT text FROM chunks WHERE id=? AND doc_id=? AND page=? AND section=?",
                                     (h.id - 1, h.doc_id, h.page, h.section)).fetchone()
            nxt = self.conn.execute("SELECT text FROM chunks WHERE id=? AND doc_id=? AND page=? AND section=?",
                                    (h.id + 1, h.doc_id, h.page, h.section)).fetchone()
        return (prev["text"] if prev else ""), (nxt["text"] if nxt else "")

    def full_text(self, h: Hit) -> str:
        """Fragmento con su oración inicial y final completas (sin salir de la página)."""
        text = h.text
        prev, nxt = self.neighbors(h)
        if prev and text[:1].islower():
            tail = re.split(r"(?<=[.!?])\s+", prev)[-1]
            text = tail + " " + text
        if nxt and not re.search(r"[.!?»”\"]\s*$", text):
            head = re.split(r"(?<=[.!?])\s+", nxt)[0]
            if len(head.split()) < 60 and not re.fullmatch(r"\d+\.?", head.strip()):
                text = text + " " + head
        return text

    def best_sentences(self, qa: QueryAnalysis, text: str, max_sentences: int = 2, max_words: int = 70,
                       prefer: re.Pattern | None = None, exclude: re.Pattern | None = None) -> list[str]:
        """Oraciones del pasaje que mejor responden la pregunta (texto literal, en su orden original)."""
        text = REDACT.sub(" […]", text)
        sents = [s for s in sentences(text) if not (exclude and exclude.search(norm(s)))]
        if not sents:
            return []
        station_names = [a for a, sid in self.station_aliases if sid in qa.stations]
        scored = []
        for i, s in enumerate(sents):
            st = {stem(t) for t in tokens(s)}
            w = sum(g.weight for g in qa.groups if any(x in st for x in g.stems))
            ns = f" {norm(s)} "
            if station_names and any(f" {a} " in ns for a in station_names):
                w += 1.0
            if prefer is not None and prefer.search(ns):
                w += 2.0
            if not is_complete(s):
                w *= 0.6
            if s[:1].islower():
                w *= 0.6
            if len(s.split()) > 75:
                w *= 0.7
            scored.append((w, -i, s))
        scored.sort(reverse=True)
        best_w, neg_i, best = scored[0]
        chosen = [(-neg_i, best)]
        used = len(best.split())
        for w, neg_i2, s in scored[1:]:
            if len(chosen) >= max_sentences:
                break
            if w < 0.5 * best_w or w <= 0 or not is_complete(s) or used + len(s.split()) > max_words:
                continue
            chosen.append((-neg_i2, s))
            used += len(s.split())
        chosen.sort()
        return [s for _, s in chosen]

    # -------------------------------------------------------------- páginas
    def _pdf(self, doc_id: str):
        if doc_id not in self._pdfs:
            info = self.docs.get(doc_id)
            if not info:
                return None
            path = config.CONTEXT_DIR / info["file_name"]
            self._pdfs[doc_id] = pymupdf.open(path) if path.exists() else None
        return self._pdfs[doc_id]

    def locate(self, doc_id: str, page: int, quote: str, fallback: list | None = None) -> list:
        """Rectángulos exactos del pasaje citado en la página del PDF (para resaltarlo)."""
        try:
            pdf = self._pdf(doc_id)
            if pdf is None or not page:
                return fallback or []
            pg = pdf[page - 1]
            q = re.sub(r"\s+", " ", quote).strip(" .…")
            rects = pg.search_for(q)
            if not rects:
                words = q.split()
                rects = []
                for i in range(0, len(words), 6):
                    win = " ".join(words[i:i + 6])
                    if len(win) > 12:
                        rects.extend(pg.search_for(win))
            out = _merge_line_rects([[r.x0, r.y0, r.x1, r.y1] for r in rects])
            return out or (fallback or [])
        except Exception:
            return fallback or []

    def page_info(self, doc_id: str, page: int) -> dict | None:
        row = self.conn.execute("SELECT doc_id, page, width, height, image FROM pages WHERE doc_id=? AND page=?",
                                (doc_id, page)).fetchone()
        return dict(row) if row else None

    def page_text(self, doc_id: str, page: int) -> str:
        row = self.conn.execute("SELECT text FROM pages WHERE doc_id=? AND page=?", (doc_id, page)).fetchone()
        return row["text"] if row else ""

    def find_chunk_for_quote(self, doc_id: str, page: int, quote: str) -> Hit | None:
        qn = norm(quote)
        head = " ".join(qn.split()[:7])
        with self._lock:
            rows = self.conn.execute("SELECT * FROM chunks WHERE doc_id=? AND page=?", (doc_id, page)).fetchall()
        for r in rows:
            if head and head in (r["plain"] or ""):
                return self._row_to_hit(r)
        return self._row_to_hit(rows[0]) if rows else None
