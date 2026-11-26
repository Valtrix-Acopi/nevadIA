"""NevadIA Adaptive: detecta las capacidades reales del equipo y elige el perfil de ejecución.

Perfiles: calidad (Qwen3 4B), estandar (Qwen3 1.7B), lite (sin modelo generativo: respuestas
extractivas literales). El perfil cambia la redacción, nunca las fuentes ni las políticas.
"""
from __future__ import annotations

import os
import platform
from pathlib import Path

import psutil

from . import config


def _vulkan_loader() -> bool:
    if os.name == "nt":
        return Path(os.environ.get("SystemRoot", r"C:\Windows"), "System32", "vulkan-1.dll").exists()
    return any(Path(p).exists() for p in (
        "/usr/lib/x86_64-linux-gnu/libvulkan.so.1", "/usr/lib/aarch64-linux-gnu/libvulkan.so.1", "/usr/lib/libvulkan.so.1"))


def detect() -> dict:
    vm = psutil.virtual_memory()
    battery = None
    try:
        b = psutil.sensors_battery()
        if b:
            battery = {"percent": round(b.percent), "plugged": bool(b.power_plugged)}
    except Exception:
        pass
    return {
        "os": platform.platform(),
        "machine": platform.machine(),
        "cpu": platform.processor(),
        "cores_physical": psutil.cpu_count(logical=False),
        "cores_logical": psutil.cpu_count(),
        "ram_total_gb": round(vm.total / 1e9, 2),
        "ram_free_gb": round(vm.available / 1e9, 2),
        "battery": battery,
        "vulkan": (config.RUNTIME_DIR / "llama-vulkan").exists() and _vulkan_loader(),
    }


def select(settings: dict, hw: dict) -> dict:
    llm_cfg, models = settings["llm"], settings["models"]
    reasons: list[str] = []
    lite = {"profile": "lite", "model_file": None, "model_label": "Sin modelo generativo (extractivo)", "backend": None}
    if not llm_cfg.get("enabled", True):
        return {**lite, "reasons": ["modelo deshabilitado en la configuración"]}
    forced = llm_cfg.get("profile", "auto")
    if forced == "lite":
        return {**lite, "reasons": ["perfil lite forzado en la configuración"]}
    batt = hw.get("battery")
    threshold = settings.get("energy", {}).get("lite_below_battery_percent", 15)
    if forced == "auto" and batt and not batt["plugged"] and batt["percent"] < threshold:
        return {**lite, "reasons": [f"batería por debajo de {threshold}%: modo ahorro"]}
    candidates = ["calidad", "estandar"] if forced == "calidad" else ["estandar", "calidad"]
    for name in candidates:
        m = models[name]
        path = config.MODELS_DIR / m["file"]
        if not path.exists():
            reasons.append(f"{name}: falta {m['file']}")
            continue
        if forced == "auto" and hw["ram_free_gb"] < m["min_free_ram_gb"]:
            reasons.append(f"{name}: RAM libre {hw['ram_free_gb']} GB < {m['min_free_ram_gb']} GB")
            continue
        backend = llm_cfg.get("backend", "auto")
        if backend == "auto":
            backend = "vulkan" if hw["vulkan"] else "cpu"
        return {"profile": name, "model_file": str(path), "model_label": m["label"], "backend": backend,
                "reasons": reasons or [f"perfil {name} seleccionado"]}
    return {**lite, "reasons": reasons or ["sin modelo disponible"]}
