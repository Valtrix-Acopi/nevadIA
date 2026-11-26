"""NevadIA Living Knowledge: fichas de contenido revisadas, versionadas y reversibles.

Flujo: propuesta -> revisión (aprobación) -> indexación -> nueva versión del conocimiento
-> invalidación de caché -> comprobación con la pregunta de prueba. Retirar una ficha
restaura la versión anterior. No requiere tocar código ni reentrenar el modelo.
"""
from __future__ import annotations

import json
import re
import time
from datetime import date

from . import config, db
from .text import norm, stems_line

TIPOS = {"cientifico", "cultural", "norma", "aviso"}
ESTACIONES = {"general", "brisas", "aguacerales", "arenales", "lunares", "tumbas"}
REQUIRED = ("id", "titulo", "estacion", "tipo", "contenido", "fuente", "pregunta_prueba")
UNIT_NUM = re.compile(r"(\d[\d.,]*)\s*(km2|km²|km|hectareas|ha|msnm|metros|personas|especies|municipios|%|grados|anos|años)")


class CardError(ValueError):
    pass


class CardStore:
    def __init__(self, kb):
        self.kb = kb
        self.conn = kb.conn

    # ------------------------------------------------------------- validación
    @staticmethod
    def validate(data: dict) -> dict:
        errors = [f"falta el campo '{k}'" for k in REQUIRED if not data.get(k)]
        if errors:
            raise CardError("; ".join(errors))
        card = {k: data[k] for k in REQUIRED}
        card["id"] = re.sub(r"[^a-z0-9\-]", "-", norm(str(card["id"])).replace(" ", "-"))[:60].strip("-")
        if card["estacion"] not in ESTACIONES:
            raise CardError(f"estación inválida: {card['estacion']}")
        if card["tipo"] not in TIPOS:
            raise CardError(f"tipo inválido: {card['tipo']} (use {sorted(TIPOS)})")
        contenido = str(card["contenido"]).strip()
        if not 20 <= len(contenido) <= 1500:
            raise CardError("el contenido debe tener entre 20 y 1500 caracteres")
        card["contenido"] = contenido
        fuente = card["fuente"]
        if not isinstance(fuente, dict) or not fuente.get("documento"):
            raise CardError("la fuente debe indicar al menos 'documento'")
        card["autor"] = str(data.get("autor", "Personal UTON"))[:80]
        vig = data.get("vigencia") or {}
        if card["tipo"] == "aviso" and not vig.get("hasta"):
            raise CardError("un aviso debe tener vigencia.hasta (AAAA-MM-DD)")
        for k in ("desde", "hasta"):
            if vig.get(k):
                date.fromisoformat(vig[k])
        card["vigencia"] = vig
        return card

    # ----------------------------------------------------------- contradicción
    def contradictions(self, card: dict) -> list[dict]:
        """Compara cifras con unidad de la ficha contra los fragmentos más parecidos de los guiones."""
        mine = {(u, re.sub(r"[.,]", "", n)) for n, u in UNIT_NUM.findall(norm(card["contenido"]).replace(" km 2", " km2"))}
        if not mine:
            return []
        qa = self.kb.analyze(card["contenido"][:300])
        warnings = []
        for h in self.kb.search(qa, k=6):
            if h.doc_id == "ficha" or h.coverage < 0.3:
                continue
            theirs = {(u, re.sub(r"[.,]", "", n)) for n, u in UNIT_NUM.findall(norm(h.text))}
            for unit, val in mine:
                others = {v for u, v in theirs if u == unit and v != val}
                if others:
                    warnings.append({"unit": unit, "ficha": val, "guion": sorted(others), "doc": h.doc_id,
                                     "page": h.page, "excerpt": h.text[:220]})
        return warnings

    # ------------------------------------------------------------- ciclo de vida
    def _audit(self, actor: str, action: str, detail: dict) -> None:
        self.conn.execute("INSERT INTO audit(ts, actor, action, detail) VALUES(datetime('now'), ?, ?, ?)",
                          (actor, action, json.dumps(detail, ensure_ascii=False)))

    def propose(self, data: dict, actor: str = "personal") -> dict:
        card = self.validate(data)
        row = self.conn.execute("SELECT MAX(version) v FROM cards WHERE id=?", (card["id"],)).fetchone()
        version = (row["v"] or 0) + 1
        warnings = self.contradictions(card)
        self.conn.execute(
            "INSERT INTO cards(id, version, status, data, created_at, warnings) VALUES(?,?,?,?,datetime('now'),?)",
            (card["id"], version, "pendiente", json.dumps(card, ensure_ascii=False), json.dumps(warnings, ensure_ascii=False)))
        self._audit(actor, "propuesta", {"id": card["id"], "version": version, "advertencias": len(warnings)})
        return {"id": card["id"], "version": version, "status": "pendiente", "warnings": warnings}

    def _bump(self) -> int:
        version = int(db.get_meta(self.conn, "kb_version", "1")) + 1
        db.set_meta(self.conn, "kb_version", version)
        self.conn.execute("DELETE FROM answer_cache")
        db.rebuild_fts(self.conn)
        self.kb.refresh()
        return version

    def _index(self, card: dict, version: int) -> None:
        text = f"{card['titulo']}. {card['contenido']}"
        self.conn.execute(
            "INSERT INTO chunks(doc_id, page, station, section, kind, time_sensitive, text, rects, card_id, stems, plain) "
            "VALUES('ficha', NULL, ?, ?, 'ficha', ?, ?, '[]', ?, ?, ?)",
            (None if card["estacion"] == "general" else card["estacion"], f"Ficha: {card['titulo']}",
             1 if card["tipo"] == "aviso" else 0, text, f"{card['id']}@{version}", stems_line(text), norm(text)))

    def approve(self, card_id: str, version: int, reviewer: str) -> dict:
        row = self.conn.execute("SELECT * FROM cards WHERE id=? AND version=?", (card_id, version)).fetchone()
        if not row:
            raise CardError("ficha no encontrada")
        if row["status"] != "pendiente":
            raise CardError(f"la ficha está en estado '{row['status']}'")
        card = json.loads(row["data"])
        # La versión aprobada anterior queda como "reemplazada" (disponible para revertir).
        self.conn.execute("DELETE FROM chunks WHERE card_id LIKE ?", (f"{card_id}@%",))
        self.conn.execute("UPDATE cards SET status='reemplazada' WHERE id=? AND status='aprobada'", (card_id,))
        self.conn.execute("UPDATE cards SET status='aprobada', reviewed_at=datetime('now'), reviewed_by=? "
                          "WHERE id=? AND version=?", (reviewer, card_id, version))
        self._index(card, version)
        kb_version = self._bump()
        self._audit(reviewer, "aprobación", {"id": card_id, "version": version, "kb_version": kb_version})
        return {"id": card_id, "version": version, "status": "aprobada", "kb_version": kb_version,
                "pregunta_prueba": card["pregunta_prueba"]}

    def retire(self, card_id: str, reviewer: str) -> dict:
        active = self.conn.execute("SELECT version FROM cards WHERE id=? AND status='aprobada'", (card_id,)).fetchone()
        if not active:
            raise CardError("no hay una versión aprobada de esa ficha")
        self.conn.execute("DELETE FROM chunks WHERE card_id LIKE ?", (f"{card_id}@%",))
        self.conn.execute("UPDATE cards SET status='retirada', retired_at=datetime('now') WHERE id=? AND version=?",
                          (card_id, active["version"]))
        prev = self.conn.execute("SELECT version, data FROM cards WHERE id=? AND status='reemplazada' "
                                 "ORDER BY version DESC LIMIT 1", (card_id,)).fetchone()
        restored = None
        if prev:
            self.conn.execute("UPDATE cards SET status='aprobada' WHERE id=? AND version=?", (card_id, prev["version"]))
            self._index(json.loads(prev["data"]), prev["version"])
            restored = prev["version"]
        kb_version = self._bump()
        self._audit(reviewer, "retiro", {"id": card_id, "version": active["version"], "restaurada": restored,
                                         "kb_version": kb_version})
        return {"id": card_id, "retired_version": active["version"], "restored_version": restored, "kb_version": kb_version}

    # --------------------------------------------------------------- consultas
    def list(self) -> list[dict]:
        out = []
        for r in self.conn.execute("SELECT * FROM cards ORDER BY id, version DESC"):
            d = dict(r)
            d["data"] = json.loads(d["data"])
            d["warnings"] = json.loads(d["warnings"] or "[]")
            out.append(d)
        return out

    def get(self, card_key: str) -> dict | None:
        cid, _, ver = card_key.partition("@")
        r = self.conn.execute("SELECT * FROM cards WHERE id=? AND version=?", (cid, int(ver or 0))).fetchone()
        if not r:
            return None
        d = dict(r)
        d["data"] = json.loads(d["data"])
        return d

    def is_valid_now(self, card_key: str) -> bool:
        card = self.get(card_key)
        if not card or card["status"] != "aprobada":
            return False
        vig = card["data"].get("vigencia") or {}
        today = date.today().isoformat()
        return not ((vig.get("desde") and today < vig["desde"]) or (vig.get("hasta") and today > vig["hasta"]))

    def import_folder(self, actor: str = "importación") -> list[dict]:
        """Importa fichas JSON dejadas en data/fichas/entrantes/ (p. ej. desde una memoria USB)."""
        inbox = config.FICHAS_DIR / "entrantes"
        inbox.mkdir(parents=True, exist_ok=True)
        done = config.FICHAS_DIR / "importadas"
        done.mkdir(parents=True, exist_ok=True)
        results = []
        for path in sorted(inbox.glob("*.json")):
            try:
                data = json.loads(path.read_text(encoding="utf-8"))
                results.append({"file": path.name, **self.propose(data, actor)})
                path.replace(done / f"{time.strftime('%Y%m%d-%H%M%S')}-{path.name}")
            except (CardError, ValueError) as exc:
                results.append({"file": path.name, "error": str(exc)})
        return results

    def audit(self, limit: int = 50) -> list[dict]:
        return [dict(r) for r in self.conn.execute("SELECT * FROM audit ORDER BY id DESC LIMIT ?", (limit,))]
