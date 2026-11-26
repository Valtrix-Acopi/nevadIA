import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../media.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';

const _filters = [
  ('todo', 'Todo'),
  ('fauna', 'Fauna'),
  ('flora', 'Flora'),
  ('geologia', 'Geología'),
  ('agua', 'Agua'),
  ('cultura', 'Historia'),
  ('conservacion', 'Conservación'),
];

bool _matches(Map<String, dynamic> e, String filter) {
  if (filter == 'todo') return true;
  final type = str(e['type']);
  final interests = (e['interest'] as List?)?.map((x) => '$x').toList() ?? const [];
  if (filter == 'fauna' || filter == 'flora') return type == filter;
  if (filter == 'geologia') return interests.contains('geologia') || interests.contains('glaciar');
  return interests.contains(filter);
}

String _whereLine(Map<String, dynamic> e, Map<String, String> stationNames) {
  final names = <String>[];
  for (final r in asMaps(e['relations'])) {
    final n = stationNames[str(r['station'])];
    if (n != null && !names.contains(n)) names.add(n);
  }
  if (names.isEmpty) return 'Registrado en los guiones';
  return 'En ${names.take(2).join(' y ')}${names.length > 2 ? ' y más' : ''}';
}

/// Explorar: catálogo visual con filtros, búsqueda e identificación asistida.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  String _filter = 'todo';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final engine = app.engine;
    if (engine == null) return const SizedBox.shrink();
    final stations = app.stations;
    final names = {for (final s in stations) str(s['id']): str(s['name'])};
    final q = _query.trim().toLowerCase();
    final entities = app.catalog.where((e) => _matches(e, _filter)).where((e) {
      if (q.isEmpty) return true;
      final hay = '${e['name']} ${(e['aliases'] as List?)?.join(' ') ?? ''} ${e['scientific'] ?? ''}'.toLowerCase();
      return hay.contains(q);
    }).toList();
    final showStations = (_filter == 'todo' || _filter == 'geologia' || _filter == 'cultura') && q.isEmpty;
    return SafeArea(
      bottom: false,
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: NvHeader(onSettings: () => openSettings(context))),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          sliver: SliverList.list(children: [
            const ScreenIntro(eyebrow: 'Cada encuentro cuenta', title: 'Explora Los Nevados', subtitle: 'Flora, fauna y las historias del páramo, según los guiones oficiales.'),
            const SizedBox(height: 18),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              onSubmitted: (v) {
                if (v.trim().length > 3 && entities.isEmpty) app.askFromAnywhere(v.trim());
              },
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Especies, estaciones, temas…'),
            ),
            const SizedBox(height: 12),
          ]),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 52,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: _filters.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final (id, label) = _filters[i];
                final sel = id == _filter;
                return ChoiceChip(
                  label: Text(label, style: TextStyle(color: sel ? Colors.white : NvColors.texto, fontWeight: sel ? FontWeight.w700 : FontWeight.w500)),
                  selected: sel,
                  onSelected: (_) => setState(() => _filter = id),
                );
              },
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          sliver: SliverList.list(children: [
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const IdentifyScreen())),
              icon: const Icon(Icons.search_rounded),
              label: const Text('¿Qué estás observando?'),
            ),
            const SizedBox(height: 16),
            if (entities.isEmpty && !showStations)
              InfoCard(
                tone: InfoTone.beige,
                icon: Icons.info_outline,
                text: q.isEmpty ? 'No hay elementos en esta categoría.' : 'No encontré «$_query» en el catálogo. Toca buscar para preguntarle al asistente.',
              ),
            for (final e in entities) ...[
              ImageCard(
                image: NvMedia.forEntity(entityId(e), str(e['type'])),
                badge: NvMedia.badgeFor(NvMedia.forEntity(entityId(e), str(e['type']))),
                label: typeLabel(str(e['type'])),
                title: str(e['name']),
                subtitle: _whereLine(e, names),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SpeciesDetailScreen(entity: e))),
              ),
              const SizedBox(height: 14),
            ],
            if (showStations) ...[
              const SectionTitle('Estaciones del recorrido'),
              for (final s in stations) ...[
                ImageCard(
                  image: NvMedia.stations[str(s['id'])] ?? NvMedia.portada,
                  badge: 'Ilustración oficial del reto',
                  label: ((s['order'] as num?)?.toInt() ?? 0) == 0 ? 'Inicio del recorrido' : 'Estación ${s['order']}',
                  title: str(s['name']) + (s['alt_name'] != null ? ' (${s['alt_name']})' : ''),
                  subtitle: str(s['theme']),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StationDetailScreen(station: s))),
                ),
                const SizedBox(height: 14),
              ],
            ],
          ]),
        ),
      ]),
    );
  }
}

/// Detalle de especie o proceso: solo información documentada, con su página.
class SpeciesDetailScreen extends StatelessWidget {
  const SpeciesDetailScreen({super.key, required this.entity});
  final Map<String, dynamic> entity;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final id = entityId(entity);
    final type = str(entity['type']);
    final image = NvMedia.forEntity(id, type);
    final recognize = asMaps(entity['recognize']);
    final relations = asMaps(entity['relations']);
    final note = asMap(entity['note']);
    final names = {for (final s in app.stations) str(s['id']): str(s['name'])};
    final caution = str(entity['caution']).isNotEmpty
        ? str(entity['caution'])
        : (type == 'fauna' ? 'El avistamiento no está garantizado. Sigue las indicaciones de tu guía para observar la fauna.' : null);
    final saved = app.savedEntities.contains(id);
    final speakText = [
      str(entity['name']),
      ...recognize.map((r) => str(r['text'])),
      ...relations.map((r) => '${names[str(r['station'])] ?? ''}: ${str(r['rel'])}.'),
    ].join('. ');
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          expandedHeight: 300,
          pinned: true,
          backgroundColor: NvColors.bosque,
          foregroundColor: Colors.white,
          title: const Text('Un nuevo descubrimiento', style: TextStyle(color: Colors.white)),
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(fit: StackFit.expand, children: [
              Image.asset(image, fit: BoxFit.cover, excludeFromSemantics: true, cacheWidth: 1100),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x55000000), Colors.transparent, Color(0xDD0E2419)]),
                ),
              ),
              Positioned(top: 96, right: 14, child: AiBadge(label: NvMedia.badgeFor(image))),
              Positioned(
                left: 20,
                right: 20,
                bottom: 20,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(typeLabel(type).toUpperCase(), style: const TextStyle(color: Color(0xFFCFE3C3), fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.6)),
                  const SizedBox(height: 6),
                  Text(str(entity['name']), style: const TextStyle(color: Colors.white, fontSize: 30, height: 1.1, fontWeight: FontWeight.w800)),
                  if (str(entity['scientific']).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('${entity['scientific']} · nombre científico del guion',
                          style: const TextStyle(color: Colors.white, fontStyle: FontStyle.italic, fontSize: 14)),
                    ),
                ]),
              ),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 32),
          sliver: SliverList.list(children: [
            Semantics(header: true, child: Text('¿Cómo reconocerlo?', style: t.headlineSmall)),
            const SizedBox(height: 10),
            if (recognize.isEmpty)
              Text('Los guiones no describen sus rasgos físicos para identificarlo. Pregúntale a tu guía.', style: t.bodyLarge),
            for (final r in recognize) _Evidence(text: str(r['text']), citation: asMap(r['citation'])),
            if (note != null) _Evidence(text: str(note['text']), citation: asMap(note['citation'])),
            const SizedBox(height: 18),
            Semantics(header: true, child: Text('¿Dónde puedo aprender sobre él?', style: t.headlineSmall)),
            const SizedBox(height: 10),
            if (relations.isEmpty) Text('Los guiones lo mencionan a nivel del parque, sin una estación específica.', style: t.bodyLarge),
            for (final r in relations)
              _Evidence(
                title: '${names[str(r['station'])] ?? 'Recorrido'} · ${str(r['rel'])}',
                text: '«${str(asMap(r['citation'])?['quote'])}»',
                citation: asMap(r['citation']),
              ),
            if (caution != null) ...[const SizedBox(height: 10), InfoCard(text: caution)],
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => app.speech.toggle(speakText),
              icon: const Icon(Icons.volume_up_outlined),
              label: const Text('Escuchar explicación'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () {
                app.update(() => saved ? app.savedEntities.remove(id) : app.savedEntities.add(id));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(saved ? 'Quitado de tu aventura' : 'Añadido a tu aventura (solo en esta sesión)')));
              },
              icon: Icon(saved ? Icons.check_rounded : Icons.add_rounded),
              label: Text(saved ? 'En mi aventura' : 'Añadir a mi aventura'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).popUntil((r) => r.isFirst);
                app.askFromAnywhere('¿Qué dicen los guiones sobre ${str(entity['name']).toLowerCase()}?');
              },
              icon: const Icon(Icons.auto_awesome_outlined),
              label: const Text('Preguntarle a NevadIA'),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Evidence extends StatelessWidget {
  const _Evidence({required this.text, required this.citation, this.title});
  final String text;
  final String? title;
  final Map<String, dynamic>? citation;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (title != null) Text(title!, style: const TextStyle(fontWeight: FontWeight.w800, color: NvColors.bosque, fontSize: 14)),
        if (title != null) const SizedBox(height: 4),
        Text(text, style: t.bodyLarge?.copyWith(fontSize: 15.5)),
        if (citation != null) ...[const SizedBox(height: 8), CitationChip(citation: citation!, onOpen: (c) => openSource(context, c))],
      ]),
    );
  }
}

/// Detalle de estación: ilustración oficial, datos con página y tarjetas Observa / Comprende / Por qué importa.
class StationDetailScreen extends StatelessWidget {
  const StationDetailScreen({super.key, required this.station});
  final Map<String, dynamic> station;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final id = str(station['id']);
    final facts = asMaps(station['facts']);
    final cards = asMaps(station['cards']);
    final questions = (station['questions'] as List?)?.map((e) => '$e').toList() ?? const [];
    final stamped = app.stamps.contains(id);
    final order = (station['order'] as num?)?.toInt() ?? 0;
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          expandedHeight: 250,
          pinned: true,
          backgroundColor: NvColors.bosque,
          foregroundColor: Colors.white,
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(fit: StackFit.expand, children: [
              Image.asset(NvMedia.stations[id] ?? NvMedia.portada, fit: BoxFit.cover, excludeFromSemantics: true, cacheWidth: 1100),
              const DecoratedBox(
                decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x55000000), Colors.transparent, Color(0xCC0E2419)])),
              ),
              const Positioned(top: 96, right: 14, child: AiBadge(label: 'Ilustración oficial del reto')),
              Positioned(
                left: 20,
                bottom: 18,
                right: 20,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text((order == 0 ? 'Inicio · ' : 'Estación $order · ') + str(station['theme']).toUpperCase(),
                      style: const TextStyle(color: Color(0xFFCFE3C3), fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
                  const SizedBox(height: 4),
                  Text(str(station['name']) + (station['alt_name'] != null ? ' (${station['alt_name']})' : ''),
                      style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, height: 1.1)),
                ]),
              ),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          sliver: SliverList.list(children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in facts)
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                  decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(14)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                      child: Text.rich(TextSpan(children: [
                        TextSpan(text: '${f['label']}: ', style: const TextStyle(fontWeight: FontWeight.w800, color: NvColors.bosque)),
                        TextSpan(text: str(f['value'])),
                      ]), style: const TextStyle(fontSize: 13.5, color: NvColors.texto)),
                    ),
                    const SizedBox(width: 6),
                    if (asMap(f['citation']) != null) CitationChip(citation: asMap(f['citation'])!, compact: true, onOpen: (c) => openSource(context, c)),
                  ]),
                ),
            ]),
            const SizedBox(height: 18),
            for (final c in cards) _StationCardTile(card: c),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () {
                app.update(() => stamped ? app.stamps.remove(id) : app.stamps.add(id));
              },
              icon: Icon(stamped ? Icons.verified_rounded : Icons.workspace_premium_outlined),
              label: Text(stamped ? 'Sello de ${station['name']} en tu pasaporte' : 'Lo observé: sellar mi pasaporte'),
            ),
            const SizedBox(height: 22),
            Text('Pregúntale a NevadIA', style: t.titleLarge),
            const SizedBox(height: 10),
            for (final q in questions)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _QuestionTile(
                  text: q,
                  onTap: () {
                    Navigator.of(context).popUntil((r) => r.isFirst);
                    app.askFromAnywhere(q, station: id);
                  },
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _StationCardTile extends StatelessWidget {
  const _StationCardTile({required this.card});
  final Map<String, dynamic> card;
  @override
  Widget build(BuildContext context) {
    final type = str(card['type']);
    final color = switch (type) { 'comprender' => NvColors.glaciar, 'importa' => const Color(0xFF8A5A3B), _ => NvColors.paramo };
    final icon = switch (type) { 'comprender' => Icons.lightbulb_outline_rounded, 'importa' => Icons.favorite_border_rounded, _ => Icons.visibility_outlined };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: Theme.of(context).dividerColor)),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 6, decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.horizontal(left: Radius.circular(18)))),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Icon(icon, size: 18, color: color), const SizedBox(width: 6), Eyebrow(str(card['title']), color: color)]),
                const SizedBox(height: 6),
                Text(str(card['text']), style: const TextStyle(fontSize: 16, height: 1.45, color: NvColors.texto)),
                if (asMap(card['citation']) != null) ...[
                  const SizedBox(height: 10),
                  CitationChip(citation: asMap(card['citation'])!, onOpen: (c) => openSource(context, c)),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _QuestionTile extends StatelessWidget {
  const _QuestionTile({required this.text, required this.onTap});
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: Theme.of(context).dividerColor)),
            child: Row(children: [
              const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: NvColors.paramo),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: const TextStyle(fontSize: 15, color: NvColors.texto))),
              const Icon(Icons.chevron_right_rounded, color: NvColors.muted),
            ]),
          ),
        ),
      );
}

/// Identificación asistida por rasgos que describen los guiones (sin cámara ni clasificador inventado).
class IdentifyScreen extends StatefulWidget {
  const IdentifyScreen({super.key});
  @override
  State<IdentifyScreen> createState() => _IdentifyScreenState();
}

class _IdentifyScreenState extends State<IdentifyScreen> {
  String _group = 'planta';
  Map<String, dynamic>? _result;

  static const _groups = {
    'planta': ['hojas_peludas', 'coral'],
    'animal': ['ave_planeando'],
    'paisaje': ['rocas_grietas', 'rocas_rojizas', 'rocas_rayas', 'arena_viento', 'rocas_planas', 'agua_gotas'],
  };

  IconData _icon(String id) => switch (id) {
        'hojas_peludas' || 'coral' => Icons.spa_outlined,
        'ave_planeando' => Icons.flutter_dash,
        'arena_viento' => Icons.waves_rounded,
        'agua_gotas' => Icons.water_drop_outlined,
        _ => Icons.terrain_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final all = asMaps(app.engine!.identify()['observations']);
    final visible = all.where((o) => _groups[_group]!.contains(str(o['id']))).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Identificación asistida')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
          const ScreenIntro(eyebrow: 'Una mirada curiosa', title: '¿Qué estás observando?', subtitle: 'Observa con respeto. Una coincidencia no confirma una especie.'),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: NvColors.beige, borderRadius: BorderRadius.circular(10)),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.auto_awesome_outlined, size: 15, color: NvColors.texto),
                SizedBox(width: 6),
                Text('Según los rasgos que describen los guiones', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
          const SizedBox(height: 18),
          Text('¿Es una planta, un animal o el paisaje?', style: t.titleMedium),
          const SizedBox(height: 10),
          Row(children: [
            for (final (g, label, icon) in [('planta', 'Una planta', Icons.spa_outlined), ('animal', 'Un animal', Icons.flutter_dash), ('paisaje', 'Rocas o paisaje', Icons.terrain_rounded)]) ...[
              Expanded(
                child: ChoiceTile(
                  icon: icon,
                  label: label,
                  selected: _group == g,
                  onTap: () => setState(() {
                    _group = g;
                    _result = null;
                  }),
                ),
              ),
              if (g != 'paisaje') const SizedBox(width: 10),
            ],
          ]),
          const SizedBox(height: 18),
          Text('¿Qué ves?', style: t.titleMedium),
          const SizedBox(height: 10),
          for (final o in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: _result?['observation']?['id'] == o['id'] ? NvColors.salvia : Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() => _result = app.engine!.identify(str(o['id']))),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 60),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: Theme.of(context).dividerColor)),
                    child: Row(children: [
                      Icon(_icon(str(o['id'])), color: const Color(0xFF8A5A3B)),
                      const SizedBox(width: 12),
                      Expanded(child: Text(str(o['label']), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: NvColors.texto))),
                    ]),
                  ),
                ),
              ),
            ),
          if (_result != null) ...[
            const SizedBox(height: 12),
            _IdentifyResult(result: _result!),
          ],
          const SizedBox(height: 16),
          Text('Sin cámara: no hay un modelo de visión validado para las especies del parque y un clasificador genérico daría identificaciones falsas.',
              style: t.bodySmall),
        ]),
      ),
    );
  }
}

class _IdentifyResult extends StatelessWidget {
  const _IdentifyResult({required this.result});
  final Map<String, dynamic> result;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cands = asMaps(result['candidates']);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: NvColors.paramo, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [Icon(Icons.visibility_outlined, color: NvColors.bosque), SizedBox(width: 8), Text('Posibles coincidencias', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: NvColors.bosque))]),
        const SizedBox(height: 10),
        for (final c in cands) ...[
          Text(str(c['name']), style: t.titleLarge),
          if (str(c['scientific']).isNotEmpty) Text(str(c['scientific']), style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
          const SizedBox(height: 6),
          for (final ev in asMaps(c['evidence']))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
                Text(str(ev['text']), style: const TextStyle(fontSize: 15, color: NvColors.texto)),
                if (asMap(ev['citation']) != null) CitationChip(citation: asMap(ev['citation'])!, compact: true, onOpen: (x) => openSource(context, x)),
              ]),
            ),
          if (str(c['no_traits']).isNotEmpty) Text(str(c['no_traits']), style: t.bodyMedium),
          if (asMaps(c['where']).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 10),
              child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                const Text('Dónde lo registran: ', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                for (final w in asMaps(c['where']))
                  if (asMap(w['citation']) != null)
                    CitationChip(citation: asMap(w['citation'])!, compact: false, onOpen: (x) => openSource(context, x)),
              ]),
            ),
          if (str(c['caution']).isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: InfoCard(text: str(c['caution']))),
        ],
        if (str(result['note']).isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: InfoCard(tone: InfoTone.beige, icon: Icons.info_outline, text: str(result['note']))),
        InfoCard(tone: InfoTone.amber, icon: Icons.warning_amber_rounded, text: str(result['certainty'])),
      ]),
    );
  }
}
