import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Logo: montaña con el punto dorado del frailejón.
class MountainMark extends StatelessWidget {
  const MountainMark({super.key, this.size = 34, this.color = NvColors.bosque});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size * 0.82, child: CustomPaint(painter: _MountainPainter(color)));
}

class _MountainPainter extends CustomPainter {
  _MountainPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width * 0.075
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(s.width * 0.04, s.height * 0.96)
      ..lineTo(s.width * 0.36, s.height * 0.22)
      ..lineTo(s.width * 0.55, s.height * 0.62)
      ..lineTo(s.width * 0.70, s.height * 0.38)
      ..lineTo(s.width * 0.96, s.height * 0.96)
      ..close();
    canvas.drawPath(path, p);
    canvas.drawCircle(Offset(s.width * 0.86, s.height * 0.12), s.width * 0.085, Paint()..color = NvColors.dorado);
  }

  @override
  bool shouldRepaint(covariant _MountainPainter old) => old.color != color;
}

class NvLogo extends StatelessWidget {
  const NvLogo({super.key, this.light = false, this.scale = 1});
  final bool light;
  final double scale;
  @override
  Widget build(BuildContext context) {
    final base = light ? Colors.white : NvColors.bosque;
    final ia = light ? const Color(0xFFB9D7A8) : NvColors.paramo;
    return Semantics(
      label: 'NevadIA, Los Nevados, Colombia',
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        MountainMark(size: 34 * scale, color: base),
        SizedBox(width: 8 * scale),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          RichText(
            text: TextSpan(style: TextStyle(fontFamily: 'Manrope', fontSize: 25 * scale, fontWeight: FontWeight.w800, height: 1.0, letterSpacing: -0.3), children: [
              TextSpan(text: 'Nevad', style: TextStyle(color: base)),
              TextSpan(text: 'IA', style: TextStyle(color: ia)),
            ]),
          ),
          SizedBox(height: 3 * scale),
          Text('LOS NEVADOS · COLOMBIA',
              style: TextStyle(fontFamily: 'Manrope', fontSize: 8.5 * scale, letterSpacing: 2.2, fontWeight: FontWeight.w700, color: base)),
        ]),
      ]),
    );
  }
}

/// Encabezado común: logo, estado sin conexión y acceso a accesibilidad.
class NvHeader extends StatelessWidget {
  const NvHeader({super.key, required this.onSettings, this.statusLabel = 'Sin conexión'});
  final VoidCallback onSettings;
  final String statusLabel;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 8, 6),
      child: Row(children: [
        const NvLogo(),
        const Spacer(),
        Semantics(
          label: 'Funciona sin conexión',
          child: Row(children: [
            Container(width: 7, height: 7, decoration: const BoxDecoration(color: NvColors.paramo, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(statusLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: NvColors.paramo)),
          ]),
        ),
        IconButton(
          tooltip: 'Accesibilidad y ajustes',
          iconSize: 26,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: onSettings,
          icon: const Icon(Icons.tune_rounded, color: NvColors.texto),
        ),
      ]),
    );
  }
}

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color));
}

/// Título de pantalla al estilo del prototipo: etiqueta, título ligero y descripción.
class ScreenIntro extends StatelessWidget {
  const ScreenIntro({super.key, required this.eyebrow, required this.title, this.subtitle});
  final String eyebrow, title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Eyebrow(eyebrow),
      const SizedBox(height: 8),
      Semantics(header: true, child: Text(title, style: t.headlineMedium)),
      if (subtitle != null) ...[const SizedBox(height: 8), Text(subtitle!, style: t.bodyMedium)],
    ]);
  }
}

class AiBadge extends StatelessWidget {
  const AiBadge({super.key, this.label = 'Imagen ilustrativa · IA', this.dark = true});
  final String label;
  final bool dark;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: dark ? NvColors.bosque.withValues(alpha: 0.88) : Colors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: dark ? Colors.white : NvColors.texto)),
      );
}

/// Tarjeta con imagen grande, etiqueta, título y flecha (Explorar, Mi aventura).
class ImageCard extends StatelessWidget {
  const ImageCard({
    super.key,
    required this.image,
    required this.label,
    required this.title,
    this.subtitle,
    this.onTap,
    this.badge = 'Imagen ilustrativa · IA',
    this.height = 170,
  });
  final String image, label, title;
  final String? subtitle, badge;
  final VoidCallback? onTap;
  final double height;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: onTap != null,
      label: '$title. ${subtitle ?? ''}',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(NvTheme.radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(NvTheme.radius)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Stack(children: [
                Image.asset(image, height: height, width: double.infinity, fit: BoxFit.cover, excludeFromSemantics: true, cacheWidth: 900),
                if (badge != null) Positioned(top: 10, right: 10, child: AiBadge(label: badge!)),
              ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 16),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Eyebrow(label),
                      const SizedBox(height: 6),
                      Text(title, style: t.headlineSmall?.copyWith(fontSize: 20)),
                      if (subtitle != null) ...[const SizedBox(height: 4), Text(subtitle!, style: t.bodySmall)],
                    ]),
                  ),
                  if (onTap != null) const Icon(Icons.chevron_right_rounded, size: 28, color: NvColors.texto),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class InfoCard extends StatelessWidget {
  const InfoCard({super.key, required this.text, this.icon = Icons.shield_outlined, this.tone = InfoTone.sage, this.title});
  final String text;
  final String? title;
  final IconData icon;
  final InfoTone tone;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      InfoTone.sage => (NvColors.salvia, NvColors.bosque),
      InfoTone.amber => (NvColors.ambarBg, NvColors.ambar),
      InfoTone.red => (NvColors.rojoBg, NvColors.rojo),
      InfoTone.violet => (NvColors.violetaBg, NvColors.violeta),
      InfoTone.beige => (NvColors.beige, NvColors.texto),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: fg, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (title != null) Text(title!, style: TextStyle(fontWeight: FontWeight.w800, color: fg, fontSize: 14.5)),
            if (title != null) const SizedBox(height: 2),
            Text(text, style: TextStyle(color: fg, fontSize: 14, height: 1.45, fontWeight: FontWeight.w500)),
          ]),
        ),
      ]),
    );
  }
}

enum InfoTone { sage, amber, red, violet, beige }

/// Botón de cita: abre la página del guion con el pasaje resaltado.
class CitationChip extends StatelessWidget {
  const CitationChip({super.key, required this.citation, required this.onOpen, this.compact = false});
  final Map<String, dynamic> citation;
  final void Function(Map<String, dynamic>) onOpen;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final isCard = citation['doc_id'] == 'ficha';
    final label = isCard ? 'Ficha UTON' : '${citation['short_title'] ?? 'Guion'} · p. ${citation['page']}';
    return Semantics(
      button: true,
      label: 'Ver fuente: $label',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onOpen(citation),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFE6F1F7),
            border: Border.all(color: const Color(0xFFA9CCE0)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.menu_book_rounded, size: 15, color: NvColors.glaciar),
            const SizedBox(width: 5),
            Text(compact ? (isCard ? 'Ficha' : 'p. ${citation['page']}') : label,
                style: const TextStyle(color: NvColors.glaciar, fontWeight: FontWeight.w800, fontSize: 12.5)),
          ]),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.icon, this.action, this.onAction});
  final String title;
  final IconData? icon;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 12),
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleLarge))),
          if (icon != null) Icon(icon, color: NvColors.paramo),
          if (action != null)
            TextButton.icon(
              onPressed: onAction,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: Text(action!),
              style: TextButton.styleFrom(foregroundColor: NvColors.paramo, minimumSize: const Size(48, 48)),
            ),
        ]),
      );
}

/// Mosaico seleccionable con ícono (Crear mi aventura, ¿Qué estás observando?).
class ChoiceTile extends StatelessWidget {
  const ChoiceTile({super.key, required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? NvColors.salvia : Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 96),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: selected ? NvColors.bosque : Theme.of(context).dividerColor, width: selected ? 2 : 1),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: NvColors.paramo, size: 28),
              const SizedBox(height: 10),
              Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: NvColors.texto)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Selector segmentado al estilo del prototipo («Sencillas | Detalladas»).
class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.options, required this.value, required this.onChanged});
  final List<(String, String)> options; // (valor, etiqueta)
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: const Color(0xFFEDEFEA), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          for (final (v, label) in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: v == value,
                child: GestureDetector(
                  onTap: () => onChanged(v),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    constraints: const BoxConstraints(minHeight: 48),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: v == value ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(11),
                      boxShadow: v == value ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 6, offset: const Offset(0, 2))] : null,
                    ),
                    child: Text(label, style: TextStyle(fontWeight: v == value ? FontWeight.w700 : FontWeight.w500, color: NvColors.texto)),
                  ),
                ),
              ),
            ),
        ]),
      );
}

class Pill extends StatelessWidget {
  const Pill({super.key, required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: NvColors.texto),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: NvColors.texto)),
      ]);
}

/// Insignias de la respuesta (literal, IA verificada, cultural, con fecha…).
const badgeLabels = {
  'ia_verificada': 'IA local · verificada',
  'literal': 'Texto literal de la fuente',
  'cultural': 'Memoria cultural',
  'fechado': 'Dato con fecha',
  'discrepancia': 'Los guiones difieren',
  'salud': 'Salud: solo educativo',
  'seguridad': 'Seguridad',
  'ficha': 'Ficha revisada',
  'verificada': 'Respuesta verificada',
  'grafo': 'Grafo de conocimiento',
  'estacion': 'Resumen de la estación',
};

class BadgeChip extends StatelessWidget {
  const BadgeChip(this.badge, {super.key});
  final String badge;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (badge) {
      'ia_verificada' => (NvColors.salvia, NvColors.bosque),
      'literal' => (NvColors.beige, const Color(0xFF5B4120)),
      'cultural' => (NvColors.violetaBg, NvColors.violeta),
      'fechado' || 'discrepancia' => (NvColors.ambarBg, NvColors.ambar),
      'salud' || 'seguridad' => (NvColors.rojoBg, NvColors.rojo),
      _ => (const Color(0xFFE6F1F7), NvColors.glaciar),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(badgeLabels[badge] ?? badge, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: fg)),
    );
  }
}
