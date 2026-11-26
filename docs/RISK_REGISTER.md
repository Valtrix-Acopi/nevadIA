# Registro de riesgos y limitaciones

| # | Riesgo | Prob. | Impacto | Mitigación implementada | Riesgo residual |
|---|---|---|---|---|---|
| R1 | El modelo inventa datos | Media | Alto | Cascada; el modelo solo redacta con evidencia; salida con esquema; validación por oración (respaldo ≥ 60 %, cifras, nombres, afirmaciones inseguras); cita asignada por el sistema; texto literal como respaldo | Una oración verdadera pero poco pertinente puede pasar (p. ej. un dato correcto que no responde del todo). No se afirma eliminación absoluta |
| R2 | Instrucciones de seguridad inventadas | Baja | Crítico | Emergencia, salud, permisos e información actual por reglas fijas; nunca se afirma un nivel de alerta ni un permiso; 0 fugas en la evaluación | Las reglas son por patrones: una formulación muy inusual podría no reconocerse (la consulta igual pasa por el umbral de evidencia) |
| R3 | Pregunta válida sin palabras en común con el guion | Media | Medio | Sinónimos editables, corrección de digitación, raíces, impulso por definición | Falla segura: se abstiene y remite al guía |
| R4 | Abstención excesiva | Media | Medio | Si el modelo duda pero la evidencia es suficiente, se muestra el texto literal | Preguntas muy generales piden aclaración |
| R5 | Dispositivo de la organización desconocido o lento | Alta | Alto | Perfiles adaptativos; respaldo CPU; perfil lite sin modelo; scripts de medición | Si el equipo no soporta un modelo de 1,1 GB, solo habría respuestas literales (incumple «modelo local» del reto) |
| R6 | Energía, frío, humedad y altitud | Alta | Alto | Medición real; perfil lite por batería baja; recomendaciones de gabinete y batería | Instalación solar no probada en campo |
| R7 | Contenido desactualizado o contradictorio | Media | Alto | Fichas versionadas con vigencia, comprobación, auditoría y reversión; avisos de dato con fecha; registro de discrepancias | Depende de que UTON designe responsables de aprobación |
| R8 | Manipulación del quiosco | Media | Medio | Servidor solo en 127.0.0.1, PIN con hash, CSP, auditoría | Con acceso físico de administrador se pueden alterar archivos: usar modo quiosco del sistema operativo y cuenta sin privilegios |
| R9 | Privacidad | Baja | Medio | Sin cuentas; no se guarda el texto de las preguntas; solo conteos agregados | — |
| R10 | Redistribución del contenido oficial | Media | Medio | `contexto/` y la base generada fuera del repositorio; uso exclusivo del reto | La memoria USB de entrega sí los contiene: entregar solo al jurado |
| R11 | Licencias | Baja | Medio | Qwen3 Apache 2.0, llama.cpp MIT | PyMuPDF es AGPL: aceptable para el prototipo; para distribución comercial evaluar pypdfium2 (Apache/BSD) |
| R12 | Voz no disponible en el equipo de la estación | Media | Bajo | Solo voces locales; el botón se desactiva si no hay voz en español | Sin reconocimiento de voz offline (P2: Vosk o whisper.cpp) |
| R13 | Concurrencia (varios visitantes a la vez) | Media | Bajo | Una generación a la vez; la respuesta literal aparece de inmediato | Cola de espera en horas pico |
| R14 | Numeración de páginas | Baja | Alto | Se usa el número de página del PDF; coincide con las referencias de la presentación oficial (p. ej. gelifracción, p. 8) | — |
| R15 | Sin autenticación del personal para aplicar actualizaciones (app móvil) | Media | Medio | Solo se aplican paquetes `.nvpack` con firma Ed25519 de UTON (un paquete alterado se rechaza, verificado en el teléfono); la clave privada no está en la app; deshacer requiere un paquete firmado de retiro | Pendiente: pantalla de gestión con confirmación, reversión local y credencial de personal firmada |
| R16 | Carga directa de guiones PDF no soportada | Alta | Medio | Evaluación documentada en `ACTUALIZACION_CONOCIMIENTO.md`; las novedades llegan como fichas firmadas | Sustituir guiones completos exige procesamiento técnico, revisión editorial y una nueva APK |
| R17 | Latencia del modelo en el teléfono (≈ 16 s en gama media) | Alta | Medio | La evidencia literal con su página aparece de inmediato; el modelo solo redacta; Modo Lite sin modelo | Espera perceptible en respuestas con IA; teléfonos con < 6 GB de RAM usan el modelo más liviano o Modo Lite |

## Restricciones del prompt maestro que no se implementan (y por qué)

- **Geocerca (C2).** Implementada en la app móvil (punto-en-polígono local, precisión ≤ 50 m, lectura de menos de
  2 min) pero **desactivada**: no hay polígono oficial ni autorización de UTON, e inventar límites está prohibido.
  La autorización anónima de 24 h (Ed25519) sí está activa y se verificó su vencimiento en un celular real. Riesgos
  conocidos: GPS simulado, cambio de reloj antes de activar, app modificada y extracción de archivos. **No es una
  protección absoluta.**
- **App móvil Flutter (C1).** Implementada: APK Android instalada y probada en un celular real en modo avión. El
  proyecto iOS está preparado pero no se compiló ni se probó (requiere macOS y Xcode).
- **Clasificador visual por cámara.** No hay un modelo validado para las especies del parque; un clasificador
  genérico daría identificaciones falsas. Se ofrece identificación asistida por rasgos descritos en los guiones.
