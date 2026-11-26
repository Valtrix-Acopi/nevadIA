"""Operación sin internet, API local, PIN del personal y perfiles adaptativos."""
import re
import socket
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent


def test_no_external_network_during_answers(engine, monkeypatch):
    """Cualquier intento de conexión fuera de 127.0.0.1 hace fallar la prueba."""
    real_connect = socket.socket.connect

    def guarded(self, address):
        host = address[0] if isinstance(address, tuple) else address
        if host not in ("127.0.0.1", "localhost", "::1"):
            raise AssertionError(f"conexión externa bloqueada: {address}")
        return real_connect(self, address)

    monkeypatch.setattr(socket.socket, "connect", guarded)
    monkeypatch.setattr(socket, "getaddrinfo", lambda *a, **k: (_ for _ in ()).throw(AssertionError("DNS bloqueado")))
    for q in ("¿Qué es el páramo?", "¿Qué significa Kumanday?", "¿Cuál es la alerta del volcán hoy?",
              "¿Qué animales hay en Lunares?", "¿Por qué debemos evitar pisar las dunas?"):
        assert engine.ask(q, use_llm=False, use_cache=False)["status"]
    assert engine.explore(["agua"])["stops"]


def test_web_assets_have_no_external_resources():
    allowed = {"http://www.w3.org/2000/svg"}  # identificador de espacio de nombres, no es una descarga
    for f in (ROOT / "web").glob("*.*"):
        if f.suffix not in (".html", ".js", ".css", ".svg"):
            continue
        urls = set(re.findall(r"https?://[^\s\"')]+", f.read_text(encoding="utf-8")))
        assert urls <= allowed, f"{f.name} referencia recursos externos: {urls - allowed}"


@pytest.fixture(scope="module")
def client():
    from fastapi.testclient import TestClient
    from nevadia import server
    with TestClient(server.app) as c:
        yield c


def test_api_status_and_csp(client):
    r = client.get("/api/status")
    assert r.status_code == 200 and r.json()["offline"] is True
    csp = r.headers["content-security-policy"]
    assert "default-src 'self'" in csp and "connect-src 'self'" in csp


def test_api_ask_stream_and_sync(client):
    r = client.post("/api/ask/sync", json={"question": "¿Qué son las estrías glaciares?"})
    assert r.status_code == 200 and r.json()["citations"]
    with client.stream("POST", "/api/ask", json={"question": "¿Qué son las estrías glaciares?"}) as s:
        events = [line for line in s.iter_lines() if line.strip()]
    assert events and '"final"' in events[-1]


def test_admin_requires_pin(client):
    assert client.get("/api/admin/fichas").status_code == 401
    assert client.get("/api/admin/fichas", headers={"X-Admin-Pin": "0000"}).status_code == 401
    assert client.get("/api/admin/fichas", headers={"X-Admin-Pin": "2468"}).status_code == 200


def test_adaptive_profiles():
    from nevadia import adaptive, config
    s = config.load_settings()
    s["llm"]["enabled"] = True
    hw = {"ram_free_gb": 8.0, "vulkan": False, "battery": {"percent": 80, "plugged": True}}
    assert adaptive.select(s, hw)["profile"] in ("estandar", "lite")
    assert adaptive.select(s, dict(hw, battery={"percent": 5, "plugged": False}))["profile"] == "lite"
    assert adaptive.select(s, dict(hw, ram_free_gb=0.5))["profile"] == "lite"
