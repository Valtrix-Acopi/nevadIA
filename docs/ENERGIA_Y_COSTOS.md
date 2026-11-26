# Energía y costos por estación

## 1. Medición real (equipo de desarrollo)

Método: `scripts/measure_energy.py` lee la telemetría de la batería de Windows (`WMI BatteryStatus.DischargeRate`)
con el equipo **desconectado del cargador**. Mide el portátil completo (incluye pantalla y las demás aplicaciones
abiertas). Resultado crudo: `docs/medicion_energia.json` (26-nov-2026, 11:55).

| Fase | Potencia promedio | Pico | Observación |
|---|---|---|---|
| Reposo sin modelo (línea base del equipo) | **21,7 W** | — | pantalla encendida, otras apps abiertas |
| Reposo con el modelo cargado en memoria | **21,4 W** | 21,9 W | cargar el modelo no agrega consumo apreciable |
| 8 consultas seguidas con el modelo (6,1 s c/u) | **24,8 W** | 32,9 W | GPU integrada vía Vulkan |

- Energía por consulta, equipo completo: **0,042 Wh**.
- Energía **atribuible a la IA** por consulta: (24,8 − 21,4) W × 6,1 s ≈ **0,0056 Wh** (≈ 20 J).
- Conclusión: el consumo lo domina el **equipo encendido en reposo** (pantalla), no la inferencia.

Limitaciones de la medición: Windows actualiza la tasa de descarga cada varios segundos, por lo que los promedios son
indicativos; se midió en un portátil de desarrollo, no en el dispositivo que entregará la organización. Para el
equipo real se recomienda repetir el script o usar un medidor USB-C/DC en línea.

## 2. Dimensionamiento solar (ESTIMACIÓN, no medición)

Supuestos (a validar con UTON e IDEAM): 8 h de operación diaria, 300 consultas/día, 3,0 horas solares pico
efectivas (páramo nublado), eficiencia del sistema 70 %, 2 días de autonomía, profundidad de descarga 80 %,
derrateo por frío 15 %.

| Escenario | Consumo diario | Panel | Batería útil |
|---|---|---|---|
| A. Equipo medido (portátil, 21,4 W en reposo) | 21,4 W × 8 h + 300 × 0,0056 Wh ≈ **173 Wh** | 173 / (3,0 × 0,7) ≈ 82 W → **100–150 W** | 173 × 2 / 0,8 / 0,85 ≈ **510 Wh** (p. ej. 12 V 50 Ah LiFePO4) |
| B. Quiosco eficiente (mini PC + pantalla táctil, ~10 W promedio, estimado) | ≈ **82 Wh** | ≈ 40 W → **50–60 W** | ≈ **240 Wh** (12 V 20–30 Ah LiFePO4) |

Recomendaciones para alta montaña:
- Apagar o atenuar la pantalla sin interacción (despierta al tocar): ataca el mayor consumo.
- El **perfil lite** (sin modelo) se activa solo con batería < 15 %: las respuestas siguen siendo literales y citadas.
- Las baterías LiFePO4 **no deben cargarse bajo 0 °C**: usar modelos con autocalentamiento o gabinete aislado.
- Gabinete IP65 con control de condensación (niebla y humedad constantes en Aguacerales).

## 3. Costo estimado por estación (REFERENCIA, sin cotizaciones)

Rangos aproximados de mercado en USD para orientar la decisión; deben validarse con proveedores locales.

| Componente | Escenario A (portátil medido) | Escenario B (quiosco eficiente) |
|---|---|---|
| Equipo de cómputo | 500 – 700 | 180 – 250 (mini PC x86 o ARM, 8–16 GB) |
| Pantalla táctil 10–15" | incluida | 120 – 200 |
| Panel solar | 80 – 150 (100–150 W) | 50 – 90 (50–60 W) |
| Controlador MPPT | 60 – 120 | 40 – 80 |
| Batería LiFePO4 con autocalentamiento | 300 – 450 | 180 – 280 |
| Gabinete IP65, soporte y cableado | 150 – 300 | 150 – 300 |
| Software (NevadIA, Qwen3, llama.cpp) | 0 (código abierto) | 0 (código abierto) |
| **Total aproximado** | **≈ 1.100 – 1.700** | **≈ 720 – 1.200** |

Operación: actualización de contenido por fichas (minutos de trabajo del personal), copia por USB entre estaciones,
sin suscripciones ni datos móviles.
