# NevadIA — Guía de páramo sin señal

**Donde termina la señal, comienza la inteligencia.**

NevadIA es un asistente de interpretación ambiental para las estaciones del recorrido norte del PNN Los Nevados
(Brisas → Aguacerales → Arenales → Lunares/Valle Lunar → Valle de las Tumbas). Funciona **100 % sin conexión**
en el dispositivo de la estación, con un **modelo de lenguaje local** (Qwen3 1.7B, llama.cpp), y responde **solo** con
el contenido de los dos guiones de UTON, mostrando el **guion y la página** que respaldan cada respuesta, con el pasaje
resaltado sobre la página original. Si no hay evidencia, si los guiones se contradicen o si se requiere información
actual (alertas, clima, accesos, salud), lo dice y remite al guía o al personal.

> No reemplaza a los guías: apoya su labor con información revisada.

## Producto principal: app móvil (Android · iOS)

**`NevadIA.apk`** — app Flutter instalable que funciona en **modo avión** una vez instalada y preparada: base
SQLite con los guiones, motor de evidencia y Guardián en Dart, modelo local Qwen3 1.7B con llama.cpp dentro de la
app, autorización anónima de 24 horas validada con Ed25519 y diseño basado en el prototipo de Lovable.
Sin servidor, sin WebView y **sin permiso de INTERNET**. Detalles en [docs/MOBILE.md](docs/MOBILE.md).
Actualización del conocimiento con paquetes firmados y evaluación de la carga de PDF en
[docs/ACTUALIZACION_CONOCIMIENTO.md](docs/ACTUALIZACION_CONOCIMIENTO.md).

```powershell
adb install -r NevadIA.apk                                                         # instalar
adb push models\Qwen3-1.7B-Q4_K_M.gguf /sdcard/Android/data/co.uton.nevadia/files/models/   # preparar el modelo (una vez)
.venv\Scripts\python.exe scripts\emitir_autorizacion.py --adb                    # emitir y abrir una autorización de 24 h
.venv\Scripts\python.exe scripts\emitir_paquete_fichas.py demo --adb             # actualización de contenido firmada
```

Compilar: `cd mobile && flutter pub get && flutter test && flutter build apk --release --target-platform android-arm64`.
iOS: proyecto preparado con la misma base de código; **no compilado** (requiere macOS, Xcode y firma de Apple).

La versión de escritorio (servidor local + navegador, abajo) se conserva como herramienta del personal, banco de
pruebas del motor y modo quiosco para estaciones.

## Qué hace (y cómo lo demuestra)

| Requisito del reto | Cómo lo cumple NevadIA |
|---|---|
| 100 % sin conexión, modelo local en el dispositivo | Servidor en `127.0.0.1`, `llama-server` local (Vulkan/CPU), interfaz sin recursos externos (CSP `default-src 'self'`) y prueba que bloquea toda conexión externa |
| Responder con los guiones y citar guion + página | Búsqueda en fragmentos que nunca cruzan páginas; la cita la asigna el sistema, no el modelo; visor con la página real y el pasaje resaltado |
| Reconocer límites y no inventar seguridad | Guardián con políticas deterministas (emergencia, salud, información actual, permisos, fuera de tema, inyección), umbral de evidencia y validación de cada oración generada |
| Contradicciones entre guiones | Registro de discrepancias (Kumanday, víctimas de 1985, área glaciar, especies de frailejón): muestra ambas versiones con su página |
| Actualización sin tocar código | Fichas revisadas: propuesta → aprobación → comprobación automática → nueva versión del conocimiento → caché invalidada → reversión |
| Viable en estación con energía autónoma | Perfil adaptativo (estándar / calidad / lite sin modelo por batería baja), medición real con la batería (`scripts/measure_energy.py`) |
| Visitantes de todas las edades | Botones grandes, letra ampliable, alto contraste, modo niños, voz local (Windows), respuestas breves con «Ampliar» |

## Inicio rápido (sin internet)

Requisitos ya incluidos en la carpeta de entrega (memoria USB): `.venv/`, `runtime/` (llama.cpp), `models/` (GGUF),
`contexto/` (los dos PDF oficiales) y `data/build/` (base generada).

```powershell
powershell -ExecutionPolicy Bypass -File scripts\start.ps1          # abre NevadIA en una ventana de aplicación
powershell -ExecutionPolicy Bypass -File scripts\start.ps1 -Kiosk   # pantalla completa para la estación
```

Manual: `.venv\Scripts\python.exe -m nevadia.server` y abrir <http://127.0.0.1:8000>.
En Linux/Raspberry Pi: `scripts/start.sh`.

### Preparación (una sola vez, con conexión)

```powershell
powershell -ExecutionPolicy Bypass -File scripts\setup_online.ps1           # dependencias, llama.cpp, modelo 1.7B, base
powershell -ExecutionPolicy Bypass -File scripts\setup_online.ps1 -Quality  # además el modelo 4B (perfil calidad)
```

Coloca los dos PDF oficiales en `contexto/` antes de construir la base (`python -m nevadia.ingest`).
El repositorio no incluye el contenido oficial ni los modelos (uso exclusivo del reto / tamaño).

## Demostración

Guion completo en [docs/DEMO.md](docs/DEMO.md). Atajo: en la pantalla de inicio, los botones naranjas
«Pon a prueba sus límites» lanzan las consultas de abstención y seguridad. Enlace directo de una pregunta:
`http://127.0.0.1:8000/?pregunta=¿Por qué se fracturan las rocas en Lunares?&estacion=lunares&ver=1`.

**Panel del personal:** «Personal del parque» → PIN de demostración `2468` (cambiar `admin.pin_sha256` en
`config/settings.json` para uso real). Botón «Llenar con ficha de demostración» → Proponer → Revisar y aprobar →
la pregunta «¿Puedo salir del sendero en Aguacerales?» pasa de abstención a respuesta citando la ficha → Retirar la
revierte. También se pueden dejar fichas `.json` en `data/fichas/entrantes/` (p. ej. desde una USB).

## Pruebas y mediciones

```powershell
.venv\Scripts\python.exe -m pytest -q          # 199 pruebas (sin modelo, deterministas): citas, Guardián, casos del reto, fichas, sin red, API
.venv\Scripts\python.exe scripts\evaluate.py   # 33 preguntas tipo jurado con el modelo real -> docs/RESULTADOS_EVALUACION.md
.venv\Scripts\python.exe scripts\measure_energy.py   # consumo real con batería (desconectar el cargador)
```

## Estructura

```
nevadia/            motor: ingest, knowledge (FTS5+grafo), guardian, llm (llama-server), engine (cascada), cards (fichas), adaptive, server
data/curated/       conocimiento curado con cita textual y página: estaciones, grafo, discrepancias, políticas, FAQ, sinónimos
data/build/         base SQLite + imágenes de página (generadas)
web/                interfaz (HTML/CSS/JS sin dependencias)
scripts/            setup_online, start, evaluate, measure_energy
tests/              pruebas automatizadas
docs/               requisitos, arquitectura, hardware, riesgos, ficha técnica, pitch, demo, resultados
```

## Documentación

[Requisitos](docs/REQUIREMENTS.md) · [Arquitectura y datos](docs/ARCHITECTURE.md) · [Plan](docs/IMPLEMENTATION_PLAN.md) ·
[Hardware](docs/HARDWARE_PROFILE.md) · [Riesgos y límites](docs/RISK_REGISTER.md) · [Ficha técnica (1 página)](docs/FICHA_TECNICA.md) ·
[Energía y costos](docs/ENERGIA_Y_COSTOS.md) · [Resultados](docs/RESULTADOS_EVALUACION.md) · [Pitch](docs/PITCH.md) · [Demo](docs/DEMO.md) ·
[App móvil](docs/MOBILE.md) · [Actualización del conocimiento](docs/ACTUALIZACION_CONOCIMIENTO.md)

## Créditos y licencias

Modelo: Qwen3 (Apache 2.0). Motor de inferencia: llama.cpp (MIT). PyMuPDF (AGPL), FastAPI, Uvicorn, Pydantic,
snowballstemmer, psutil, httpx. Contenido: Guion Ecoturístico UTON 2024 y Guion turístico zona norte, usados
exclusivamente para el reto.
