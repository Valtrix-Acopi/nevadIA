# Arquitectura técnica

## Vista general

```
 Visitante (pantalla táctil de la estación)                      Personal de UTON (PIN)
        │  navegador local · CSP default-src 'self'                       │
        ▼                                                                 ▼
 ┌──────────────────────────── NevadIA Server (FastAPI · 127.0.0.1:8000) ─────────────────────────────┐
 │  /api/ask (NDJSON: evidencia → respuesta)   /api/explore   /api/identify   /api/page   /api/admin/* │
 └────────────────────────────────────────────┬───────────────────────────────────────────────────────┘
                                              ▼
 ┌──────────────────────────── NevadIA Core · orquestador (engine.py) ────────────────────────────────┐
 │ 0 Guardián: políticas deterministas  (emergencia · inyección · salud · información actual · permisos)│
 │ 1 Respuestas verificadas (FAQ) + caché por versión del conocimiento                                 │
 │ 2 Registro de discrepancias entre guiones                                                          │
 │ 3 Grafo: estación ↔ especie/proceso (cada relación con página)                                      │
 │ 4 Búsqueda BM25 (SQLite FTS5) + cobertura ponderada por IDF → umbral de evidencia                    │
 │ 5 Modelo local: redacta SOLO con la evidencia (JSON con esquema) → validación oración por oración   │
 │ 6 Abstención segura + remisión al personal                                                          │
 └──────┬───────────────────────────────┬───────────────────────────────────────┬────────────────────┘
        ▼                               ▼                                       ▼
  Knowledge (SQLite)              llama-server (llama.cpp)                 Living Knowledge
  documentos · páginas ·          Qwen3 1.7B Q4_K_M · Vulkan/CPU            fichas versionadas ·
  fragmentos+coordenadas ·        solo 127.0.0.1 · caché de prompt          auditoría · reversión
  FTS5 · caché · estadísticas
```

## Módulos

| Módulo | Archivo | Responsabilidad |
|---|---|---|
| Ingesta | `nevadia/ingest.py` | PDF → páginas (texto + imagen 100 dpi) → fragmentos de ~75 palabras que **nunca cruzan páginas**, con sección, estación, tipo (científico, cultural, glosario, salud) y coordenadas de cada línea |
| Knowledge | `nevadia/knowledge.py` | Análisis de la pregunta (stopwords, raíces Snowball, sinónimos editables, corrección de digitación), BM25 en FTS5, cobertura ponderada por IDF, impulso por estación y por definición, oraciones literales, ubicación exacta del pasaje en el PDF (PyMuPDF) |
| Guardian | `nevadia/guardian.py` | Intención por reglas (`policies.json`), suficiencia de evidencia, discrepancias, validación de oraciones generadas (respaldo léxico ≥ 60 %, cifras, nombres propios, afirmaciones inseguras, niveles de alerta) |
| Core | `nevadia/engine.py` | Cascada, herramientas tipadas (inventario por estación, dónde se registra una especie, resumen de estación, experiencia, identificación), anotaciones (cultural, con fecha, salud, normativa), caché y métricas agregadas |
| LLM | `nevadia/llm.py` | Ciclo de vida de `llama-server` (Vulkan con respaldo en CPU), salida JSON con esquema (gramática), sin razonamiento oculto, una generación a la vez |
| Adaptive | `nevadia/adaptive.py` | Detecta RAM, núcleos, GPU Vulkan y batería; elige perfil `calidad` / `estandar` / `lite` |
| Living Knowledge | `nevadia/cards.py` | Fichas: validación, detección de cifras contradictorias, aprobación, indexación, versión, caché, reversión, importación desde USB, auditoría |
| Interfaz | `web/` | HTML/CSS/JS sin dependencias; estaciones, preguntas, visor de página con resaltado, explorador, identificación, fuentes, panel del personal, voz local |

## Por qué el modelo no puede inventar la fuente

1. El modelo recibe fragmentos numerados **sin** nombre de documento ni página.
2. Su salida está restringida por gramática a `{"suficiente": bool, "oraciones": [{"texto", "fragmento" ∈ {1..k}}]}`.
3. Cada oración se valida contra los fragmentos; la cita se **reasigna** al fragmento que mejor la respalda y su
   documento/página salen de los metadatos de la base, nunca del texto generado.
4. Si ninguna oración supera la validación, se muestra el **texto literal** del guion (fiel por construcción).
5. Las afirmaciones de seguridad, permisos, salud o estado actual nunca dependen del modelo.

## Modelo de datos (SQLite)

| Tabla | Contenido |
|---|---|
| `documents` | id, título, archivo, SHA-256, páginas, fecha de ingesta |
| `pages` | documento, página, tamaño, texto, imagen renderizada |
| `chunks` (+ `chunks_fts`) | fragmento, documento, página, estación, sección, tipo, dato con fecha, coordenadas, ficha de origen, raíces |
| `cards` | ficha, versión, estado (pendiente · aprobada · reemplazada · retirada), datos JSON, revisor, fechas, advertencias |
| `audit` | quién, qué y cuándo (ingesta, propuesta, aprobación, retiro) |
| `answer_cache` | respuesta verificada por (revisión del motor, pregunta normalizada, estación, detalle, nivel) y versión del conocimiento |
| `stats` | conteos diarios por intención, estado y modo (sin texto de preguntas) |
| `meta` | `kb_version`, fecha de construcción |

Conocimiento curado (editable, sin código), cada dato con **cita textual y página** verificadas por las pruebas:
`stations.json`, `graph.json` (24 entidades, 39 relaciones, 9 observaciones), `discrepancies.json`, `faq.json`,
`policies.json`, `synonyms.json`.

## Rendimiento

- Respuesta literal inmediata (evento `evidence` en < 100 ms) mientras el modelo redacta.
- Caché del prompt del sistema en `llama-server`, salida corta (≤ 2 oraciones, ~45 palabras).
- Carga del modelo al iniciar el servidor, en segundo plano; mientras tanto se responde con texto literal.
- Vulkan duplica la lectura del prompt en GPU integrada (207 vs 98 tokens/s con 1.7B); respaldo automático a CPU.
- Consultas SQL indexadas; búsqueda en 0–20 ms; respuestas por política, grafo o discrepancia en ~0–30 ms.

## Seguridad

- Servidor y modelo solo en 127.0.0.1; sin telemetría; CSP que impide cargar recursos externos.
- Panel del personal con PIN (hash SHA-256 en `config/settings.json`); toda acción auditada.
- Las instrucciones dentro de preguntas o documentos no cambian las políticas (regla `INYECCION` + reglas del prompt).
- Límite conocido: quien tenga acceso físico y de administrador al equipo puede modificar archivos; se recomienda
  modo quiosco del sistema operativo y cuenta sin privilegios.
