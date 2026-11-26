"""Exporta el conocimiento validado de NevadIA a los activos de la app móvil (sin conexión).

Genera en mobile/assets/:
  kb/nevadia.db      SQLite con documentos, páginas, fragmentos, vocabulario de raíces y rectángulos por oración
  kb/kb.json         el mismo contenido en JSON (pruebas del motor en Dart)
  kb/curated/*.json  estaciones, grafo, discrepancias, FAQ, políticas, sinónimos
  pages/*.jpg        páginas renderizadas de los guiones (visor de citas)
  img/*.jpg          imágenes optimizadas (prototipo Lovable del equipo + ilustraciones oficiales del reto)
  keys/uton_ed25519.pub  clave PÚBLICA para validar autorizaciones (la privada queda fuera de la app)

Uso:  python mobile/tool/export_assets.py
"""
from __future__ import annotations

import base64
import hashlib
import json
import re
import shutil
import sqlite3
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
sys.stdout.reconfigure(encoding="utf-8")

import pymupdf  # noqa: E402
from PIL import Image  # noqa: E402

from nevadia import config  # noqa: E402
from nevadia.text import norm, sentences, stem, tokens  # noqa: E402

ASSETS = ROOT / "mobile" / "assets"
LOVABLE_IMG = Path(sys.argv[1]) if len(sys.argv) > 1 else None


def key_of(doc_id: str, page: int, text: str) -> str:
    return f"{doc_id}|{page}|{' '.join(norm(text).split()[:8])}"


def merge_line_rects(rects):
    out = []
    for r in sorted(rects, key=lambda r: (round(r[1]), r[0])):
        if out and abs(r[1] - out[-1][1]) < 3 and abs(r[3] - out[-1][3]) < 3 and r[0] - out[-1][2] < 14:
            out[-1][2] = max(out[-1][2], r[2])
            continue
        out.append(list(r))
    return [[round(v, 1) for v in r] for r in out]


def locate(pg, quote: str):
    q = re.sub(r"\s+", " ", quote).strip(" .…")
    rects = pg.search_for(q)
    if not rects:
        words = q.split()
        rects = []
        for i in range(0, len(words), 6):
            win = " ".join(words[i:i + 6])
            if len(win) > 12:
                rects.extend(pg.search_for(win))
    return merge_line_rects([[r.x0, r.y0, r.x1, r.y1] for r in rects])


def export_kb():
    kb_dir = ASSETS / "kb"
    (kb_dir / "curated").mkdir(parents=True, exist_ok=True)
    src = sqlite3.connect(config.DB_PATH)
    src.row_factory = sqlite3.Row
    docs = [dict(r) for r in src.execute("SELECT id, title, short_title, file_name, sha256, pages FROM documents")]
    pages = [dict(r) for r in src.execute("SELECT doc_id, page, width, height, image, text FROM pages")]
    chunks = [dict(r) for r in src.execute(
        "SELECT id, doc_id, page, station, section, kind, time_sensitive, text, rects, stems FROM chunks "
        "WHERE doc_id != 'ficha' ORDER BY id")]

    # Vocabulario palabra -> raíz (Snowball español) para todo el corpus y el conocimiento curado
    vocab = {}
    corpus_texts = [c["text"] for c in chunks] + [p["text"] for p in pages]
    for name in ("stations.json", "graph.json", "discrepancies.json", "faq.json", "policies.json", "synonyms.json"):
        corpus_texts.append((config.CURATED_DIR / name).read_text(encoding="utf-8"))
    for t in corpus_texts:
        for tok in tokens(t):
            if tok not in vocab:
                vocab[tok] = stem(tok)

    # Rectángulos exactos de cada oración (y de las citas curadas) para resaltar sin PyMuPDF en el teléfono
    pdfs = {d["id"]: pymupdf.open(config.CONTEXT_DIR / d["file_name"]) for d in docs}
    sentence_rects = {}
    for c in chunks:
        pg = pdfs[c["doc_id"]][c["page"] - 1]
        for s in sentences(c["text"]):
            k = key_of(c["doc_id"], c["page"], s)
            if k not in sentence_rects:
                r = locate(pg, s)
                if r:
                    sentence_rects[k] = r
    curated_quotes = []
    st = json.loads((config.CURATED_DIR / "stations.json").read_text(encoding="utf-8"))
    for s in st["stations"]:
        curated_quotes += s["facts"] + s["cards"] + list(s.get("inventory", {}).values())
    g = json.loads((config.CURATED_DIR / "graph.json").read_text(encoding="utf-8"))
    for e in g["entities"]:
        curated_quotes += e.get("recognize", []) + ([e["note"]] if e.get("note") else [])
    curated_quotes += g["relations"]
    for it in json.loads((config.CURATED_DIR / "discrepancies.json").read_text(encoding="utf-8"))["items"]:
        curated_quotes += it["versions"]
    for f in json.loads((config.CURATED_DIR / "faq.json").read_text(encoding="utf-8"))["items"]:
        curated_quotes += f["parts"]
    curated_quotes += json.loads((config.CURATED_DIR / "policies.json").read_text(encoding="utf-8"))["current_info_context"]
    for q in curated_quotes:
        k = key_of(q["doc"], q["page"], q["quote"])
        if k not in sentence_rects:
            r = locate(pdfs[q["doc"]][q["page"] - 1], q["quote"])
            if r:
                sentence_rects[k] = r

    for c in chunks:
        c["rects"] = json.loads(c["rects"] or "[]")
        c["time_sensitive"] = bool(c["time_sensitive"])
    kb = {"kb_version": 1, "documents": [{k: d[k] for k in ("id", "title", "short_title", "sha256", "pages")} for d in docs],
          "pages": [{k: p[k] for k in ("doc_id", "page", "width", "height", "image")} for p in pages],
          "chunks": chunks, "vocab": vocab, "sentence_rects": sentence_rects}
    (kb_dir / "kb.json").write_text(json.dumps(kb, ensure_ascii=False), encoding="utf-8")

    # SQLite para el teléfono (el motor lo carga al iniciar; las fichas se agregan aquí)
    db_path = kb_dir / "nevadia.db"
    if db_path.exists():
        db_path.unlink()
    out = sqlite3.connect(db_path)
    out.executescript("""
    CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT);
    CREATE TABLE documents(id TEXT PRIMARY KEY, title TEXT, short_title TEXT, sha256 TEXT, pages INTEGER);
    CREATE TABLE pages(doc_id TEXT, page INTEGER, width REAL, height REAL, image TEXT, PRIMARY KEY(doc_id, page));
    CREATE TABLE chunks(id INTEGER PRIMARY KEY, doc_id TEXT, page INTEGER, station TEXT, section TEXT, kind TEXT,
                        time_sensitive INTEGER, text TEXT, rects TEXT, stems TEXT, card_id TEXT);
    CREATE TABLE vocab(token TEXT PRIMARY KEY, stem TEXT);
    CREATE TABLE sentence_rects(key TEXT PRIMARY KEY, rects TEXT);
    CREATE TABLE cards(id TEXT, version INTEGER, status TEXT, data TEXT, applied_at TEXT, PRIMARY KEY(id, version));
    CREATE TABLE audit(id INTEGER PRIMARY KEY, ts TEXT, action TEXT, detail TEXT);
    """)
    out.execute("INSERT INTO meta VALUES('kb_version', '1')")
    out.executemany("INSERT INTO documents VALUES(?,?,?,?,?)",
                    [(d["id"], d["title"], d["short_title"], d["sha256"], d["pages"]) for d in docs])
    out.executemany("INSERT INTO pages VALUES(?,?,?,?,?)",
                    [(p["doc_id"], p["page"], p["width"], p["height"], p["image"]) for p in pages])
    out.executemany("INSERT INTO chunks VALUES(?,?,?,?,?,?,?,?,?,?,NULL)",
                    [(c["id"], c["doc_id"], c["page"], c["station"], c["section"], c["kind"], int(c["time_sensitive"]),
                      c["text"], json.dumps(c["rects"]), c["stems"]) for c in chunks])
    out.executemany("INSERT INTO vocab VALUES(?,?)", list(vocab.items()))
    out.executemany("INSERT INTO sentence_rects VALUES(?,?)", [(k, json.dumps(v)) for k, v in sentence_rects.items()])
    out.commit()
    out.close()

    for name in ("stations.json", "graph.json", "discrepancies.json", "faq.json", "policies.json", "synonyms.json"):
        shutil.copy(config.CURATED_DIR / name, kb_dir / "curated" / name)
    print(f"kb: {len(chunks)} fragmentos, {len(vocab)} palabras, {len(sentence_rects)} oraciones ubicadas, "
          f"db {db_path.stat().st_size // 1024} KB")


def export_pages():
    dst = ASSETS / "pages"
    dst.mkdir(parents=True, exist_ok=True)
    n = 0
    for f in sorted(config.PAGES_DIR.glob("*.jpg")):
        im = Image.open(f)
        im.save(dst / f.name, "JPEG", quality=68, optimize=True, progressive=True)
        n += 1
    print(f"páginas: {n} ({sum(p.stat().st_size for p in dst.glob('*.jpg')) // 1024} KB)")


def export_images():
    dst = ASSETS / "img"
    dst.mkdir(parents=True, exist_ok=True)
    count = 0
    if LOVABLE_IMG and LOVABLE_IMG.exists():
        for f in LOVABLE_IMG.glob("*.jpg"):
            im = Image.open(f).convert("RGB")
            im.thumbnail((1280, 1280))
            im.save(dst / f.name, "JPEG", quality=80, optimize=True, progressive=True)
            count += 1
    ppt = next(config.CONTEXT_DIR.glob("*.pptx"), None)
    if ppt:
        z = zipfile.ZipFile(ppt)
        for i, name in enumerate(sorted(n for n in z.namelist() if n.startswith("ppt/media/") and n.endswith(".png")), 1):
            tmp = dst / f"_tmp{i}.png"
            tmp.write_bytes(z.read(name))
            im = Image.open(tmp).convert("RGB")
            im.thumbnail((1280, 1280))
            im.save(dst / f"reto_ilustracion_{i}.jpg", "JPEG", quality=78, optimize=True, progressive=True)
            tmp.unlink()
            count += 1
    print(f"imágenes: {count} ({sum(p.stat().st_size for p in dst.glob('*.jpg')) // 1024} KB)")


def export_keys():
    """Par Ed25519 del emisor. La privada queda en issuer/ (fuera del repositorio y de la app)."""
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
    issuer = ROOT / "issuer"
    issuer.mkdir(exist_ok=True)
    priv_path = issuer / "uton_ed25519.key"
    if not priv_path.exists():
        priv = Ed25519PrivateKey.generate()
        priv_path.write_bytes(priv.private_bytes(serialization.Encoding.Raw, serialization.PrivateFormat.Raw,
                                                 serialization.NoEncryption()))
    priv = Ed25519PrivateKey.from_private_bytes(priv_path.read_bytes())
    pub = priv.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw)
    (ASSETS / "keys").mkdir(parents=True, exist_ok=True)
    (ASSETS / "keys" / "uton_ed25519.pub").write_text(base64.b64encode(pub).decode(), encoding="ascii")
    print("clave pública:", base64.b64encode(pub).decode()[:16] + "…", "| huella", hashlib.sha256(pub).hexdigest()[:12])


if __name__ == "__main__":
    export_kb()
    export_pages()
    export_images()
    export_keys()
