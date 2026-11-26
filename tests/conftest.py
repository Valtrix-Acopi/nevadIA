"""Entorno de pruebas aislado: base temporal, sin modelo generativo (resultados deterministas)."""
import json
import os
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
_TMP = Path(tempfile.mkdtemp(prefix="nevadia-test-"))
os.environ["NEVADIA_BUILD"] = str(_TMP / "build")
settings = json.loads((ROOT / "config" / "settings.json").read_text(encoding="utf-8"))
settings["llm"]["enabled"] = False
(_TMP / "settings.json").write_text(json.dumps(settings), encoding="utf-8")
os.environ["NEVADIA_CONFIG"] = str(_TMP / "settings.json")
sys.path.insert(0, str(ROOT))

import pytest  # noqa: E402

from nevadia import ingest  # noqa: E402

ingest.ingest(render=False, verbose=False)


@pytest.fixture(scope="session")
def engine():
    from nevadia.engine import Engine
    e = Engine(start_llm=False)
    yield e
    e.shutdown()


@pytest.fixture(scope="session")
def page_text(engine):
    from nevadia.text import norm
    rows = engine.kb.conn.execute("SELECT doc_id, page, text FROM pages").fetchall()
    pages = {(r["doc_id"], r["page"]): norm(r["text"]) for r in rows}
    return lambda doc, page: pages.get((doc, page), "")
