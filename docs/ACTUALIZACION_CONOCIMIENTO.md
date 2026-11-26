# Actualización del conocimiento (living knowledge)

NevadIA conserva su arquitectura de **RAG léxico** (BM25 · SQLite FTS5 en escritorio / réplica Dart en el
teléfono · Snowball en español · grafo curado). No se incorporan embeddings, bases vectoriales ni modelos nuevos.
El conocimiento se actualiza con **fichas revisadas por UTON**, empaquetadas y firmadas, sin internet y sin
recompilar la APK.

## 1. Paquetes `.nvpack` firmados

- **Formato:** `{"payload": "<json>", "sig": "<Ed25519 base64url>"}`; la carga incluye `kind: "nevadia-fichas"`,
  fecha de emisión, las fichas (`cards`) y los identificadores a retirar (`retire`).
- **Firma:** Ed25519 con la clave privada de UTON, que vive solo en el equipo emisor (`issuer/`, fuera de git).
  La app incluye únicamente la **clave pública** (`assets/keys/uton_ed25519.pub`).
- **Emisión** (equipo de UTON):

  ```bash
  python scripts/emitir_paquete_fichas.py demo              # ficha de ejemplo (Aguacerales, sendero)
  python scripts/emitir_paquete_fichas.py retirar <id>      # paquete que retira una ficha
  python scripts/emitir_paquete_fichas.py ficha.json        # ficha propia en JSON
  # --adb: además copia el paquete a Android/data/co.uton.nevadia/files/actualizaciones/ del celular conectado
  ```

- **Distribución sin internet:** USB (o `adb push`) a la carpeta `actualizaciones/` de la app, que la propia app crea
  al iniciar (Android solo le deja leer las carpetas que le pertenecen).

## 2. Actualización en la app (implementado y verificado en esta entrega)

Ajustes → **Conocimiento oficial** muestra la versión del conocimiento y las fichas activas. El botón **«Buscar
actualizaciones de UTON»** procesa los `.nvpack` de la carpeta `actualizaciones/`:

1. **Validación criptográfica:** firma Ed25519 verificada con la clave pública de UTON incluida en la app. Si no
   corresponde, el paquete se rechaza y **no se aplica ningún cambio**.
2. **Aplicación efectiva:** las fichas se guardan en la base SQLite local (tabla `cards`), se reindexan en el motor y
   el asistente las cita como «Ficha UTON». Se reaplican al reiniciar la app.
3. **Invalidación de caché y versión:** cada ficha aplicada o retirada sube la versión del conocimiento y reinicia la
   caché de respuestas.
4. **Retiro:** un paquete firmado `retirar <id>` desactiva la ficha y restaura la versión anterior de esa ficha si la
   había. Es la forma de deshacer una actualización en esta versión.
5. **Mensaje y auditoría:** resumen «Fichas aplicadas · retiradas · rechazadas (firma inválida) · conocimiento vN»;
   tabla `audit` con fecha, archivo y conteos. **Sin datos personales.** Los paquetes aplicados pasan a
   `actualizaciones/aplicadas/`.

**No incluido en esta entrega** (quedó en diseño, sin implementar): pantalla «Gestión del conocimiento» con selector
de archivos del sistema, diálogo de confirmación previo, historial de paquetes y botón «Revertir» local con
instantánea. **No hay autenticación del personal:** la protección es la firma (solo se aplican paquetes de UTON).

## 3. Prueba real en el teléfono

Motorola Edge 60 Fusion (Android 16), **modo avión**, 26-nov-2026, flujo por carpeta descrito arriba:

| Paso | Acción | Resultado observado |
|---|---|---|
| 1 | «¿Puedo salir del sendero en Aguacerales?» sin ficha | «Sin información oficial suficiente» · política del Guardián · 9 ms · conocimiento v1 |
| 2 | `emitir_paquete_fichas.py demo --adb` → «Buscar actualizaciones de UTON» | «Fichas aplicadas: 1 · retiradas: 0 · rechazadas: 0 · conocimiento v2» |
| 3 | Verificación de la firma | Aceptada; un paquete con el texto alterado y la firma original fue rechazado («rechazadas (firma inválida): 1») sin cambiar el conocimiento |
| 4–5 | Misma pregunta | «Respuesta con fuente»: «En Aguacerales se debe permanecer en el sendero y evitar afectar la vegetación.» · referencia «Ficha UTON» · insignia «Ficha revisada» · 8 ms · conocimiento v2 |
| 6 | Deshacer: `emitir_paquete_fichas.py retirar aguacerales-sendero --adb` → «Buscar actualizaciones» | «Fichas aplicadas: 0 · retiradas: 1 · conocimiento v3»; Ajustes: 0 fichas activas |
| 7 | Conocimiento anterior | Ficha retirada (0 activas, verificado en Ajustes). La pregunta no se volvió a formular tras el retiro; la prueba de motor `applyCard/retireCard` cubre el regreso a la abstención |

## 4. Evaluación: carga directa de guiones PDF

**Conclusión: no se implementa en esta versión.** Se conserva el mecanismo de fichas firmadas.

| Factor | Por qué no se hace en el teléfono |
|---|---|
| Extracción de texto | Requiere un motor PDF nativo (p. ej. pdfium, varios MB por arquitectura) y aumenta el riesgo de fallos de la APK |
| Fragmentación por secciones | La segmentación por títulos y estaciones usa heurísticas ajustadas a cada guion; un PDF nuevo necesita revisión |
| Conocimiento curado | Las citas literales, páginas, estaciones, grafo, discrepancias y respuestas verificadas se revisan a mano; un guion nuevo las invalida |
| Visor de fuentes | Las páginas se renderizan como imágenes con la ubicación de cada oración para resaltarla; generarlas en el teléfono es costoso |
| Garantía de fuente oficial | Un PDF no viene firmado: aceptarlo rompería «solo fuentes oficiales de UTON» |
| Estabilidad | Reconstruir el índice y la base en el teléfono, sin probar, compromete la demostración |

**Sustituir los guiones completos requiere procesamiento técnico y recompilación:** ingesta en un equipo de trabajo
(`mobile/tool/export_assets.py`, que reconstruye `nevadia.db`, páginas e índices), revisión editorial del
conocimiento curado, pruebas (`flutter test`, `scripts/evaluate.py`) y publicación de una nueva APK.
**Opción futura:** un paquete de conocimiento completo firmado (base, curados y páginas) que la app reemplace sin
recompilar, con la misma verificación Ed25519.
