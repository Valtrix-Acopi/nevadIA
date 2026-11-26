"""Trazabilidad: cada cita (curada o devuelta por el motor) existe en la página que se muestra."""
import json

import pytest

from nevadia import config
from nevadia.text import norm


def _curated_quotes():
    out = []
    st = config.load_curated("stations.json")
    for s in st["stations"]:
        for x in s["facts"] + s["cards"] + list(s.get("inventory", {}).values()):
            out.append((f"estacion:{s['id']}", x["doc"], x["page"], x["quote"]))
    g = config.load_curated("graph.json")
    for e in g["entities"]:
        for x in e.get("recognize", []) + ([e["note"]] if e.get("note") else []):
            out.append((f"entidad:{e['id']}", x["doc"], x["page"], x["quote"]))
    for r in g["relations"]:
        out.append((f"relacion:{r['entity']}@{r['station']}", r["doc"], r["page"], r["quote"]))
    for it in config.load_curated("discrepancies.json")["items"]:
        for v in it["versions"]:
            out.append((f"discrepancia:{it['id']}", v["doc"], v["page"], v["quote"]))
    for f in config.load_curated("faq.json")["items"]:
        for p in f["parts"]:
            out.append((f"faq:{f['id']}", p["doc"], p["page"], p["quote"]))
    for c in config.load_curated("policies.json")["current_info_context"]:
        out.append(("contexto", c["doc"], c["page"], c["quote"]))
    return out


@pytest.mark.parametrize("where,doc,page,quote", _curated_quotes())
def test_curated_quote_exists_on_cited_page(page_text, where, doc, page, quote):
    assert norm(quote) in page_text(doc, page), f"{where}: la cita no está en {doc} p. {page}"


QUESTIONS = [
    ("¿Qué papel cumple el frailejón en este lugar?", "aguacerales"),
    ("¿Por qué debemos evitar pisar las dunas?", "arenales"),
    ("¿Qué proceso explica las fracturas y cuál explica el color?", "lunares"),
    ("¿Por qué se llama Valle de las Tumbas?", None),
    ("¿Qué significa Kumanday?", None),
    ("¿Cuántas personas murieron en la erupción de 1985?", None),
    ("¿Qué son las estrías glaciares?", None),
    ("¿Por qué se acabó el esquí en el Ruiz?", None),
    ("¿Qué animales hay en Aguacerales?", None),
    ("¿Dónde puedo ver un cóndor?", None),
    ("¿Cuánto mide el glaciar?", None),
    ("¿Qué es el páramo?", None),
]


@pytest.mark.parametrize("question,station", QUESTIONS)
def test_engine_citations_are_real(engine, page_text, question, station):
    r = engine.ask(question, station, use_llm=False, use_cache=False)
    assert r["status"] == "answered", r["answer"]["text"]
    assert r["citations"], "una respuesta sin citas no es válida"
    for c in r["citations"]:
        assert c["doc_id"] in ("uton2024", "norte")
        assert isinstance(c["page"], int) and c["page"] >= 1
        assert norm(c["quote"]) in page_text(c["doc_id"], c["page"]), f"cita inventada: {c['quote'][:80]}"
    for s in r["answer"]["sentences"]:
        if s["kind"] == "literal":
            assert s["cite"], "toda oración literal debe tener su cita"


def test_citation_highlight_rectangles(engine):
    r = engine.ask("¿Por qué debemos evitar pisar las dunas?", "arenales", use_llm=False, use_cache=False)
    c = r["citations"][0]
    assert c["page"] == 7 and c["rects"], "debe resaltarse el pasaje en la página"
    for x0, y0, x1, y1 in c["rects"]:
        assert 0 <= x0 < x1 <= c["width"] and 0 <= y0 < y1 <= c["height"]
