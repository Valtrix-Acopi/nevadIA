# Plan de implementación (y lo ejecutado)

Camino crítico definido tras la Fase Cero: **fidelidad + abstención + modelo local + citas verificables** pesan 70 de
100 puntos en la ponderación propuesta. Todo lo demás se construyó encima, sin arriesgar esa base.

| Bloque | Entregable | Estado |
|---|---|---|
| Fase Cero | Lectura completa de la ficha, la presentación (con notas) y los 64 páginas de guiones; inventario de hardware y herramientas; contradicciones (C1–C7) | ✅ |
| Entorno | `.venv` aislado, llama.cpp CPU + Vulkan, Qwen3 1.7B y 4B, benchmarks | ✅ |
| Conocimiento | Ingesta con páginas y coordenadas; FTS5; grafo, estaciones, discrepancias y FAQ curados con cita textual verificada | ✅ |
| Guardián | Políticas, umbral de evidencia, validación de oraciones, bloqueo de niveles de alerta | ✅ |
| Núcleo | Cascada, herramientas tipadas, caché por versión, métricas agregadas | ✅ |
| Interfaz | Estaciones, preguntas con progreso, visor de página resaltada, explorador, identificación, fuentes, personal, voz, accesibilidad | ✅ |
| Actualización | Fichas con propuesta, aprobación, comprobación, reversión, importación USB, auditoría | ✅ |
| Calidad | 199 pruebas automatizadas; evaluación real de 33 preguntas (33/33); medición de energía con batería | ✅ |
| Documentación | README, requisitos, arquitectura, hardware, riesgos, energía y costos, ficha técnica, pitch, demo | ✅ |
| P2 | Reconocimiento de voz offline, inglés verificado, pasaporte, geocerca para app móvil | Pendiente |

## Próximos pasos con UTON

1. Recibir las especificaciones del dispositivo y repetir `scripts/evaluate.py` y `scripts/measure_energy.py` en él.
2. Revisión editorial de los archivos curados (`data/curated/*.json`) y del registro de discrepancias.
3. Designar responsables de aprobación de fichas y el protocolo de remisión de consultas de seguridad.
4. Piloto en una estación (Aguacerales) con gabinete y alimentación solar; medir consumo en campo.
