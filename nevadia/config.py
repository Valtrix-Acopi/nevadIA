"""Rutas y configuración externa (config/settings.json). Nada de secretos en el código."""
from __future__ import annotations

import json
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG_PATH = Path(os.environ.get("NEVADIA_CONFIG", ROOT / "config" / "settings.json"))
DATA_DIR = ROOT / "data"
CURATED_DIR = DATA_DIR / "curated"
FICHAS_DIR = DATA_DIR / "fichas"
BUILD_DIR = Path(os.environ.get("NEVADIA_BUILD", DATA_DIR / "build"))
DB_PATH = BUILD_DIR / "nevadia.db"
PAGES_DIR = BUILD_DIR / "pages"
CONTEXT_DIR = ROOT / "contexto"
RUNTIME_DIR = ROOT / "runtime"
MODELS_DIR = ROOT / "models"
WEB_DIR = ROOT / "web"
LOGS_DIR = ROOT / "logs"

# Documentos oficiales del reto. El id corto se usa en citas y rutas.
DOCUMENTS = [
    {
        "id": "uton2024",
        "match": "UTON",
        "title": "Guion Ecoturístico UTON 2024",
        "short_title": "Guion UTON 2024",
    },
    {
        "id": "norte",
        "match": "zona norte",
        "title": "Guion turístico zona norte",
        "short_title": "Guion zona norte",
    },
]


def load_settings() -> dict:
    with open(CONFIG_PATH, encoding="utf-8") as fh:
        return json.load(fh)


def load_curated(name: str):
    with open(CURATED_DIR / name, encoding="utf-8") as fh:
        return json.load(fh)
