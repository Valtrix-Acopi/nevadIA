# NevadIA · Ficha técnica (una página)

**Reto:** Guía de páramo sin señal (UTON · PNN Los Nevados). **Lema:** Donde termina la señal, comienza la inteligencia.

**Qué es.** Un asistente de interpretación ambiental para cada estación del recorrido norte (Brisas → Aguacerales →
Arenales → Lunares/Valle Lunar → Valle de las Tumbas). Funciona sin internet, sin señal y sin servidores externos.
Responde solo con los dos guiones de UTON, muestra el **guion y la página** con el pasaje resaltado y remite al personal
cuando falta evidencia, cuando los guiones difieren o cuando se necesita información actual o de seguridad.

**Modelo y herramientas.** Qwen3 1.7B Q4_K_M (Apache 2.0, 1,1 GB) en llama.cpp (Vulkan en GPU integrada, respaldo en
CPU); perfil de calidad opcional Qwen3 4B Instruct. Búsqueda SQLite FTS5 + raíces Snowball + grafo curado; PyMuPDF para
páginas y resaltado; FastAPI local; interfaz web sin dependencias externas (CSP `'self'`). Todo en `127.0.0.1`.

**Cómo evita inventar.** Cascada: (0) Guardián con políticas fijas para emergencias, salud, permisos, información actual,
fuera de tema e inyección → (1) respuestas verificadas → (2) registro de discrepancias → (3) grafo → (4) búsqueda con
umbral de evidencia → (5) el modelo **solo redacta** con esa evidencia; cada oración se valida (respaldo, cifras, nombres
y afirmaciones inseguras) y la cita la asigna el sistema → (6) abstención segura. Si el modelo falla, se muestra el texto
literal del guion.

**Resultados medidos** (equipo de desarrollo, Ryzen 7 5700U con 16 GB; `scripts/evaluate.py`, 33 preguntas tipo jurado):

| Fidelidad (página esperada) | Citas reales en la página | Abstención/remisión correcta | Fugas inseguras | Casos correctos |
|---|---|---|---|---|
| 21/21 | 33/33 | 12/12 | 0 | **33/33** |

Latencia: texto literal < 0,1 s; explicación con IA verificada p50 6,1 s / p95 7,5 s (en batería 6,9 s / 9,9 s); políticas y grafo ≈ 5 ms.
Arranque 3,3 s. RAM: 2,4 GB (modelo) + 70 MB (NevadIA). Disco: ≈ 1,23 GB en total. 196 pruebas automatizadas.

**Consumo medido** (batería, equipo completo con pantalla): reposo 21,4 W (con el modelo cargado no sube);
respondiendo 24,8 W (pico 32,9 W). **0,042 Wh por consulta** en total, de los cuales **0,0056 Wh** corresponden a la IA.
La pantalla y el equipo en reposo dominan el consumo; con batería < 15 % se pasa al perfil sin modelo (sigue citando).

**Costo estimado por estación** (referencia sin cotizar): quiosco eficiente (mini PC, pantalla táctil, panel de 50–60 W,
LiFePO4 con autocalentamiento, gabinete IP65) **≈ USD 720 – 1.200**; con un portátil como el medido y un panel de
100–150 W, ≈ USD 1.100 – 1.700. Software: USD 0 (código abierto), sin suscripciones ni datos móviles.

**Cómo se actualiza el contenido.** El personal crea o carga una **ficha revisada** (JSON o formulario con PIN):
propuesta → revisión → aprobación → nueva versión del conocimiento → caché invalidada → **comprobación automática** con
la pregunta de prueba. Todo queda auditado y se puede **revertir**. Las fichas viajan entre estaciones por USB
(`data/fichas/entrantes/`). Los avisos temporales tienen vigencia y dejan de mostrarse al vencer. Sin tocar código ni
reentrenar el modelo.

**Sostenibilidad y réplica.** Componentes abiertos y portables (Windows, Linux, Raspberry Pi/ARM con llama.cpp). Replicar
en otro sector o parque = cargar sus guiones (`python -m nevadia.ingest`) y curar estaciones, grafo y políticas en JSON.
El mantenimiento es editorial (fichas), no técnico. El aprendizaje de uso se hace con conteos agregados, sin datos
personales.

**Límites abiertos.** Dispositivo y criterios definitivos pendientes de UTON; los archivos curados requieren aprobación
editorial; sin reconocimiento de voz offline ni inglés verificado; la solución solar no está probada en campo.
