import 'package:material_ui/material_ui.dart';

import '../../services/llm_service.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';

/// Visor de la fuente: página original del guion con el pasaje que respalda la respuesta resaltado.
class SourceViewerScreen extends StatefulWidget {
  const SourceViewerScreen({super.key, required this.citation});
  final Map<String, dynamic> citation;
  @override
  State<SourceViewerScreen> createState() => _SourceViewerScreenState();
}

class _SourceViewerScreenState extends State<SourceViewerScreen> {
  late int _page;

  @override
  void initState() {
    super.initState();
    _page = (widget.citation['page'] as num?)?.toInt() ?? 1;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.citation;
    final t = Theme.of(context).textTheme;
    if (c['doc_id'] == 'ficha') return _CardViewer(citation: c);
    final docId = str(c['doc_id']);
    final citedPage = (c['page'] as num?)?.toInt() ?? 1;
    final total = docId == 'uton2024' ? 57 : 7;
    final w = (c['width'] as num?)?.toDouble() ?? 612;
    final h = (c['height'] as num?)?.toDouble() ?? 792;
    final image = 'assets/pages/${docId}_${_page.toString().padLeft(3, '0')}.jpg';
    final rects = _page == citedPage ? (c['rects'] as List? ?? const []) : const [];
    return Scaffold(
      appBar: AppBar(title: Text('${c['short_title'] ?? 'Guion'} · página $_page')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          if (_page == citedPage)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFFFFF8DD), borderRadius: BorderRadius.circular(14), border: const Border(left: BorderSide(color: NvColors.dorado, width: 4))),
              child: Text('«${c['quote']}»', style: const TextStyle(fontSize: 15.5, height: 1.45, color: NvColors.texto)),
            ),
          const SizedBox(height: 12),
          Text('${c['doc_title']} · página $_page de $total${c['section'] != null ? ' · ${c['section']}' : ''}', style: t.bodySmall),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor)),
              child: InteractiveViewer(
                maxScale: 4,
                child: LayoutBuilder(builder: (context, box) {
                  final scale = box.maxWidth / w;
                  return SizedBox(
                    width: box.maxWidth,
                    height: h * scale,
                    child: Stack(children: [
                      Positioned.fill(
                        child: Image.asset(image, fit: BoxFit.fill, semanticLabel: 'Página $_page del ${c['doc_title']}'),
                      ),
                      for (final r in rects)
                        if (r is List && r.length == 4)
                          Positioned(
                            left: (r[0] as num) * scale - 2,
                            top: (r[1] as num) * scale - 1,
                            width: ((r[2] as num) - (r[0] as num)) * scale + 4,
                            height: ((r[3] as num) - (r[1] as num)) * scale + 2,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0x66FFD60A),
                                border: Border.all(color: const Color(0xE6D6A000), width: 1.2),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                    ]),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('El pasaje resaltado respalda la respuesta. Puedes verificarlo en el PDF original con el mismo número de página.', style: t.bodySmall),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _page > 1 ? () => setState(() => _page--) : null,
                icon: const Icon(Icons.chevron_left_rounded),
                label: const Text('Anterior'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _page < total ? () => setState(() => _page++) : null,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.chevron_right_rounded),
                label: const Text('Siguiente'),
              ),
            ),
          ]),
          if (_page != citedPage) ...[
            const SizedBox(height: 10),
            FilledButton(onPressed: () => setState(() => _page = citedPage), child: const Text('Volver a la cita')),
          ],
        ]),
      ),
    );
  }
}

class _CardViewer extends StatelessWidget {
  const _CardViewer({required this.citation});
  final Map<String, dynamic> citation;
  @override
  Widget build(BuildContext context) {
    final src = asMap(citation['source']) ?? const {};
    final vig = asMap(citation['vigencia']) ?? const {};
    return Scaffold(
      appBar: AppBar(title: const Text('Ficha revisada de UTON')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text(str(citation['doc_title']), style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFFFFF8DD), borderRadius: BorderRadius.circular(14)),
            child: Text('«${citation['quote']}»', style: const TextStyle(fontSize: 15.5, height: 1.45)),
          ),
          const SizedBox(height: 14),
          Text('Fuente: ${str(src['documento'])}${src['detalle'] != null ? ' · ${src['detalle']}' : ''}'),
          Text('Versión: ${str(citation['version'])}'),
          if (vig['hasta'] != null) Text('Vigente hasta: ${vig['hasta']}'),
        ]),
      ),
    );
  }
}

/// Fuentes documentales y funcionamiento.
class SourcesScreen extends StatelessWidget {
  const SourcesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    const steps = [
      ('Guardián de seguridad', 'Emergencias, salud, permisos e información actual se remiten al personal sin usar el modelo.'),
      ('Respuestas verificadas', 'Preguntas frecuentes ya validadas con citas textuales.'),
      ('Diferencias entre guiones', 'Si los guiones no coinciden, se muestran ambas versiones con su página.'),
      ('Grafo de conocimiento', 'Especies y procesos por estación, solo con relaciones documentadas.'),
      ('Búsqueda en los guiones', 'Encuentra el pasaje y su página; sin evidencia suficiente, se abstiene.'),
      ('IA local en el teléfono', 'Redacta en lenguaje sencillo solo con esa evidencia; cada oración se verifica y la cita la asigna el sistema.'),
      ('Abstención segura', '«No cuento con información oficial suficiente… consulta al guía».'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Fuentes oficiales')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 28), children: [
          const ScreenIntro(eyebrow: 'Transparencia', title: 'De dónde sale cada respuesta'),
          const SizedBox(height: 16),
          for (final (title, pages, hash) in const [
            ('Guion Ecoturístico UTON 2024', 57, 'e177c4c2a959'),
            ('Guion turístico zona norte', 7, '575a100c75a9'),
          ])
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Theme.of(context).dividerColor)),
              child: Row(children: [
                const Icon(Icons.menu_book_rounded, color: Color(0xFF8A5A3B), size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: t.titleMedium),
                    Text('$pages páginas · huella SHA-256 $hash…', style: t.bodySmall),
                  ]),
                ),
              ]),
            ),
          const SizedBox(height: 14),
          Text('Cómo decide NevadIA', style: t.titleLarge),
          const SizedBox(height: 10),
          for (final (i, (title, text)) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(radius: 14, backgroundColor: NvColors.bosque, child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800))),
                const SizedBox(width: 10),
                Expanded(child: Text.rich(TextSpan(children: [TextSpan(text: '$title. ', style: const TextStyle(fontWeight: FontWeight.w800)), TextSpan(text: text)]), style: const TextStyle(fontSize: 14.5, height: 1.45, color: NvColors.texto))),
              ]),
            ),
          const SizedBox(height: 8),
          Text('Contenido usado exclusivamente para el reto «Guía de páramo sin señal».', style: t.bodySmall),
        ]),
      ),
    );
  }
}

/// Accesibilidad y estado del sistema (autorización, IA local, geocerca, privacidad).
class AccessibilityScreen extends StatelessWidget {
  const AccessibilityScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final r = app.authResult;
    String two(int n) => n.toString().padLeft(2, '0');
    final exp = r.expiresAt;
    final llm = app.llm;
    final (llmTitle, llmText) = switch (llm.state) {
      LlmState.ready => ('Modo Inteligente', '${llm.label}. Cargó en ${llm.loadSeconds?.toStringAsFixed(1)} s · RAM del equipo ${(llm.ramMb / 1024).toStringAsFixed(1)} GB.'),
      LlmState.loading => ('Cargando modelo…', 'Mientras tanto, modo Lite con respuestas literales verificadas.'),
      LlmState.error => ('Modo Lite', 'No se pudo cargar el modelo en este equipo: ${llm.error ?? ''}'.trim()),
      LlmState.absent => ('Modo Lite', 'Sin modelo instalado: exploración, catálogo, grafo y respuestas literales con su página. Para el modo Inteligente, copia el modelo .gguf en ${llm.modelsFolder ?? 'la carpeta de la app'}/'),
    };
    Widget toggle(String title, String sub, bool v, ValueChanged<bool> on) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title, style: const TextStyle(fontSize: 16, color: NvColors.texto)),
          subtitle: Text(sub, style: t.bodySmall),
          value: v,
          onChanged: on,
        );
    return Scaffold(
      appBar: AppBar(title: const Text('A tu manera')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 28), children: [
          const ScreenIntro(eyebrow: 'Una aventura para todos', title: 'Accesibilidad'),
          const SizedBox(height: 10),
          toggle('Texto más grande', 'Mayor tamaño para leer con comodidad.', app.largeText, (v) => app.update(() => app.largeText = v)),
          const Divider(),
          toggle('Alto contraste', 'Contornos y texto más definidos para luz solar intensa.', app.highContrast, (v) => app.update(() => app.highContrast = v)),
          const Divider(),
          toggle('Reducir animaciones', 'Una experiencia más tranquila.', app.reduceMotion, (v) => app.update(() => app.reduceMotion = v)),
          const Divider(),
          toggle('Lectura de contenido', app.speech.available ? 'Botón «Escuchar» con la voz del teléfono.' : 'Este teléfono no tiene voz en español instalada.',
              app.readAloud, (v) => app.update(() => app.readAloud = v)),
          const Divider(),
          toggle('Explicaciones para niños', 'Palabras más sencillas en las respuestas de la IA local.', app.kids, (v) => app.update(() => app.kids = v)),
          const SizedBox(height: 16),
          Text('Explicaciones', style: t.titleMedium),
          const SizedBox(height: 10),
          Segmented(
            options: const [('sencillas', 'Sencillas'), ('detalladas', 'Detalladas')],
            value: app.explanations,
            onChanged: (v) => app.update(() => app.explanations = v),
          ),
          const SizedBox(height: 26),
          Text('Tu autorización', style: t.titleMedium),
          const SizedBox(height: 10),
          InfoCard(
            icon: Icons.verified_user_outlined,
            title: r.remaining.inSeconds > 0 ? 'Vigente: quedan ${r.remaining.inHours} h ${r.remaining.inMinutes % 60} min' : 'Sin autorización vigente',
            text: exp == null
                ? 'Anónima y válida por 24 horas exactas. No se renueva sola.'
                : 'Vence el ${two(exp.day)}/${two(exp.month)} a las ${two(exp.hour)}:${two(exp.minute)}. Anónima: no contiene nombre ni datos personales. No se renueva sola.',
          ),
          const SizedBox(height: 22),
          Text('Inteligencia en el teléfono', style: t.titleMedium),
          const SizedBox(height: 10),
          InfoCard(tone: InfoTone.beige, icon: Icons.memory_rounded, title: llmTitle, text: llmText),
          const SizedBox(height: 22),
          Text('Conocimiento oficial', style: t.titleMedium),
          const SizedBox(height: 10),
          InfoCard(
            tone: InfoTone.beige,
            icon: Icons.menu_book_outlined,
            title: 'Versión ${app.engine?.kbVersion ?? 1}',
            text: 'Guion Ecoturístico UTON 2024 y Guion turístico zona norte · ${app.engine?.activeCards().length ?? 0} fichas revisadas activas. '
                'Las actualizaciones llegan como paquetes firmados por UTON (USB o Quick Share), sin internet.',
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              final msg = await app.importUpdates();
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
            },
            icon: const Icon(Icons.system_update_alt_rounded),
            label: const Text('Buscar actualizaciones de UTON'),
          ),
          const SizedBox(height: 22),
          Text('Restricción territorial', style: t.titleMedium),
          const SizedBox(height: 10),
          const InfoCard(
            tone: InfoTone.beige,
            icon: Icons.place_outlined,
            text: 'La geocerca local está lista pero desactivada: requiere autorización de UTON y el polígono oficial del parque. NevadIA no inventa límites. La ubicación nunca se guarda ni se envía.',
          ),
          const SizedBox(height: 22),
          Text('Privacidad', style: t.titleMedium),
          const SizedBox(height: 10),
          const InfoCard(
            icon: Icons.lock_outline_rounded,
            text: 'Sin cuentas, sin analítica y sin permiso de internet. Tus preguntas, intereses y pasaporte viven solo en memoria y desaparecen al cerrar la app.',
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SourcesScreen())),
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text('Fuentes oficiales y cómo decido'),
          ),
        ]),
      ),
    );
  }
}
