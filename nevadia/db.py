"""Esquema SQLite (FTS5) de la base de conocimiento local."""
from __future__ import annotations

import sqlite3
from pathlib import Path

SCHEMA = """
CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT);
CREATE TABLE IF NOT EXISTS documents(
    id TEXT PRIMARY KEY, title TEXT, short_title TEXT, file_name TEXT, sha256 TEXT,
    pages INTEGER, kind TEXT, ingested_at TEXT
);
CREATE TABLE IF NOT EXISTS pages(
    doc_id TEXT, page INTEGER, width REAL, height REAL, text TEXT, image TEXT,
    PRIMARY KEY(doc_id, page)
);
CREATE TABLE IF NOT EXISTS chunks(
    id INTEGER PRIMARY KEY,
    doc_id TEXT NOT NULL,
    page INTEGER,
    station TEXT,
    section TEXT,
    kind TEXT,
    time_sensitive INTEGER DEFAULT 0,
    text TEXT NOT NULL,
    rects TEXT,
    card_id TEXT,
    stems TEXT,
    plain TEXT
);
CREATE INDEX IF NOT EXISTS idx_chunks_doc_page ON chunks(doc_id, page);
CREATE INDEX IF NOT EXISTS idx_chunks_card ON chunks(card_id);
CREATE VIRTUAL TABLE IF NOT EXISTS chunks_fts USING fts5(
    stems, plain, content='chunks', content_rowid='id', tokenize='unicode61 remove_diacritics 2'
);
CREATE TABLE IF NOT EXISTS cards(
    id TEXT NOT NULL, version INTEGER NOT NULL, status TEXT NOT NULL, data TEXT NOT NULL,
    created_at TEXT, reviewed_at TEXT, reviewed_by TEXT, retired_at TEXT, warnings TEXT,
    PRIMARY KEY(id, version)
);
CREATE TABLE IF NOT EXISTS audit(id INTEGER PRIMARY KEY, ts TEXT, actor TEXT, action TEXT, detail TEXT);
CREATE TABLE IF NOT EXISTS answer_cache(key TEXT PRIMARY KEY, kb_version INTEGER, payload TEXT, created_at TEXT);
CREATE TABLE IF NOT EXISTS stats(
    day TEXT, intent TEXT, status TEXT, mode TEXT, n INTEGER DEFAULT 0, total_ms INTEGER DEFAULT 0,
    PRIMARY KEY(day, intent, status, mode)
);
"""


def connect(path: Path) -> sqlite3.Connection:
    path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(path), check_same_thread=False, isolation_level=None)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL")
    conn.execute("PRAGMA synchronous=NORMAL")
    conn.executescript(SCHEMA)
    return conn


def rebuild_fts(conn: sqlite3.Connection) -> None:
    conn.execute("INSERT INTO chunks_fts(chunks_fts) VALUES('rebuild')")


def get_meta(conn: sqlite3.Connection, key: str, default: str | None = None) -> str | None:
    row = conn.execute("SELECT value FROM meta WHERE key=?", (key,)).fetchone()
    return row["value"] if row else default


def set_meta(conn: sqlite3.Connection, key: str, value) -> None:
    conn.execute(
        "INSERT INTO meta(key, value) VALUES(?, ?) ON CONFLICT(key) DO UPDATE SET value=excluded.value",
        (key, str(value)),
    )
