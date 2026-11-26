# NevadIA móvil (Flutter · Android e iOS)

Producto principal: **app móvil instalable** que funciona en modo avión una vez instalada y preparada.
Una sola base de código Flutter (`mobile/`) para Android e iOS. Sin servidores, sin WebView, sin `localhost`,
sin permiso de INTERNET en Android.

## Arquitectura en el teléfono

```
 Flutter UI (Material 3, Manrope local, navegación inferior: Inicio · Explorar · Mi aventura · Asistente)
        │
 AppState (memoria: preferencias, pasaporte, aventura; nada persistente salvo la autorización)
        │
 NevadiaEngine (Dart puro, portado del motor validado de escritorio)
   Guardián (políticas, evidencia, discrepancias, validación por oración) · BM25 · grafo · citas con página
        │                         │                                   │
 SQLite local (sqflite)      llama.cpp (llamadart, en proceso)      Autorización Ed25519 (cryptography)
 guiones, vocabulario,       Qwen3 1.7B Q4_K_M · CPU                clave PÚBLICA de UTON en la app
 rectángulos, fichas         salida JSON con esquema                vigencia exacta de 24 h
```

- **Conocimiento:** `assets/kb/nevadia.db` (303 fragmentos, 5.156 palabras con su raíz, 1.346 oraciones con su
  ubicación exacta para resaltar), conocimiento curado (`assets/kb/curated/*.json`), 64 páginas de los guiones
  (`assets/pages/`) y 8 imágenes locales (`assets/img/`: ilustraciones del prototipo del equipo, generadas con IA y
  marcadas así, e ilustraciones oficiales de la presentación del reto).
- **Motor:** mismo comportamiento que el motor de escritorio (pruebas golden contra Python en `mobile/test/engine`).
- **Modelo local (Modo Inteligente):** `llamadart` ejecuta llama.cpp dentro de la app. El GGUF se prepara antes de
  la visita en `Android/data/co.uton.nevadia/files/models/` (copia por USB/ADB o Quick Share). El perfil adaptativo
  lee la RAM del teléfono: ≥ 6 GB → el modelo más capaz disponible; si no, el más liviano; sin modelo → Modo Lite.
- **Modo Lite:** exploración, catálogo, grafo, experiencias, búsqueda documental y respuestas **literales** con su
  página. La app indica siempre qué modo está activo y nunca dice que usa un LLM cuando no lo hace.

## Autorización anónima de 24 horas

**Formato:** `NV1.<carga base64url>.<firma Ed25519 base64url>`; carga `{"v":1,"iat":…,"exp":iat+86400,"n":<nonce>,"z":"pnn-nevados-norte"}`.
Sin nombre, documento, teléfono ni identificador del equipo.

**Validación en el teléfono (sin conexión):** firma con la clave pública de UTON, zona, vigencia **exacta** de
24 h (`exp − iat = 86400`), emisión no futura, vencimiento y reloj (si la hora retrocede más de 10 min respecto al
último instante visto, se bloquea). Se revalida al volver al primer plano y cada 30 s. **No se renueva sola**: al
vencer, la app se bloquea y explica cómo obtener una nueva.

**Emisión y distribución real (propuesta para UTON):**
1. La clave privada vive solo en el equipo emisor de UTON (taquilla de Brisas), nunca en la app ni en el
   repositorio (`issuer/`, excluido de git).
2. Al ingresar, la taquilla emite la autorización (`scripts/emitir_autorizacion.py`), sin pedir datos personales.
3. Se entrega sin internet por uno de estos medios: enlace `nevadia://activar?t=…` compartido por Quick Share /
   AirDrop o escrito en una etiqueta NFC; o el código se pega en «Comenzar a explorar → Pegar».
   En la demostración se usa `python scripts/emitir_autorizacion.py --adb`, que abre el enlace en el celular.
4. Para probar el bloqueo: `python scripts/emitir_autorizacion.py --vencida`.

**Límites (no es una protección inviolable):** un teléfono con la hora manipulada antes de activar, una app
modificada o la extracción de archivos pueden eludirla. La vigencia del token no prueba presencia en el parque.

## Restricción territorial

La geocerca local (punto-en-polígono, precisión ≤ 50 m y lectura de menos de 2 min) está implementada en
`lib/services/device_services.dart`, **desactivada** porque requiere autorización de UTON y el polígono oficial
(no se inventan límites). La ubicación se procesa en memoria, sin guardarse ni transmitirse. Mientras tanto, la
emisión en taquilla y la vigencia de 24 h limitan el uso al día de la visita.

## Actualización del conocimiento sin tocar código

UTON firma paquetes de fichas (`scripts/emitir_paquete_fichas.py demo|retirar <id>|ficha.json`) y los copia a
`Android/data/co.uton.nevadia/files/actualizaciones/` (USB o Quick Share). En la app: Ajustes → «Buscar
actualizaciones de UTON». Se verifica la firma, se guardan en SQLite (con auditoría), se reindexan, sube la versión
del conocimiento y se invalida la caché. Un paquete de retiro revierte una ficha.

## Privacidad

Sin cuentas, perfiles, analítica, telemetría, identificadores persistentes ni historial de ubicación o
conversaciones. Preferencias, intereses y pasaporte viven en memoria y desaparecen al cerrar la app. Lo único que
se guarda es la autorización vigente (anónima) y el último instante visto (para detectar reloj atrasado).

## Compilación

```bash
cd mobile
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64   # build/app/outputs/flutter-apk/app-release.apk
```

**iOS:** el proyecto está preparado con la misma base de código (`ios/`, despliegue mínimo 16.4, esquema
`nevadia://`), pero **no se compiló ni se probó**: requiere macOS, Xcode y una cuenta de Apple para firmar y
distribuir (TestFlight o distribución empresarial).
