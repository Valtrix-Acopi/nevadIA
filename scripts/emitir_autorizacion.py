"""Emisor de autorizaciones anónimas de 24 horas (lo opera UTON en la taquilla de Brisas, sin internet).

Formato:  NV1.<carga útil base64url>.<firma Ed25519 base64url>
Carga útil: {"v":1, "iat":<emisión, epoch s>, "exp":<iat+86400>, "n":<nonce aleatorio>, "z":"pnn-nevados-norte"}
No contiene datos personales. La app valida la firma con la clave pública y bloquea al vencer.

Uso:
  python scripts/emitir_autorizacion.py                 # autorización desde ahora (24 h)
  python scripts/emitir_autorizacion.py --vencida       # una autorización ya vencida (para probar el bloqueo)
  python scripts/emitir_autorizacion.py --vence-en 3    # emitida hace casi 24 h: vigente 3 minutos más (ver el bloqueo en vivo)
  python scripts/emitir_autorizacion.py --adb           # además la abre en el celular conectado (enlace nevadia://)
"""
from __future__ import annotations

import base64
import json
import secrets
import subprocess
import sys
import time
from pathlib import Path

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

ROOT = Path(__file__).resolve().parent.parent
KEY = ROOT / "issuer" / "uton_ed25519.key"
ADB = Path.home() / "AppData/Local/Android/Sdk/platform-tools/adb.exe"


def b64u(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).decode().rstrip("=")


def issue(iat: int | None = None, hours: int = 24) -> str:
    priv = Ed25519PrivateKey.from_private_bytes(KEY.read_bytes())
    iat = int(time.time()) if iat is None else iat
    payload = {"v": 1, "iat": iat, "exp": iat + hours * 3600, "n": secrets.token_hex(6), "z": "pnn-nevados-norte"}
    body = "NV1." + b64u(json.dumps(payload, separators=(",", ":")).encode())
    return body + "." + b64u(priv.sign(body.encode()))


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if not KEY.exists():
        sys.exit("Falta issuer/uton_ed25519.key: ejecuta primero python mobile/tool/export_assets.py")
    iat = None
    if "--vencida" in sys.argv:
        iat = int(time.time()) - 25 * 3600
    elif "--vence-en" in sys.argv:  # la vigencia sigue siendo exactamente 24 h; solo cambia cuándo se emitió
        minutes = int(sys.argv[sys.argv.index("--vence-en") + 1])
        iat = int(time.time()) - 24 * 3600 + minutes * 60
    token = issue(iat)
    print(token)
    if "--adb" in sys.argv:
        uri = f"nevadia://activar?t={token}"
        subprocess.run([str(ADB), "shell", "am", "start", "-a", "android.intent.action.VIEW", "-d", f"'{uri}'",
                        "co.uton.nevadia"], check=False)
