"""Emisor de paquetes de fichas firmados para la app móvil (lo opera UTON, sin internet).

Un paquete `.nvpack` contiene fichas revisadas y/o retiros, firmado con la clave privada de UTON.
La app verifica la firma con la clave pública, lo aplica a su base SQLite y lo audita.
Se copia al teléfono por USB o Quick Share en: Android/data/co.uton.nevadia/files/actualizaciones/

Uso:
  python scripts/emitir_paquete_fichas.py demo                 # ficha de demostración (diapositiva 7 oficial)
  python scripts/emitir_paquete_fichas.py retirar <id>         # paquete que retira una ficha (reversión)
  python scripts/emitir_paquete_fichas.py ficha.json [...]     # fichas propias (formato de nevadia/cards.py)
  Añade --adb para copiarlo directamente al celular conectado.
"""
from __future__ import annotations

import base64
import json
import subprocess
import sys
import time
from pathlib import Path

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

ROOT = Path(__file__).resolve().parent.parent
KEY = ROOT / "issuer" / "uton_ed25519.key"
OUT = ROOT / "issuer" / "paquetes"
ADB = Path.home() / "AppData/Local/Android/Sdk/platform-tools/adb.exe"
DEVICE_DIR = "/sdcard/Android/data/co.uton.nevadia/files/actualizaciones/"

DEMO = {
    "id": "aguacerales-sendero", "version": 1, "titulo": "Permanecer en el sendero en Aguacerales",
    "estacion": "aguacerales", "tipo": "norma",
    "contenido": "En Aguacerales se debe permanecer en el sendero y evitar afectar la vegetación.",
    "fuente": {"documento": "Presentación oficial del reto «Guía de páramo sin señal» (UTON)", "detalle": "Diapositiva 7 · Aguacerales · Actuar"},
    "pregunta_prueba": "¿Puedo salir del sendero en Aguacerales?", "autor": "Personal UTON", "vigencia": {},
}


def b64u(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).decode().rstrip("=")


def build(cards: list[dict], retire: list[str]) -> Path:
    priv = Ed25519PrivateKey.from_private_bytes(KEY.read_bytes())
    payload = json.dumps({"v": 1, "kind": "nevadia-fichas", "issued": int(time.time()), "cards": cards, "retire": retire},
                         ensure_ascii=False, separators=(",", ":"))
    pack = {"payload": payload, "sig": b64u(priv.sign(payload.encode("utf-8")))}
    OUT.mkdir(parents=True, exist_ok=True)
    name = f"fichas-{time.strftime('%Y%m%d-%H%M%S')}.nvpack"
    path = OUT / name
    path.write_text(json.dumps(pack, ensure_ascii=False), encoding="utf-8")
    return path


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    args = [a for a in sys.argv[1:] if a != "--adb"]
    if not args:
        sys.exit(__doc__)
    if args[0] == "demo":
        path = build([DEMO], [])
    elif args[0] == "retirar":
        path = build([], args[1:])
    else:
        cards = [json.loads(Path(a).read_text(encoding="utf-8")) for a in args]
        for c in cards:
            c.setdefault("version", 1)
        path = build(cards, [])
    print("Paquete firmado:", path)
    if "--adb" in sys.argv:
        env = {"MSYS_NO_PATHCONV": "1"}
        subprocess.run([str(ADB), "shell", "mkdir", "-p", DEVICE_DIR], check=False)
        subprocess.run([str(ADB), "push", str(path), DEVICE_DIR + path.name], check=False)
        print("Copiado al teléfono en", DEVICE_DIR)
