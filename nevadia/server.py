"""Servidor local de NevadIA (FastAPI). Escucha en 127.0.0.1 y no realiza ninguna llamada externa.

Uso:  python -m nevadia.server            (abre en http://127.0.0.1:8000)
"""
from __future__ import annotations

import hashlib
import json
import sys
from contextlib import asynccontextmanager

from fastapi import FastAPI, File, Header, HTTPException, Request, UploadFile
from fastapi.responses import FileResponse, JSONResponse, StreamingResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

from . import config
from .cards import CardError
from .engine import Engine

ENGINE: Engine | None = None


@asynccontextmanager
async def lifespan(app: FastAPI):
    global ENGINE
    ENGINE = Engine(start_llm=True, wait_llm=False)
    yield
    ENGINE.shutdown()


app = FastAPI(title="NevadIA", version="0.1.0", lifespan=lifespan, docs_url=None, redoc_url=None)

CSP = ("default-src 'self'; img-src 'self' data: blob:; style-src 'self' 'unsafe-inline'; script-src 'self'; "
       "connect-src 'self'; font-src 'self'; media-src 'self' blob:; object-src 'none'; base-uri 'none'; frame-ancestors 'none'")


@app.middleware("http")
async def offline_headers(request: Request, call_next):
    response = await call_next(request)
    response.headers["Content-Security-Policy"] = CSP      # el navegador no puede cargar nada externo
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Referrer-Policy"] = "no-referrer"
    response.headers["Permissions-Policy"] = "geolocation=(), camera=(), microphone=()"
    if request.url.path.startswith("/api/"):
        response.headers["Cache-Control"] = "no-store"
    return response


def engine() -> Engine:
    if ENGINE is None:
        raise HTTPException(503, "Motor no iniciado")
    return ENGINE


class AskBody(BaseModel):
    question: str = Field(..., max_length=400)
    station: str | None = None
    detail: str = "breve"
    level: str = "general"


class ExploreBody(BaseModel):
    interests: list[str] = []
    text: str | None = Field(None, max_length=400)


class ReviewBody(BaseModel):
    reviewer: str = Field("Personal UTON", max_length=80)


# ------------------------------------------------------------------ visitante
@app.get("/api/status")
def status():
    return engine().status()


@app.get("/api/stations")
def stations():
    e = engine()
    return {"stations": e.stations_payload(), "interests": e.graph["interests"],
            "limit_questions": config.load_curated("stations.json").get("limit_questions", [])}


@app.post("/api/ask")
def ask(body: AskBody):
    e = engine()

    def stream():
        for ev in e.ask_events(body.question, body.station, body.detail, body.level):
            yield json.dumps(ev, ensure_ascii=False) + "\n"

    return StreamingResponse(stream(), media_type="application/x-ndjson")


@app.post("/api/ask/sync")
def ask_sync(body: AskBody):
    return engine().ask(body.question, body.station, body.detail, body.level)


@app.post("/api/explore")
def explore(body: ExploreBody):
    return engine().explore(body.interests, body.text)


@app.get("/api/identify")
def identify_list():
    return engine().identify()


@app.get("/api/identify/{obs_id}")
def identify(obs_id: str):
    return engine().identify(obs_id)


@app.get("/api/page/{doc_id}/{page}")
def page(doc_id: str, page: int):
    e = engine()
    info = e.kb.page_info(doc_id, page)
    if not info:
        raise HTTPException(404, "Página no encontrada")
    doc = e.kb.docs[doc_id]
    return {**info, "title": doc["title"], "short_title": doc["short_title"], "pages": doc["pages"],
            "image": f"/pages/{info['image']}"}


@app.get("/api/ficha/{card_key}")
def ficha(card_key: str):
    card = engine().cards.get(card_key)
    if not card:
        raise HTTPException(404, "Ficha no encontrada")
    return card


# ------------------------------------------------------------------ personal
def require_pin(pin: str | None):
    expected = config.load_settings()["admin"]["pin_sha256"]
    if not pin or hashlib.sha256(pin.encode()).hexdigest() != expected:
        raise HTTPException(401, "PIN inválido")


@app.get("/api/admin/check")
def admin_check(x_admin_pin: str | None = Header(None)):
    require_pin(x_admin_pin)
    return {"ok": True}


@app.get("/api/admin/fichas")
def admin_list(x_admin_pin: str | None = Header(None)):
    require_pin(x_admin_pin)
    return {"fichas": engine().cards.list(), "kb_version": engine().kb.kb_version}


@app.post("/api/admin/fichas")
async def admin_propose(request: Request, x_admin_pin: str | None = Header(None)):
    require_pin(x_admin_pin)
    try:
        data = await request.json()
        return engine().cards.propose(data, actor=data.get("autor", "personal"))
    except (CardError, ValueError) as exc:
        raise HTTPException(400, str(exc))


@app.post("/api/admin/fichas/archivo")
async def admin_upload(file: UploadFile = File(...), x_admin_pin: str | None = Header(None)):
    require_pin(x_admin_pin)
    raw = await file.read()
    if len(raw) > 64_000:
        raise HTTPException(400, "Archivo demasiado grande")
    try:
        data = json.loads(raw.decode("utf-8"))
        return engine().cards.propose(data, actor=data.get("autor", "personal"))
    except (CardError, ValueError) as exc:
        raise HTTPException(400, f"Ficha inválida: {exc}")


@app.post("/api/admin/fichas/{card_id}/{version}/aprobar")
def admin_approve(card_id: str, version: int, body: ReviewBody, x_admin_pin: str | None = Header(None)):
    require_pin(x_admin_pin)
    e = engine()
    try:
        report = e.cards.approve(card_id, version, body.reviewer)
    except CardError as exc:
        raise HTTPException(400, str(exc))
    # Comprobación: la pregunta de prueba debe responderse citando la ficha recién aprobada.
    check = e.ask(report["pregunta_prueba"], use_llm=False, use_cache=False)
    cited = [c for c in check["citations"] if c.get("card_id") == f"{card_id}@{version}"]
    report["comprobacion"] = {"ok": bool(cited), "status": check["status"], "answer": check["answer"]["text"][:400]}
    return report


@app.post("/api/admin/fichas/{card_id}/retirar")
def admin_retire(card_id: str, body: ReviewBody, x_admin_pin: str | None = Header(None)):
    require_pin(x_admin_pin)
    try:
        return engine().cards.retire(card_id, body.reviewer)
    except CardError as exc:
        raise HTTPException(400, str(exc))


@app.post("/api/admin/importar")
def admin_import(x_admin_pin: str | None = Header(None)):
    require_pin(x_admin_pin)
    return {"resultados": engine().cards.import_folder()}


@app.get("/api/admin/auditoria")
def admin_audit(x_admin_pin: str | None = Header(None)):
    require_pin(x_admin_pin)
    return {"auditoria": engine().cards.audit()}


@app.get("/api/admin/estadisticas")
def admin_stats(x_admin_pin: str | None = Header(None)):
    require_pin(x_admin_pin)
    rows = engine().kb.conn.execute("SELECT * FROM stats ORDER BY day DESC, n DESC").fetchall()
    return {"estadisticas": [dict(r) for r in rows],
            "nota": "Solo conteos agregados: NevadIA no guarda el texto de las preguntas ni datos personales."}


@app.exception_handler(HTTPException)
async def http_error(request: Request, exc: HTTPException):
    return JSONResponse({"error": exc.detail}, status_code=exc.status_code)


# ------------------------------------------------------------------ estáticos
config.PAGES_DIR.mkdir(parents=True, exist_ok=True)
app.mount("/pages", StaticFiles(directory=str(config.PAGES_DIR)), name="pages")


@app.get("/")
def index():
    return FileResponse(config.WEB_DIR / "index.html")


app.mount("/", StaticFiles(directory=str(config.WEB_DIR)), name="web")


def main():
    import uvicorn
    sys.stdout.reconfigure(encoding="utf-8")
    cfg = config.load_settings()["server"]
    print(f"NevadIA en http://{cfg['host']}:{cfg['port']}  (sin conexión: todo corre en este equipo)")
    uvicorn.run(app, host=cfg["host"], port=int(cfg["port"]), log_level="warning")


if __name__ == "__main__":
    main()
