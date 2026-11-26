"""Ingesta de los guiones oficiales (PDF) a la base local.

Para cada página guarda: texto, imagen renderizada y fragmentos (chunks) con sus
coordenadas, de modo que cada cita muestre la página exacta y el pasaje resaltado.
Los fragmentos nunca cruzan páginas: la página citada es siempre la del pasaje.

Uso:  python -m nevadia.ingest
"""
from __future__ import annotations

import hashlib
import json
import re
import sys
import time
from dataclasses import dataclass, field
from pathlib import Path

import pymupdf

from . import config, db
from .text import clean_spaces, sentences, stems_line, norm

TARGET_WORDS = 75
MAX_WORDS = 140
RENDER_DPI = 100

# --- Encabezados que cambian la estación o la sección (estado que avanza en el orden del texto) ---
# Los patrones se aplican sobre texto normalizado (sin tildes ni puntuación): "1. Aguacerales" -> "1 aguacerales".
N = r"^(?:\d+\s+)?"
STATION_HEADINGS = {
    "uton2024": [
        (N + r"aguacerales$", "aguacerales"),
        (N + r"arenales$", "arenales"),
        (N + r"lunares$", "lunares"),
        (N + r"valle de las tumbas$", "tumbas"),
    ],
    "norte": [
        (N + r"introduccion sector brisas", "brisas"),
        (N + r"parada aguacerales", "aguacerales"),
        (N + r"parada sector arenales", "arenales"),
        (N + r"parada valle lunar", "lunares"),
        (N + r"parada final valle de las tumbas", "tumbas"),
    ],
}

# (patrón, nombre de sección, tipo por defecto)
SECTION_HEADINGS = {
    "uton2024": [
        (r"^agradecimientos$", "Agradecimientos", "intro"),
        (r"^introduccion$", "Introducción del guion", "intro"),
        (N + r"aguacerales$", "Guion base: Aguacerales", "cientifico"),
        (N + r"arenales$", "Guion base: Arenales", "cientifico"),
        (N + r"lunares$", "Guion base: Lunares", "cientifico"),
        (N + r"valle de las tumbas$", "Guion base: Valle de las Tumbas", "cientifico"),
        (r"^glosario$", "Glosario", "glosario"),
        (r"^profundizacion guion", "Profundización", "cientifico"),
        (N + r"aspectos geologicos", "Profundización: aspectos geológicos", "cientifico"),
        (N + r"aspectos glaciologicos", "Profundización: aspectos glaciológicos", "cientifico"),
        (N + r"aspectos antropologicos", "Profundización: aspectos antropológicos", "cultural"),
        (N + r"aspectos biologicos", "Profundización: aspectos biológicos", "cientifico"),
        (N + r"aspectos climaticos", "Profundización: aspectos climáticos", "cientifico"),
        (N + r"aspectos fisiopatologicos", "Profundización: aspectos fisiopatológicos", "salud"),
        (r"^referencias bibliograficas", "Referencias bibliográficas", "referencias"),
    ],
    "norte": [
        (N + r"la identidad ancestral", "Identidad ancestral: del Kumanday al Ruiz", "cultural"),
        (N + r"la ciencia del hielo", "La ciencia del hielo", "cientifico"),
        (N + r"una realidad inevitable", "La retirada glaciar actual", "cientifico"),
        (N + r"el motor climatico", "El motor climático y la fábrica de agua", "cientifico"),
        (N + r"la vida en el limite", "La vida en el límite: biomasa y fauna", "cientifico"),
        (r"^discurso kumanday", "Discurso sugerido: Kumanday, el centinela del agua", "cientifico"),
        (r"^ficha tecnica general", "Ficha técnica general del PNN Los Nevados", "cientifico"),
        (r"^estructura de estaciones", "Estructura de estaciones (zona norte)", "cientifico"),
        (r"^los nodos del diagrama", "Nodos del diagrama", "cientifico"),
        (r"^estructura de guion tecnico", "Guion técnico para capacitación", "cientifico"),
        (N + r"introduccion sector brisas", "Parada: Brisas (introducción)", "cientifico"),
        (N + r"parada aguacerales", "Parada: Aguacerales", "cientifico"),
        (N + r"parada sector arenales", "Parada: Arenales", "cientifico"),
        (N + r"parada valle lunar", "Parada: Valle Lunar", "cientifico"),
        (N + r"parada final", "Parada final: Valle de las Tumbas", "cientifico"),
        (r"^recomendaciones para el discurso", "Recomendaciones para el discurso del guía", "cientifico"),
        (r"^tecnica de memorizacion", "Técnica de memorización", "intro"),
    ],
}

# Secciones donde termina la información por estación del guion base.
STATION_RESET_SECTIONS = {"Glosario", "Profundización", "Recomendaciones para el discurso del guía",
                          "Ficha técnica general del PNN Los Nevados", "Nodos del diagrama",
                          "Estructura de estaciones (zona norte)", "Técnica de memorización"}

CULTURAL_MARKERS = re.compile(
    r"\b(mito|mitos|leyenda|leyendas|se dice|tradicion oral|cosmogonia|relato|relatos|fantasma|deidad|"
    r"sagrad[oa]s?|pagamentos|maldicion|maldijeron|mohan|mohanes|guaca|guacas|encantado|bachue|dorado|"
    r"peregrinacion|peregrinaciones|rituales?)\b"
)
# Afirmaciones con fecha o que cambian en el tiempo (lista curada; no marca cualquier "hoy").
TIME_SENSITIVE = re.compile(
    r"(alerta amarilla|nivel de estado de alerta|actualmente tiene una cubierta glaciar|para el 2022|"
    r"camping en proceso de reglamentacion|la retirada glaciar actual)"
)
SKIP_LINE = re.compile(r"^\s*([•●o\-–]|\d{1,2}\.)?\s*$")


@dataclass
class Unit:
    text: str
    rects: list
    station: str | None
    section: str
    kind: str


@dataclass
class Chunk:
    doc_id: str
    page: int
    station: str | None
    section: str
    kind: str
    parts: list = field(default_factory=list)
    rects: list = field(default_factory=list)

    @property
    def text(self) -> str:
        return clean_spaces(" ".join(self.parts))

    @property
    def words(self) -> int:
        return len(self.text.split())


# Encabezados válidos solo hasta cierta página (p. ej. "Introducción" reaparece en la p. 49).
MAX_PAGE = {"Introducción del guion": 4, "Agradecimientos": 3}


def _match(patterns, line_norm, page_no=0):
    for item in patterns:
        if page_no > MAX_PAGE.get(item[1], 10_000):
            continue
        if re.search(item[0], line_norm):
            return item
    return None


def _page_units(doc_id: str, page: pymupdf.Page, state: dict) -> list[Unit]:
    units: list[Unit] = []
    data = page.get_text("dict", sort=True)
    for block in data["blocks"]:
        if block.get("type") != 0:
            continue
        cur_text: list[str] = []
        cur_rects: list = []

        def flush():
            if cur_text:
                txt = clean_spaces(" ".join(cur_text))
                if len(txt) >= 3:
                    units.append(Unit(txt, list(cur_rects), state["station"], state["section"], state["kind"]))
            cur_text.clear()
            cur_rects.clear()

        for line in block["lines"]:
            raw = "".join(span["text"] for span in line["spans"])
            if not raw.strip() or SKIP_LINE.match(raw):
                continue
            line_norm = " " + norm(raw)
            line_norm = line_norm.strip()
            sec = _match(SECTION_HEADINGS.get(doc_id, []), line_norm, page.number + 1)
            sta = _match(STATION_HEADINGS.get(doc_id, []), line_norm)
            if sec or sta:
                flush()
                if sec:
                    state["section"], state["kind"] = sec[1], sec[2]
                    if sec[1] in STATION_RESET_SECTIONS or sec[1].startswith("Profundización"):
                        state["station"] = None
                    if sec[1].startswith("Identidad") or sec[1].startswith("La ciencia") or sec[1].startswith("Discurso"):
                        state["station"] = None
                if sta:
                    state["station"] = sta[1]
            cur_text.append(raw.strip())
            cur_rects.append([round(v, 1) for v in line["bbox"]])
        flush()
    return units


def _chunks_from_units(doc_id: str, page_no: int, units: list[Unit]) -> list[Chunk]:
    chunks: list[Chunk] = []
    cur: Chunk | None = None

    def push(c: Chunk | None):
        if not c or not c.parts:
            return
        prev = chunks[-1] if chunks else None
        if c.words < 12 and prev and (prev.station, prev.section) == (c.station, c.section):
            prev.parts.extend(c.parts)       # p. ej. "de Granada." al final de una oración
            prev.rects.extend(c.rects)
        elif c.words >= 4 or not prev:
            chunks.append(c)
        else:
            prev.parts.extend(c.parts)
            prev.rects.extend(c.rects)

    for u in units:
        key = (u.station, u.section)
        if cur is not None and (cur.station, cur.section) != key:
            push(cur)
            cur = None
        unit_words = len(u.text.split())
        if unit_words > MAX_WORDS:
            push(cur)
            cur = None
            group: list[str] = []
            for sent in sentences(u.text):
                group.append(sent)
                if len(" ".join(group).split()) >= TARGET_WORDS:
                    chunks.append(Chunk(doc_id, page_no, u.station, u.section, u.kind, [" ".join(group)], u.rects))
                    group = []
            if group:
                chunks.append(Chunk(doc_id, page_no, u.station, u.section, u.kind, [" ".join(group)], u.rects))
            continue
        if cur is None:
            cur = Chunk(doc_id, page_no, u.station, u.section, u.kind)
        cur.parts.append(u.text)
        cur.rects.extend(u.rects)
        if cur.words >= TARGET_WORDS:
            push(cur)
            cur = None
    push(cur)
    return chunks


def _kind_for(chunk: Chunk) -> str:
    return chunk.kind or "cientifico"


def _merge_rects(rects: list) -> list:
    """Une líneas contiguas en rectángulos por bloque para resaltar el pasaje."""
    if not rects:
        return []
    rects = sorted(rects, key=lambda r: (r[1], r[0]))
    merged = [list(rects[0])]
    for r in rects[1:]:
        last = merged[-1]
        if r[1] - last[3] < 6 and abs(r[0] - last[0]) < 200:
            last[0], last[1] = min(last[0], r[0]), min(last[1], r[1])
            last[2], last[3] = max(last[2], r[2]), max(last[3], r[3])
        else:
            merged.append(list(r))
    return merged


def find_pdf(match: str) -> Path:
    for pdf in sorted(config.CONTEXT_DIR.glob("*.pdf")):
        if match.lower() in norm(pdf.stem) or match.lower() in pdf.stem.lower():
            return pdf
    raise FileNotFoundError(f"No se encontró el PDF que contiene '{match}' en {config.CONTEXT_DIR}")


def ingest(render: bool = True, verbose: bool = True) -> dict:
    t0 = time.time()
    config.PAGES_DIR.mkdir(parents=True, exist_ok=True)
    if config.DB_PATH.exists():
        config.DB_PATH.unlink()
    for suffix in ("-wal", "-shm"):
        p = Path(str(config.DB_PATH) + suffix)
        if p.exists():
            p.unlink()
    conn = db.connect(config.DB_PATH)
    summary = {}
    for meta in config.DOCUMENTS:
        pdf_path = find_pdf(meta["match"])
        raw = pdf_path.read_bytes()
        sha = hashlib.sha256(raw).hexdigest()
        doc = pymupdf.open(pdf_path)
        conn.execute(
            "INSERT INTO documents(id, title, short_title, file_name, sha256, pages, kind, ingested_at) "
            "VALUES(?,?,?,?,?,?,?,datetime('now'))",
            (meta["id"], meta["title"], meta["short_title"], pdf_path.name, sha, doc.page_count, "guion"),
        )
        state = {"station": None, "section": "Portada", "kind": "intro"}
        n_chunks = 0
        for idx, page in enumerate(doc):
            page_no = idx + 1
            image_name = f"{meta['id']}_{page_no:03d}.jpg"
            if render:
                pix = page.get_pixmap(dpi=RENDER_DPI)
                pix.save(str(config.PAGES_DIR / image_name), jpg_quality=72)
            conn.execute(
                "INSERT INTO pages(doc_id, page, width, height, text, image) VALUES(?,?,?,?,?,?)",
                (meta["id"], page_no, page.rect.width, page.rect.height, page.get_text("text"), image_name),
            )
            units = _page_units(meta["id"], page, state)
            for ch in _chunks_from_units(meta["id"], page_no, units):
                text = ch.text
                kind = _kind_for(ch)
                conn.execute(
                    "INSERT INTO chunks(doc_id, page, station, section, kind, time_sensitive, text, rects, stems, plain) "
                    "VALUES(?,?,?,?,?,?,?,?,?,?)",
                    (
                        meta["id"], page_no, ch.station, ch.section, kind,
                        1 if TIME_SENSITIVE.search(norm(text)) else 0,
                        text, json.dumps(_merge_rects(ch.rects)), stems_line(text), norm(text),
                    ),
                )
                n_chunks += 1
        summary[meta["id"]] = {"file": pdf_path.name, "pages": doc.page_count, "chunks": n_chunks, "sha256": sha[:12]}
    db.rebuild_fts(conn)
    db.set_meta(conn, "kb_version", 1)
    db.set_meta(conn, "corpus_built_at", time.strftime("%Y-%m-%d %H:%M:%S"))
    conn.execute(
        "INSERT INTO audit(ts, actor, action, detail) VALUES(datetime('now'), 'sistema', 'ingesta', ?)",
        (json.dumps(summary, ensure_ascii=False),),
    )
    conn.close()
    summary["seconds"] = round(time.time() - t0, 2)
    if verbose:
        print(json.dumps(summary, ensure_ascii=False, indent=2))
    return summary


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    ingest(render="--no-render" not in sys.argv)
