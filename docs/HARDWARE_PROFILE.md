# Perfil de hardware y entorno (medido el 26-nov-2026)

## Equipo de desarrollo y demostración

| Componente | Valor |
|---|---|
| Equipo | Lenovo 82LM (IdeaPad), Windows 11 Home 64 bits (10.0.26300) |
| CPU | AMD Ryzen 7 5700U, 8 núcleos / 16 hilos, AVX2 |
| GPU | AMD Radeon integrada (Vega), Vulkan disponible (memoria compartida) |
| RAM | 15,3 GB total (≈ 2,7 GB libres con las aplicaciones del equipo abiertas) |
| Disco | 476 GB (76 GB libres) |
| Batería | 46,3 Wh (telemetría WMI disponible) |

**La organización no informó aún el dispositivo de la estación.** Todo se diseñó para adaptarse: el perfil se elige
según RAM libre, GPU y batería, y los scripts de evaluación y energía permiten medir el equipo real.

## Herramientas encontradas y usadas

Python 3.10 (entorno aislado `.venv` con uv), Node 24 (no usado), Java 21, Git, Docker (no usado), FFmpeg (no usado),
Android SDK (sin NDK ni emuladores; no usado, ver contradicción C1), Microsoft Edge (modo aplicación/quiosco).
No había Flutter, Ollama ni llama.cpp; no había modelos GGUF locales.

Descargados mientras había conexión (no se descarga nada durante la demostración):
- llama.cpp `b12776` para Windows: CPU x64 (25 MB) y Vulkan x64 (39 MB).
- Qwen3-1.7B Q4_K_M (1,11 GB, Apache 2.0) — perfil estándar.
- Qwen3-4B-Instruct-2507 Q4_K_M (2,50 GB, Apache 2.0) — perfil calidad (opcional).

## Rendimiento del modelo (llama-bench, medido)

| Modelo | Backend | Lectura de prompt (512 t) | Generación (64 t) |
|---|---|---|---|
| Qwen3 1.7B Q4_K_M | CPU 8 hilos | 98 t/s | 24,9 t/s |
| Qwen3 1.7B Q4_K_M | Vulkan | **207 t/s** | 23,5 t/s |
| Qwen3 4B Instruct Q4_K_M | CPU 8 hilos | 35 t/s | 10,3 t/s |
| Qwen3 4B Instruct Q4_K_M | Vulkan | 80 t/s | 9,9 t/s |

Decisión: perfil **estándar = Qwen3 1.7B en Vulkan** (respaldo automático en CPU). El 4B mejora la redacción, pero
cuesta 2,5 veces más tiempo por respuesta en este equipo.

## Rendimiento de NevadIA (evaluación real, `docs/RESULTADOS_EVALUACION.md`)

| Métrica | Valor |
|---|---|
| Arranque del motor + carga del modelo | 3,3 s (modelo 3,0 s con caché del sistema; 11,5 s en el primer arranque en frío) |
| Respuesta literal inmediata (evento de evidencia) | < 100 ms |
| Respuesta con IA verificada, p50 / p95 | 6,1 s / 7,5 s conectado a la red (17,6 t/s); 6,9 s / 9,9 s en batería (15,2 t/s, ahorro de energía de Windows; corrida final de RESULTADOS_EVALUACION) |
| Respuestas por política, grafo o discrepancia, p50 | 5 ms |
| Velocidad de generación | 17,6 tokens/s conectado · 15,2 tokens/s en batería |
| RAM pico de `llama-server` (contexto 4096, Vulkan) | 2,4 GB |
| RAM del proceso NevadIA | 70 MB |
| Disco: modelo / llama.cpp / base y páginas / web | 1.107 / 111 / 8 / 0,1 MB |
| Energía (ver ENERGIA_Y_COSTOS) | +3,3 W sobre reposo al responder; 0,0056 Wh por consulta atribuibles a la IA |
