#!/usr/bin/env bash
# NevadIA — arranque sin conexión en Linux / Raspberry Pi (kiosco con Chromium si está disponible).
set -euo pipefail
cd "$(dirname "$0")/.."
PY=.venv/bin/python
[ -x "$PY" ] || { echo "Falta .venv: ejecuta scripts/setup_online.sh con conexión o copia la carpeta desde la USB"; exit 1; }
[ -f data/build/nevadia.db ] || "$PY" -m nevadia.ingest
mkdir -p logs
"$PY" -m nevadia.server > logs/server.log 2>&1 &
for _ in $(seq 1 60); do curl -sf http://127.0.0.1:8000/api/status >/dev/null && break; sleep 0.5; done
if command -v chromium-browser >/dev/null; then chromium-browser --kiosk --noerrdialogs http://127.0.0.1:8000/ &
elif command -v chromium >/dev/null; then chromium --kiosk --noerrdialogs http://127.0.0.1:8000/ &
else echo "Abre http://127.0.0.1:8000/ en el navegador"; fi
