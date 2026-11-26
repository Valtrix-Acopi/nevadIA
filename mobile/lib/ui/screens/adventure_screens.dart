import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../media.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';
import 'explore_screens.dart';

/// Mi aventura: crear una experiencia personalizada y el pasaporte ecológico (todo en memoria).
class AdventureScreen extends StatelessWidget {
  const AdventureScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final exp = app.experience;
    final stops = asMaps(exp?['stops']);
    return SafeArea(
      bottom: false,
      child: ListView(padding: EdgeInsets.zero, children: [
        NvHeader(onSettings: () => openSettings(context)),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const ScreenIntro(eyebrow: 'A tu propio ritmo', title: 'Tu próxima aventura', subtitle: 'Comienza con aquello que despierta tu curiosidad.'),
            const SizedBox(height: 20),
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(children: [
                Image.asset(NvMedia.paisaje, height: 220, width: double.infinity, fit: BoxFit.cover, excludeFromSemantics: true, cacheWidth: 1100),
                const Positioned(top: 12, right: 12, child: AiBadge()),
              ]),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreateAdventureScreen())),
              icon: const Icon(Icons.auto_awesome),
              label: const Row(children: [Expanded(child: Text('Crear mi aventura')), Icon(Icons.arrow_forward_rounded)]),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PassportScreen())),
              icon: const Icon(Icons.emoji_events_outlined),
              label: Text('Mi pasaporte ecológico · ${app.stamps.length}/5 sellos'),
            ),
            if (stops.isNotEmpty) ...[
              const SizedBox(height: 26),
              const SectionTitle('Tu aventura actual'),
              ImageCard(
                image: NvMedia.stations[str(asMap(stops.first['station'])?['id'])] ?? NvMedia.portada,
                badge: 'Ilustración oficial del reto',
                label: '${stops.length} ${stops.length == 1 ? 'estación' : 'estaciones'}',
                title: (exp?['entities'] as List?)?.take(3).join(', ') ?? 'Mi aventura',
                subtitle: 'Toca para ver el recorrido sugerido según los guiones',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ExperienceScreen(title: 'Mi aventura'))),
              ),
            ],
            if (app.savedEntities.isNotEmpty) ...[
              const SizedBox(height: 22),
              Text('Guardado en esta sesión', style: t.titleMedium),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in app.catalog.where((e) => app.savedEntities.contains(entityId(e))))
                  ActionChip(
                    label: Text(str(e['name'])),
                    avatar: const Icon(Icons.bookmark_rounded, size: 18, color: NvColors.paramo),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SpeciesDetailScreen(entity: e))),
                  ),
              ]),
            ],
            const SizedBox(height: 18),
            Text('Sin nombres, sin cuentas. Tu aventura vive solo en esta sesión.', textAlign: TextAlign.center, style: t.bodySmall),
          ]),
        ),
      ]),
    );
  }
}

class _Interest {
  const _Interest(this.label, this.icon, {this.interest, this.text});
  final String label;
  final IconData icon;
  final String? interest;
  final String? text;
}

const _interests = [
  _Interest('Cóndor de los Andes', Icons.flutter_dash, text: 'cóndor'),
  _Interest('Frailejones', Icons.spa_outlined, text: 'frailejones'),
  _Interest('Animales', Icons.pets_outlined, interest: 'fauna'),
  _Interest('Paisajes volcánicos', Icons.landscape_outlined, interest: 'geologia'),
  _Interest('Agua', Icons.water_drop_outlined, interest: 'agua'),
  _Interest('Glaciar y clima', Icons.ac_unit_rounded, interest: 'glaciar'),
  _Interest('Historia y cultura', Icons.auto_stories_outlined, interest: 'cultura'),
  _Interest('Conservación', Icons.eco_outlined, interest: 'conservacion'),
];

class CreateAdventureScreen extends StatefulWidget {
  const CreateAdventureScreen({super.key});
  @override
  State<CreateAdventureScreen> createState() => _CreateAdventureScreenState();
}

class _CreateAdventureScreenState extends State<CreateAdventureScreen> {
  final Set<int> _sel = {};

  void _create() {
    final app = AppScope.read(context);
    final picked = _sel.map((i) => _interests[i]).toList();
    final interests = picked.where((p) => p.interest != null).map((p) => p.interest!).toList();
    final text = picked.where((p) => p.text != null).map((p) => p.text!).join(' y ');
    final exp = app.engine!.explore(interests: interests, text: text.isEmpty ? null : 'Quiero conocer $text');
    app.update(() => app.experience = exp);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const ExperienceScreen(title: 'Mi aventura')));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Crear mi aventura')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
          const ScreenIntro(eyebrow: 'Tu curiosidad marca el camino', title: '¿Qué te gustaría descubrir?', subtitle: 'Elige lo que te inspira. Puedes seleccionar varios intereses.'),
          const SizedBox(height: 18),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _interests.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.55),
            itemBuilder: (context, i) => ChoiceTile(
              icon: _interests[i].icon,
              label: _interests[i].label,
              selected: _sel.contains(i),
              onTap: () => setState(() => _sel.contains(i) ? _sel.remove(i) : _sel.add(i)),
            ),
          ),
          const SizedBox(height: 22),
          Text('¿Cómo prefieres explorar?', style: t.titleMedium),
          const SizedBox(height: 10),
          Segmented(
            options: const [('sencilla', 'De forma sencilla'), ('detalle', 'En detalle')],
            value: app.experienceMode,
            onChanged: (v) => app.update(() {
              app.experienceMode = v;
              app.explanations = v == 'detalle' ? 'detalladas' : 'sencillas';
            }),
          ),
          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: _sel.isEmpty ? null : _create,
            icon: const Icon(Icons.auto_awesome),
            label: const Row(children: [Expanded(child: Text('Crear mi aventura')), Icon(Icons.arrow_forward_rounded)]),
          ),
          const SizedBox(height: 10),
          Text('Sin nombres, sin cuentas. Solo tu curiosidad.', textAlign: TextAlign.center, style: t.bodySmall),
        ]),
      ),
    );
  }
}

/// Experiencia personalizada: estaciones relacionadas, cómo reconocer, observación responsable y fuentes.
class ExperienceScreen extends StatelessWidget {
  const ExperienceScreen({super.key, required this.title});
  final String title;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final exp = app.experience ?? const {};
    final stops = asMaps(exp['stops']);
    final detailed = app.experienceMode == 'detalle';
    final stations = {for (final s in app.stations) str(s['id']): s};
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 28), children: [
          if (exp['blocked'] == true)
            InfoCard(tone: InfoTone.red, icon: Icons.support_agent_rounded, text: str(exp['message']))
          else if (stops.isEmpty)
            const InfoCard(tone: InfoTone.amber, icon: Icons.info_outline, text: 'No encontré relaciones documentadas para esos intereses. Prueba con cóndor, frailejones, agua o rocas.')
          else ...[
            ScreenIntro(
              eyebrow: 'Tu experiencia educativa',
              title: (exp['entities'] as List?)?.take(4).join(' · ') ?? 'Tu aventura',
              subtitle: 'Paradas donde los guiones documentan lo que te interesa, en el orden del recorrido.',
            ),
            const SizedBox(height: 18),
            for (final (i, stop) in stops.indexed) ...[
              _StopCard(stop: stop, index: i + 1, detailed: detailed, station: stations[str(asMap(stop['station'])?['id'])]),
              const SizedBox(height: 14),
            ],
            for (final n in (exp['notes'] as List? ?? const []))
              Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('• $n', style: t.bodySmall)),
          ],
        ]),
      ),
    );
  }
}

class _StopCard extends StatelessWidget {
  const _StopCard({required this.stop, required this.index, required this.detailed, required this.station});
  final Map<String, dynamic> stop;
  final int index;
  final bool detailed;
  final Map<String, dynamic>? station;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final st = asMap(stop['station']) ?? const {};
    final id = str(st['id']);
    final items = asMaps(stop['items']);
    final observar = asMaps(station?['cards']).where((c) => c['type'] == 'observar').toList();
    final stamped = app.stamps.contains(id);
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Theme.of(context).dividerColor)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Stack(children: [
          Image.asset(NvMedia.stations[id] ?? NvMedia.portada, height: 130, width: double.infinity, fit: BoxFit.cover, excludeFromSemantics: true, cacheWidth: 900),
          Positioned(
            left: 12,
            top: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: NvColors.bosque, borderRadius: BorderRadius.circular(20)),
              child: Text('Parada $index · ${st['altitude'] ?? ''}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(str(st['name']), style: t.headlineSmall),
            Text(str(st['theme']), style: t.bodyMedium),
            for (final it in items) ...[
              const Divider(height: 26),
              Text(str(it['name']), style: t.titleMedium),
              if (str(it['scientific']).isNotEmpty) Text(str(it['scientific']), style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
              const SizedBox(height: 6),
              for (final r in asMaps(it['relations']).take(detailed ? 4 : 1))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
                    Text('${str(r['rel'])[0].toUpperCase()}${str(r['rel']).substring(1)}: «${str(asMap(r['citation'])?['quote'])}»',
                        style: const TextStyle(fontSize: 14.5, color: NvColors.texto)),
                    if (asMap(r['citation']) != null) CitationChip(citation: asMap(r['citation'])!, compact: true, onOpen: (c) => openSource(context, c)),
                  ]),
                ),
              for (final rc in asMaps(it['recognize']).take(detailed ? 3 : 1))
                Container(
                  margin: const EdgeInsets.only(top: 4, bottom: 6),
                  padding: const EdgeInsets.only(left: 10),
                  decoration: const BoxDecoration(border: Border(left: BorderSide(color: NvColors.paramo, width: 3))),
                  child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
                    Text('Cómo reconocerlo: ${str(rc['text'])}', style: const TextStyle(fontSize: 14.5, color: NvColors.texto)),
                    if (asMap(rc['citation']) != null) CitationChip(citation: asMap(rc['citation'])!, compact: true, onOpen: (c) => openSource(context, c)),
                  ]),
                ),
              if (str(it['caution']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: InfoCard(text: str(it['caution']))),
            ],
            if (observar.isNotEmpty) ...[
              const Divider(height: 26),
              const Eyebrow('Actividad de observación responsable'),
              const SizedBox(height: 6),
              Text(str(observar.first['text']), style: const TextStyle(fontSize: 15, color: NvColors.texto)),
              const SizedBox(height: 6),
              Text('Desde el sendero y siguiendo las indicaciones de tu guía.', style: t.bodySmall),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => app.update(() => stamped ? app.stamps.remove(id) : app.stamps.add(id)),
              icon: Icon(stamped ? Icons.verified_rounded : Icons.workspace_premium_outlined, color: stamped ? NvColors.dorado : null),
              label: Text(stamped ? 'Sellado en tu pasaporte' : 'Lo observé: sellar pasaporte'),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Pasaporte ecológico: sellos por estación al completar la actividad educativa (solo en esta sesión).
class PassportScreen extends StatelessWidget {
  const PassportScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final stations = app.stations;
    final done = app.stamps.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Mi pasaporte ecológico')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 28), children: [
          const ScreenIntro(eyebrow: 'Aprender sin dejar huella', title: 'Tu pasaporte del páramo', subtitle: 'Sella cada estación al completar su actividad de observación. No hay competencia: el premio es comprender el páramo.'),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: NvColors.bosque, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              const Icon(Icons.emoji_events_rounded, color: NvColors.dorado, size: 34),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$done de ${stations.length} sellos', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(value: stations.isEmpty ? 0 : done / stations.length, minHeight: 8, color: NvColors.dorado, backgroundColor: const Color(0xFF2E5A44)),
                  ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 18),
          for (final s in stations) _PassportRow(station: s),
          const SizedBox(height: 10),
          Text('Tu pasaporte vive solo en esta sesión: no se guarda ni se comparte.', textAlign: TextAlign.center, style: t.bodySmall),
        ]),
      ),
    );
  }
}

class _PassportRow extends StatelessWidget {
  const _PassportRow({required this.station});
  final Map<String, dynamic> station;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final id = str(station['id']);
    final stamped = app.stamps.contains(id);
    final cards = asMaps(station['cards']);
    final activity = cards.isEmpty ? '' : str(cards.first['text']);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: stamped ? const Color(0xFFFBF6E9) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: stamped ? NvColors.dorado : Theme.of(context).dividerColor, width: stamped ? 1.6 : 1),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(shape: BoxShape.circle, color: stamped ? NvColors.dorado : NvColors.salvia),
          child: Icon(stamped ? Icons.verified_rounded : iconForStation(id), color: stamped ? Colors.white : NvColors.bosque),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(str(station['name']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: NvColors.texto)),
            const SizedBox(height: 4),
            Text('Observa: $activity', style: const TextStyle(fontSize: 14, color: NvColors.muted, height: 1.4)),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(48, 44), foregroundColor: NvColors.bosque),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StationDetailScreen(station: station))),
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(stamped ? 'Repasar la estación' : 'Hacer la actividad'),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
