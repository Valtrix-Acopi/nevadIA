"""Medición REAL del consumo con la telemetría de la batería (Windows, WMI BatteryStatus).

Requiere el equipo DESCONECTADO del cargador (si no, la tasa de descarga es 0 y no se mide nada).
Fases:
  1. reposo sin modelo generativo (perfil lite)
  2. reposo con el modelo cargado
  3. consultas continuas con el modelo (preguntas de estación, sin caché)
Escribe docs/medicion_energia.json. Las proyecciones solares se calculan aparte, como estimación.

Uso:  python scripts/measure_energy.py [segundos_reposo=45]
"""
from __future__ import annotations

import json
import statistics
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
sys.stdout.reconfigure(encoding="utf-8")

PS_LOOP = ("while ($true) { $b = Get-CimInstance -Namespace root\\wmi -ClassName BatteryStatus; "
           "Write-Output (\"{0},{1},{2},{3}\" -f [DateTimeOffset]::Now.ToUnixTimeMilliseconds(), $b.DischargeRate, "
           "$b.PowerOnline, $b.RemainingCapacity); Start-Sleep -Milliseconds 1000 }")
QUESTIONS = [
    ("¿Qué papel cumple el frailejón en este lugar?", "aguacerales"),
    ("¿Por qué debemos evitar pisar las dunas?", "arenales"),
    ("¿Qué proceso explica las fracturas y cuál explica el color?", "lunares"),
    ("¿Por qué se fracturan las rocas en Lunares?", None),
    ("¿De dónde sale la arena de las dunas?", "arenales"),
    ("¿Qué son las estrías glaciares?", None),
    ("¿Cómo atrapa el agua el páramo?", "aguacerales"),
    ("¿Por qué se llama Aguacerales?", None),
]


class Sampler:
    def __init__(self):
        self.samples = []   # (t_ms, mW, online, mWh)
        self.phase = None
        self.proc = subprocess.Popen(["powershell", "-NoProfile", "-Command", PS_LOOP], stdout=subprocess.PIPE,
                                     text=True, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        for line in self.proc.stdout:
            try:
                t, rate, online, cap = line.strip().split(",")
                self.samples.append((int(t), int(rate), online.strip().lower() == "true", int(cap), self.phase))
            except ValueError:
                continue

    def window(self, phase):
        return [s for s in self.samples if s[4] == phase]

    def stop(self):
        self.proc.kill()


def summarize(sampler, phase):
    w = sampler.window(phase)
    rates = [s[1] / 1000 for s in w if not s[2]]
    return {"muestras": len(rates), "w_promedio": round(statistics.mean(rates), 2) if rates else None,
            "w_max": round(max(rates), 2) if rates else None,
            "mwh_bateria_inicio_fin": (w[0][3], w[-1][3]) if w else None}


def main():
    idle_s = int(sys.argv[1]) if len(sys.argv) > 1 else 45
    sampler = Sampler()
    for _ in range(40):                      # PowerShell tarda unos segundos en entregar la primera muestra
        if sampler.samples:
            break
        time.sleep(0.5)
    if not sampler.samples:
        sampler.stop()
        print("No se pudo leer la telemetría de la batería (WMI BatteryStatus).")
        sys.exit(3)
    if sampler.samples[-1][2]:
        sampler.stop()
        print("El equipo está conectado al cargador: desconéctalo y vuelve a ejecutar. No se inventan mediciones.")
        sys.exit(2)
    from nevadia import config
    from nevadia.engine import Engine
    result = {"fecha": time.strftime("%Y-%m-%d %H:%M"), "nota": "Medición del equipo completo (incluye pantalla) con la batería."}

    settings = config.load_settings()
    settings["llm"]["enabled"] = False
    lite = Engine(settings=settings, start_llm=False)
    print(f"Fase 1: reposo sin modelo ({idle_s} s)…")
    sampler.phase = "reposo_sin_modelo"; time.sleep(idle_s); sampler.phase = None
    result["reposo_sin_modelo"] = summarize(sampler, "reposo_sin_modelo")
    lite.shutdown()

    engine = Engine(start_llm=True, wait_llm=True)
    print(f"Fase 2: reposo con el modelo cargado ({idle_s} s)…")
    sampler.phase = "reposo_con_modelo"; time.sleep(idle_s); sampler.phase = None
    result["reposo_con_modelo"] = summarize(sampler, "reposo_con_modelo")

    print("Fase 3: consultas continuas…")
    sampler.phase = "consultas"
    t0 = time.time()
    for q, st in QUESTIONS:
        engine.ask(q, st, use_cache=False)
    dur = time.time() - t0
    sampler.phase = None
    time.sleep(2)
    cons = summarize(sampler, "consultas")
    cons["consultas"] = len(QUESTIONS)
    cons["duracion_s"] = round(dur, 1)
    cons["s_por_consulta"] = round(dur / len(QUESTIONS), 2)
    if cons["w_promedio"]:
        cons["wh_por_consulta"] = round(cons["w_promedio"] * dur / 3600 / len(QUESTIONS), 4)
    result["consultas"] = cons
    engine.shutdown()
    sampler.stop()
    out = ROOT / "docs" / "medicion_energia.json"
    out.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
