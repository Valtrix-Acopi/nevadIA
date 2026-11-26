"""NevadIA Core: modelo de lenguaje local (llama.cpp `llama-server`) en 127.0.0.1.

El servidor se lanza como subproceso, escucha solo en la interfaz local y se consulta
con salida JSON restringida por esquema (gramática), de modo que el modelo solo puede
citar los fragmentos que se le entregaron.
"""
from __future__ import annotations

import atexit
import json
import os
import subprocess
import sys
import threading
import time
from pathlib import Path

import httpx

from . import config


class LocalLLM:
    def __init__(self, model_file: Path, backend: str, settings: dict, log_path: Path | None = None):
        self.model_file = Path(model_file)
        self.backend = backend                      # "vulkan" | "cpu"
        self.settings = settings
        self.port = int(settings.get("port", 8081))
        self.base = f"http://127.0.0.1:{self.port}"
        self.proc: subprocess.Popen | None = None
        self.ready = False
        self.error: str | None = None
        self.load_seconds: float | None = None
        self.log_path = log_path or (config.LOGS_DIR / "llama-server.log")
        self._lock = threading.Lock()               # una generación a la vez (equipo limitado)
        self._client = httpx.Client(timeout=float(settings.get("timeout_s", 90)))
        atexit.register(self.stop)

    # ---------------------------------------------------------------- proceso
    def _binary(self, backend: str) -> Path:
        exe = "llama-server.exe" if os.name == "nt" else "llama-server"
        return config.RUNTIME_DIR / f"llama-{backend}" / exe

    def _command(self, backend: str) -> list[str]:
        threads = int(self.settings.get("threads", 0)) or max(2, (os.cpu_count() or 4) // 2)
        cmd = [
            str(self._binary(backend)), "-m", str(self.model_file),
            "--host", "127.0.0.1", "--port", str(self.port),
            "-c", str(self.settings.get("ctx_size", 4096)), "-np", "1",
            "-t", str(threads), "--no-webui", "--jinja", "--reasoning", "off",
        ]
        if backend == "vulkan":
            cmd += ["-ngl", "99"]
        else:
            cmd += ["-ngl", "0"]
        return cmd

    def start(self, wait: bool = True) -> bool:
        if not self.model_file.exists():
            self.error = f"Modelo no encontrado: {self.model_file.name}"
            return False
        order = [self.backend] + (["cpu"] if self.backend != "cpu" else [])
        for backend in order:
            if not self._binary(backend).exists():
                continue
            self.backend = backend
            self.log_path.parent.mkdir(parents=True, exist_ok=True)
            log = open(self.log_path, "w", encoding="utf-8", errors="replace")
            flags = subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
            t0 = time.time()
            self.proc = subprocess.Popen(self._command(backend), stdout=log, stderr=subprocess.STDOUT,
                                         creationflags=flags, cwd=str(self._binary(backend).parent))
            if not wait:
                threading.Thread(target=self._wait_ready, args=(t0,), daemon=True).start()
                return True
            if self._wait_ready(t0):
                return True
            self.stop()
        if not self.error:
            self.error = "No fue posible iniciar llama-server"
        return False

    def _wait_ready(self, t0: float, timeout: float = 180) -> bool:
        while time.time() - t0 < timeout:
            if self.proc and self.proc.poll() is not None:
                self.error = f"llama-server terminó (código {self.proc.returncode}); ver {self.log_path.name}"
                return False
            try:
                r = self._client.get(self.base + "/health", timeout=2)
                if r.status_code == 200:
                    self.load_seconds = round(time.time() - t0, 2)
                    self.ready = True
                    self.error = None
                    return True
            except httpx.HTTPError:
                pass
            time.sleep(0.25)
        self.error = "Tiempo de espera agotado al cargar el modelo"
        return False

    def alive(self) -> bool:
        return bool(self.proc and self.proc.poll() is None and self.ready)

    def stop(self) -> None:
        if self.proc and self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                self.proc.kill()
        self.ready = False

    def rss_mb(self) -> float | None:
        try:
            import psutil
            return round(psutil.Process(self.proc.pid).memory_info().rss / 1e6, 1) if self.proc else None
        except Exception:
            return None

    # --------------------------------------------------------------- consulta
    def chat_json(self, system: str, user: str, schema: dict, max_tokens: int = 260,
                  temperature: float = 0.1) -> tuple[dict | None, dict]:
        """Devuelve (objeto JSON | None, métricas). Nunca lanza excepción hacia el motor."""
        if not self.alive():
            return None, {"error": self.error or "modelo no disponible"}
        body = {
            "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}],
            "temperature": temperature,
            "top_p": 0.9,
            "max_tokens": max_tokens,
            "cache_prompt": True,
            "response_format": {"type": "json_schema", "json_schema": {"name": "respuesta", "schema": schema}},
            "chat_template_kwargs": {"enable_thinking": False},
        }
        t0 = time.perf_counter()
        with self._lock:
            try:
                r = self._client.post(self.base + "/v1/chat/completions", json=body)
                r.raise_for_status()
                data = r.json()
            except Exception as exc:  # red local caída, timeout, etc.
                return None, {"error": f"{type(exc).__name__}: {exc}"}
        ms = round((time.perf_counter() - t0) * 1000)
        timings = data.get("timings", {}) or {}
        metrics = {
            "total_ms": ms,
            "prompt_tokens": timings.get("prompt_n"),
            "prompt_ms": round(timings.get("prompt_ms", 0)),
            "gen_tokens": timings.get("predicted_n"),
            "gen_ms": round(timings.get("predicted_ms", 0)),
            "gen_tps": round(timings.get("predicted_per_second", 0), 1),
            "cached_tokens": timings.get("cache_n"),
        }
        try:
            content = data["choices"][0]["message"]["content"]
            return json.loads(content), metrics
        except Exception as exc:
            metrics["error"] = f"JSON inválido: {exc}"
            return None, metrics


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    s = config.load_settings()["llm"]
    m = config.MODELS_DIR / config.load_settings()["models"]["estandar"]["file"]
    llm = LocalLLM(m, "vulkan", s)
    print("start:", llm.start(), llm.backend, llm.load_seconds, llm.error)
    schema = {"type": "object", "properties": {"saludo": {"type": "string"}}, "required": ["saludo"]}
    print(llm.chat_json("Responde en JSON.", "Saluda en una frase corta en español.", schema))
    llm.stop()
