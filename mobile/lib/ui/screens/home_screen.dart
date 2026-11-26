import 'package:material_ui/material_ui.dart';

import '../../services/llm_service.dart';
import '../../state/app_state.dart';
import '../media.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';
import 'adventure_screens.dart';
import 'explore_screens.dart';

/// Inicio: «¿Qué quieres descubrir hoy?» — la experiencia principal en ≤ 3 toques.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _quickExperience(BuildContext context, List<String> interests, String title) {
    final app = AppScope.read(context);
    final exp = app.engine!.explore(interests: interests);
    app.update(() => app.experience = exp);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExperienceScreen(title: title)));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final stations = app.stations;
    final catalog = app.catalog;
    final highlights = catalog.where((e) => const ['condor', 'frailejon', 'loricaria', 'gelifraccion', 'dunas'].contains(entityId(e))).toList();
    final remaining = app.authResult.remaining;
    return SafeArea(
      bottom: false,
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: NvHeader(onSettings: () => openSettings(context))),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          sliver: SliverList.list(children: [
            _Hero(onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreateAdventureScreen()))),
            const SizedBox(height: 14),
            _StatusStrip(remaining: remaining, llmState: app.llm.state, llmLabel: app.llm.label),
            const SizedBox(height: 22),
            const SectionTitle('Sigue tu curiosidad', icon: Icons.eco_outlined),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.45,
              children: [
                _CuriosityTile(image: NvMedia.condor, icon: Icons.flutter_dash, label: 'Animales', onTap: () => _quickExperience(context, ['fauna'], 'Animales del páramo')),
                _CuriosityTile(image: NvMedia.frailejones, icon: Icons.spa_outlined, label: 'Plantas', onTap: () => _quickExperience(context, ['flora'], 'Plantas del páramo')),
                _CuriosityTile(image: NvMedia.stations['arenales']!, icon: Icons.landscape_outlined, label: 'Paisajes', onTap: () => _quickExperience(context, ['geologia', 'glaciar'], 'Paisajes y rocas')),
                _CuriosityTile(image: NvMedia.stations['aguacerales']!, icon: Icons.water_drop_outlined, label: 'Agua y conservación', onTap: () => _quickExperience(context, ['agua', 'conservacion'], 'Agua y conservación')),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreateAdventureScreen())),
              icon: const Icon(Icons.auto_awesome),
              label: const Row(children: [Expanded(child: Text('Crear mi aventura')), Icon(Icons.arrow_forward_rounded)]),
            ),
            const SizedBox(height: 26),
            SectionTitle('El recorrido', action: 'Brisas → Tumbas', onAction: () {}),
            SizedBox(
              height: 210,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: stations.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) => _StationCard(station: stations[i]),
              ),
            ),
            const SizedBox(height: 26),
            SectionTitle('Un mundo por descubrir', action: 'Ver todo', onAction: () => app.update(() => app.tab = 1)),
            SizedBox(
              height: 190,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: highlights.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  final e = highlights[i];
                  final img = NvMedia.forEntity(entityId(e), str(e['type']));
                  return _MiniCard(
                    image: img,
                    title: str(e['name']),
                    label: typeLabel(str(e['type'])),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SpeciesDetailScreen(entity: e))),
                  );
                },
              ),
            ),
            const SizedBox(height: 18),
            Text('Contenido: Guion Ecoturístico UTON 2024 y Guion turístico zona norte. Cada dato muestra su página.',
                textAlign: TextAlign.center, style: t.bodySmall),
          ]),
        ),
      ]),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '¿Qué quieres descubrir hoy? Crear mi aventura',
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            height: 230,
            child: Stack(fit: StackFit.expand, children: [
              Image.asset(NvMedia.paisaje, fit: BoxFit.cover, excludeFromSemantics: true, cacheWidth: 1100),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x10000000), Color(0xD20E2419)]),
                ),
              ),
              const Positioned(top: 12, right: 12, child: AiBadge()),
              const Positioned(
                left: 18,
                right: 18,
                bottom: 18,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.place_outlined, size: 14, color: Colors.white),
                    SizedBox(width: 4),
                    Text('PARQUE NACIONAL NATURAL LOS NEVADOS', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
                  ]),
                  SizedBox(height: 8),
                  Text('¿Qué quieres\ndescubrir hoy?', style: TextStyle(color: Colors.white, fontSize: 30, height: 1.1, fontWeight: FontWeight.w700)),
                  SizedBox(height: 6),
                  Text('El páramo tiene una historia para ti.', style: TextStyle(color: Color(0xFFE6EFE0), fontSize: 14, fontWeight: FontWeight.w500)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({required this.remaining, required this.llmState, required this.llmLabel});
  final Duration remaining;
  final LlmState llmState;
  final String llmLabel;
  @override
  Widget build(BuildContext context) {
    final h = remaining.inHours, m = remaining.inMinutes % 60;
    final (ai, aiIcon) = switch (llmState) {
      LlmState.ready => ('IA local activa', Icons.memory_rounded),
      LlmState.loading => ('Cargando IA local…', Icons.hourglass_top_rounded),
      _ => ('Modo Lite verificado', Icons.bolt_rounded),
    };
    return Row(children: [
      Expanded(child: _StatusPill(icon: Icons.verified_user_outlined, text: 'Autorizado · ${h}h ${m}min')),
      const SizedBox(width: 10),
      Expanded(child: _StatusPill(icon: aiIcon, text: ai)),
    ]);
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: NvColors.salvia, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(icon, size: 18, color: NvColors.bosque),
          const SizedBox(width: 8),
          Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: NvColors.bosque))),
        ]),
      );
}

class _CuriosityTile extends StatelessWidget {
  const _CuriosityTile({required this.image, required this.icon, required this.label, required this.onTap});
  final String image, label;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(fit: StackFit.expand, children: [
            Image.asset(image, fit: BoxFit.cover, excludeFromSemantics: true, cacheWidth: 600),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xC0102619)]),
              ),
            ),
            Positioned(
              left: 12,
              bottom: 12,
              right: 8,
              child: Row(children: [
                Icon(icon, color: Colors.white, size: 20),
                const SizedBox(width: 6),
                Flexible(child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _StationCard extends StatelessWidget {
  const _StationCard({required this.station});
  final Map<String, dynamic> station;
  @override
  Widget build(BuildContext context) {
    final id = str(station['id']);
    final facts = asMaps(station['facts']);
    final alt = facts.isEmpty ? '' : str(facts.first['value']);
    final order = (station['order'] as num?)?.toInt() ?? 0;
    return Semantics(
      button: true,
      label: '${station['name']}, ${station['theme']}, $alt',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StationDetailScreen(station: station))),
          child: Container(
            width: 168,
            decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(18)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Image.asset(NvMedia.stations[id] ?? NvMedia.portada, height: 104, width: 168, fit: BoxFit.cover, excludeFromSemantics: true, cacheWidth: 420),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Eyebrow(order == 0 ? 'Inicio' : 'Estación $order'),
                  const SizedBox(height: 4),
                  Text(str(station['name']), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: NvColors.texto)),
                  Text(str(station['theme']), style: const TextStyle(fontSize: 13, color: NvColors.muted)),
                  const SizedBox(height: 2),
                  Text(alt, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: NvColors.glaciar)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _MiniCard extends StatelessWidget {
  const _MiniCard({required this.image, required this.title, required this.label, required this.onTap});
  final String image, title, label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: title,
        child: Material(
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 200,
              child: Stack(fit: StackFit.expand, children: [
                Image.asset(image, fit: BoxFit.cover, excludeFromSemantics: true, cacheWidth: 520),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xD0102619)]),
                  ),
                ),
                Positioned(top: 10, right: 10, child: AiBadge(label: NvMedia.badgeFor(image))),
                Positioned(
                  left: 14,
                  right: 12,
                  bottom: 12,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label.toUpperCase(), style: const TextStyle(color: Color(0xFFCFE3C3), fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.3)),
                    const SizedBox(height: 4),
                    Text(title, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}
