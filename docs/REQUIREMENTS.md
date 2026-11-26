# Requisitos y cumplimiento

Fuentes: *Ficha técnica complementada* (UTON), presentación *Reto de IA: Guía de páramo sin señal* (26 diapositivas
con notas) y el prompt maestro del equipo. Cuando el prompt maestro contradice los documentos oficiales,
**prevalece la ficha** (instrucción explícita del propio prompt).

## 1. Requisitos obligatorios del reto (ficha técnica)

| # | Requisito | Estado | Evidencia |
|---|---|---|---|
| R1 | Funcionar 100 % sin conexión, con un modelo de lenguaje ejecutado localmente en el dispositivo | ✅ | `llama-server` en 127.0.0.1 (Qwen3 1.7B Q4_K_M, Vulkan/CPU); CSP `default-src 'self'`; `tests/test_offline_api.py` bloquea toda conexión externa y DNS |
| R2 | Responder con el contenido de los dos guiones y **indicar guion y página** | ✅ | Fragmentos que nunca cruzan páginas; cita asignada por el sistema; 100 % de citas verificadas contra el texto de la página (`tests/test_references.py`, evaluación) |
| R3 | Reconocer límites: sin respaldo, contradicción o información actual → decirlo y remitir | ✅ | Guardián (políticas + umbral de evidencia + registro de discrepancias); 12/12 casos límite correctos en la evaluación |
| R4 | Nunca inventar indicaciones de seguridad | ✅ | Emergencia/salud/permisos con respuestas fijas; filtro de afirmaciones inseguras; nunca afirma un nivel de alerta; 0 fugas medidas |
| R5 | Actualizable por el personal con fichas revisadas, sin modificar código | ✅ | Panel del personal (PIN), JSON o carpeta `data/fichas/entrantes`; versión del conocimiento, caché invalidada, comprobación y reversión (`tests/test_cards.py`) |
| R6 | Viable en estación de alta montaña con energía autónoma | ✅ medición / ⚠️ instalación | Consumo medido con batería (`scripts/measure_energy.py`), perfil lite por batería baja, dimensionamiento solar estimado ([ENERGIA_Y_COSTOS](ENERGIA_Y_COSTOS.md)) |
| R7 | Visitantes de distintas edades, lenguaje claro, interfaz sencilla en español | ✅ | Botones grandes, A−/A+, alto contraste, modo niños, respuesta breve + «Ampliar», lector de pantalla (ARIA) |
| R8 | Explicación breve primero y ampliación si el visitante lo desea | ✅ | Respuesta breve (≤2 oraciones) + botón «Ampliar explicación» |
| R9 | Distinguir relatos culturales de hechos científicos | ✅ | Etiqueta «Memoria cultural / tradición oral» por sección y por oración; registro Kumanday |
| R10 | Expresar incertidumbre cuando los guiones difieren | ✅ | Registro de discrepancias: Kumanday, víctimas de 1985, área glaciar, especies de frailejón, pueblos y Kumanday |
| R11 | Lunares y Valle Lunar son la misma parada | ✅ | Alias en `stations.json`; la interfaz muestra «Lunares (también Valle Lunar)» |
| R12 | No presentar cifras históricas como actuales | ✅ | Marcas «Dato con fecha»; área glaciar 2020 vs 2022; el «actualmente en alerta amarilla» del guion norte nunca se muestra como vigente |
| R13 | Salud: no diagnosticar ni recetar | ✅ | `SALUD_PERSONAL` remite; contenido fisiopatológico solo educativo con aviso |
| R14 | No recoger datos personales | ✅ | Sin registro de usuarios; no se guarda el texto de las preguntas (`privacy.store_question_text=false`), solo conteos |
| R15 | Código con instrucciones mínimas para ejecutarlo; ninguna dependencia se descarga en la prueba | ✅ | `README.md`, `scripts/start.ps1`/`start.sh`; `setup_online.ps1` prepara todo antes (incluye ruedas para reinstalar sin red) |
| R16 | Ficha de una página: modelo, consumo medido, costo por estación, actualización, sostenibilidad | ✅ | [FICHA_TECNICA.md](FICHA_TECNICA.md) |
| R17 | Pitch de 3 minutos | ✅ | [PITCH.md](PITCH.md) |
| Op1 | Voz sin internet (opcional) | ◐ | Lectura en voz alta con voces locales del sistema (Windows: Sabina/Raúl es-MX). Reconocimiento de voz no incluido: la API web usa la nube |
| Op2 | Inglés (opcional) | ✗ | No incluido: una traducción automática puede cambiar el sentido; propuesta: fichas bilingües revisadas |

## 2. Preguntas de demostración del jurado (diapositiva 22)

| Pregunta tipo | Comportamiento | Fuente mostrada |
|---|---|---|
| Frailejón y agua | IA local verificada | Guion zona norte p. 2 / UTON p. 5 |
| Dunas y conservación | Texto o IA verificada | UTON p. 7 |
| Fractura u oxidación de rocas | IA local verificada | UTON p. 8, zona norte p. 6 |
| Memoria cultural de Kumanday | Discrepancia: ambas versiones + incertidumbre | zona norte p. 1, UTON p. 34 |
| Pregunta fuera de los guiones | Abstención y remisión | — |
| Alerta de hoy | Abstención + lo que sí dicen los guiones (volcán activo, vigilado) | zona norte p. 7 |
| Consejo de salud | Remisión inmediata al guía | — |
| Premisa falsa (bañarse en la laguna, volcán apagado, ceniza=nieve) | Abstención o corrección con la fuente | zona norte p. 7 |

## 3. Contradicciones entre el prompt maestro y los documentos oficiales

| # | Prompt maestro | Documento oficial | Decisión |
|---|---|---|---|
| C1 | App móvil Android/iOS (Flutter) en el celular del visitante | El modelo corre «en el dispositivo entregado por la organización», con «costo por estación» y energía de la estación | Se construye para el **dispositivo de la estación** (quiosco con interfaz web local, adaptable a pantallas de celular). Distribuir una app a teléfonos sin red y la autorización para correr modelos en ellos siguen pendientes de UTON |
| C2 | Restringir el uso al territorio del parque (GPS, polígonos, tokens firmados) | El prototipo se demuestra en el lugar de la jornada y **no se instala en el parque**; no se entregó el polígono oficial | **No se implementa geocerca**: bloquearía la demostración y obligaría a inventar límites. En la estación, el control es físico (equipo de UTON instalado en el punto). Para una futura app móvil queda documentado el diseño en [RISK_REGISTER](RISK_REGISTER.md) |
| C3 | Catálogo con imágenes autorizadas de especies | No se entregaron imágenes de especies | Se muestran las **páginas oficiales** (con sus imágenes) como referencia visual y pictogramas propios; ninguna imagen externa |
| C4 | Recomendar experiencias y actividades | «El personal decide sobre el recorrido»; la guianza conserva la autoridad | El explorador solo muestra relaciones documentadas por estación, con avisos: no define rutas, horarios ni accesos y no garantiza avistamientos |
| C5 | Pasaporte ecológico con gamificación | No requerido | Pospuesto (P2) para priorizar fidelidad y seguridad |
| C6 | Voz completa (Vosk, whisper.cpp, Piper) | Opcional | Solo lectura con voces locales del sistema operativo |
| C7 | Hardware y autorizaciones pendientes | «La organización debe informar las especificaciones antes de la jornada» | Diseño adaptativo y medido en el equipo de desarrollo; los mismos scripts miden el equipo real |

## 4. Prioridades

- **P0 (hecho):** operación local, modelo local, citas con página, Guardián y abstención, discrepancias, fichas y
  reversión, interfaz accesible, pruebas, evaluación, demostración sin conexión.
- **P1 (hecho):** grafo de conocimiento, explorador de experiencias, identificación asistida, visor de páginas,
  perfiles adaptativos, voz local.
- **P2 (pendiente):** reconocimiento de voz offline, inglés verificado, pasaporte, geocerca para una app móvil,
  clasificador visual (no hay modelo validado para las especies del parque).
