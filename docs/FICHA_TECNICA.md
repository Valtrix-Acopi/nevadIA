# NevadIA · Ficha técnica (una página)

**Reto:** Guía de páramo sin señal (UTON · PNN Los Nevados). **Lema:** Donde termina la señal, comienza la inteligencia.

**Qué es.** Una **app móvil instalable** (Flutter/Dart) de interpretación ambiental para el recorrido norte (Brisas →
Aguacerales → Arenales → Lunares → Valle de las Tumbas). Funciona **en modo avión** una vez instalada y preparada.
Responde solo con los dos guiones de UTON, muestra **guion y página** con el pasaje resaltado y remite al personal
cuando falta evidencia, cuando los guiones difieren o cuando se pide información actual, de salud o de seguridad.

**Entrega.** APK Android de lanzamiento (arm64, 115,7 MB), sin permiso de INTERNET (único permiso declarado:
`DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`), sin WebView ni servidor local. Proyecto iOS preparado con la misma base
de código, **no compilado ni probado** (requiere macOS y Xcode). Existe además una versión de escritorio/quiosco
(Python) con el mismo motor, usada para la evaluación con jurado simulado.

**Cómo encuentra la evidencia (RAG léxico).** Búsqueda **BM25**: en escritorio, SQLite **FTS5** (`bm25`); en el
teléfono, una réplica en Dart del `bm25` de FTS5 sobre el índice exportado desde SQLite (pruebas doradas de paridad
con la versión Python), más cobertura ponderada por IDF. Raíces **Snowball en español**, sinónimos editables y un
**grafo de conocimiento curado** (estaciones, especies, procesos, relaciones con su cita). **No usa embeddings, ni
búsqueda vectorial, ni carga directa de PDF.**

**Modelo.** **Qwen3-1.7B Q4_K_M** (Apache 2.0, 1,1 GB) con llama.cpp: en el teléfono, dentro de la app (`llamadart`,
CPU); en escritorio, `llama-server`. Salida JSON con esquema. Sin modelo, la app entra en **Modo Lite** (exploración,
catálogo, grafo y respuestas literales con su página) y lo dice; nunca afirma usar un LLM cuando no lo hace.

**Cómo evita inventar (Guardián).** Políticas fijas para emergencias, salud, permisos, información actual, fuera de
tema e inyección → respuestas verificadas → registro de discrepancias → grafo → búsqueda con umbral de evidencia
(cobertura ≥ 0,6) → el modelo **solo redacta** con esa evidencia; cada oración se valida (respaldo ≥ 0,6, cifras,
nombres propios y afirmaciones inseguras) → abstención segura. **La cita la asigna el sistema**, no el modelo; si el
modelo falla, se muestra el texto literal del guion.

**Verificado en un celular real** (Motorola Edge 60 Fusion, Android 16, 7,2 GB de RAM, **modo avión**): modelo
cargado en 5,7–5,8 s; respuesta con IA local verificada en 15,96 s (primero aparece la evidencia, luego la
redacción), con cita «Guion zona norte · p. 2»; políticas y respuestas literales en 8–9 ms; paquete firmado aplicado,
retirado y paquete alterado rechazado; autorización de 24 h que vence y bloquea la app sola. Detalle en
[MOBILE.md](MOBILE.md).

**Evaluación del motor** (escritorio, Ryzen 7 5700U, `scripts/evaluate.py`, 33 preguntas tipo jurado, modelo real):

| Fidelidad (página esperada) | Citas reales en la página | Abstención/remisión correcta | Fugas inseguras | Casos correctos |
|---|---|---|---|---|
| 21/21 | 33/33 | 12/12 | 0 | **33/33** |

**Actualización sin recompilar.** UTON emite **paquetes `.nvpack` firmados con Ed25519** (`scripts/emitir_paquete_fichas.py`).
En el teléfono se verifica la firma con la clave pública incluida en la app, se aplican las fichas en SQLite, se
reindexa, sube la versión del conocimiento y se invalida la caché; un paquete de retiro las quita y uno alterado se
rechaza. La clave privada nunca está en la app. Flujo de «Gestión del conocimiento» y evaluación de la carga de PDF
en [ACTUALIZACION_CONOCIMIENTO.md](ACTUALIZACION_CONOCIMIENTO.md).

**Acceso y privacidad.** Autorización **anónima de 24 h** (`NV1.<carga>.<firma Ed25519>`), validada sin conexión,
sin renovación automática. Sin cuentas, nombres, analítica, telemetría, identificadores persistentes ni historial de
ubicación o conversaciones; preferencias y pasaporte solo en memoria. Geocerca implementada pero **desactivada** hasta
contar con el polígono oficial y la autorización de UTON. No es una protección inviolable (ver riesgos).

**Consumo (escritorio, medido en batería):** 0,0056 Wh de IA por consulta (0,042 Wh con pantalla y equipo). En el
teléfono no se midió el consumo.

**Límites abiertos.** iOS sin compilar; latencia del modelo ≈ 16 s en un teléfono de gama media; sin autenticación del
personal en el módulo de conocimiento (la protección es la firma); sustituir guiones completos requiere procesamiento
técnico y una nueva APK; sin reconocimiento de voz offline; archivos curados pendientes de aprobación editorial de UTON.
