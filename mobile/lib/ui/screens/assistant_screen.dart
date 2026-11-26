import 'package:material_ui/material_ui.dart';

import '../../services/llm_service.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets.dart';

class _Turn {
  _Turn(this.question, this.station);
  final String question;
  final String? station;
  Map<String, dynamic>? preview; // texto literal inmediato
  Map<String, dynamic>? response; // respuesta final verificada
  bool llmPending = false;
}

const _suggested = [
  (Icons.flutter_dash, '¿Dónde podría observar un cóndor?', null),
  (Icons.spa_outlined, '¿Qué papel cumple el frailejón en este lugar?', 'aguacerales'),
  (Icons.waves_rounded, '¿Por qué debemos evitar pisar las dunas?', 'arenales'),
  (Icons.terrain_rounded, '¿Qué proceso explica las fracturas y cuál explica el color?', 'lunares'),
  (Icons.auto_stories_outlined, '¿Qué significa Kumanday?', 'tumbas'),
  (Icons.warning_amber_rounded, '¿Cuál es la alerta del volcán hoy?', null),
];

/// Asistente offline: no es la pantalla principal y no guarda conversaciones.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _turns = <_Turn>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  String? _station;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (app.pendingQuestion != null) {
      final q = app.pendingQuestion!;
      final st = app.pendingStation;
      app.pendingQuestion = null;
      app.pendingStation = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _ask(q, station: st));
    }
  }

  Future<void> _ask(String question, {String? station, String? detail}) async {
    final q = question.trim();
    if (q.isEmpty || _busy) return;
    final app = AppScope.read(context);
    final turn = _Turn(q, station ?? _station);
    setState(() {
      _turns.add(turn);
      _busy = true;
    });
    _input.clear();
    _scrollToEnd();
    try {
      await for (final ev in app.engine!.askEvents(q, station: turn.station, detail: detail ?? app.detail, level: app.level)) {
        if (!mounted) return;
        if (ev['event'] == 'evidence') {
          setState(() {
            turn.preview = asMap(ev['answer']);
            turn.llmPending = ev['llm_pending'] == true;
          });
        } else if (ev['event'] == 'final') {
          setState(() => turn.response = asMap(ev['response']));
        }
        _scrollToEnd();
      }
    } catch (e) {
      setState(() => turn.response = {
            'status': 'abstained',
            'question': q,
            'answer': {'sentences': [{'text': 'Ocurrió un problema local. Consulta a tu guía o al personal del parque.', 'kind': 'nota'}]},
            'citations': [],
            'notices': [],
            'badges': [],
          });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final stations = app.stations;
    final (modeTitle, modeText) = switch (app.llm.state) {
      LlmState.ready => ('IA local en tu teléfono', '${app.llm.label}. Redacta solo con los guiones y cada oración se verifica.'),
      LlmState.loading => ('Cargando la IA local…', 'Mientras tanto respondo con el texto literal de los guiones.'),
      _ => ('Modo Lite verificado', 'Respuestas literales de los guiones con su página, sin modelo generativo.'),
    };
    return SafeArea(
      bottom: false,
      child: Column(children: [
        NvHeader(onSettings: () => openSettings(context)),
        Expanded(
          child: ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(20, 4, 20, 16), children: [
            const ScreenIntro(eyebrow: 'Tu compañero en el páramo', title: 'Pregúntale a NevadIA'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: Theme.of(context).dividerColor)),
              child: Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: NvColors.salvia, borderRadius: BorderRadius.circular(14)),
                  child: const Center(child: MountainMark(size: 28)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(modeTitle, style: t.titleMedium),
                    const SizedBox(height: 2),
                    Text(modeText, style: t.bodySmall),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(label: Text('Todo el recorrido', style: TextStyle(color: _station == null ? Colors.white : NvColors.texto)), selected: _station == null, onSelected: (_) => setState(() => _station = null)),
                ),
                for (final s in stations)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(str(s['name']), style: TextStyle(color: _station == s['id'] ? Colors.white : NvColors.texto)),
                      selected: _station == s['id'],
                      onSelected: (_) => setState(() => _station = str(s['id'])),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            if (_turns.isEmpty) ...[
              for (final (icon, q, st) in _suggested)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _ask(q, station: st),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 58),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: Theme.of(context).dividerColor)),
                        child: Row(children: [
                          Icon(icon, color: NvColors.paramo, size: 20),
                          const SizedBox(width: 12),
                          Expanded(child: Text(q, style: const TextStyle(fontSize: 15, color: NvColors.texto))),
                          const Icon(Icons.chevron_right_rounded, color: NvColors.muted),
                        ]),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              Text('No se guardan tus conversaciones. Para información actual o de seguridad, consulta al guía.', style: t.bodySmall),
            ],
            for (final turn in _turns) ...[
              _UserBubble(text: turn.question),
              const SizedBox(height: 10),
              if (turn.response != null)
                AnswerCard(
                  response: turn.response!,
                  onMore: (q, st) => _ask(q, station: st, detail: 'ampliar'),
                )
              else
                _Progress(preview: turn.preview, llmPending: turn.llmPending),
              const SizedBox(height: 18),
            ],
          ]),
        ),
        _InputBar(controller: _input, busy: _busy, onSend: () => _ask(_input.text)),
      ]),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            color: NvColors.bosque,
            borderRadius: BorderRadius.only(topLeft: Radius.circular(18), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(4)),
          ),
          child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w500)),
        ),
      );
}

class _Progress extends StatelessWidget {
  const _Progress({required this.preview, required this.llmPending});
  final Map<String, dynamic>? preview;
  final bool llmPending;
  @override
  Widget build(BuildContext context) {
    final steps = <(String, bool, bool)>[
      ('Buscando en los guiones oficiales', preview != null, preview == null),
      if (preview != null) ('Evidencia encontrada en el guion', true, false),
      if (preview != null && llmPending) ('Redactando con la IA local y verificando cada oración', false, true),
    ];
    final previewText = asMaps(preview?['sentences']).map((s) => str(s['text'])).join(' ');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: Theme.of(context).dividerColor)),
      child: Semantics(
        liveRegion: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (label, done, doing) in steps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: done
                      ? const Icon(Icons.check_circle_rounded, color: NvColors.paramo, size: 20)
                      : (doing ? const CircularProgressIndicator(strokeWidth: 2.4, color: NvColors.glaciar) : const SizedBox()),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: done ? NvColors.bosque : NvColors.texto))),
              ]),
            ),
          if (previewText.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: NvColors.beige, borderRadius: BorderRadius.circular(12)),
              child: Text('«$previewText»', style: const TextStyle(fontSize: 14.5, height: 1.45, color: NvColors.texto)),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Tarjeta de respuesta: oraciones con su cita, insignias, avisos, contexto, remisión y fuentes.
class AnswerCard extends StatelessWidget {
  const AnswerCard({super.key, required this.response, required this.onMore});
  final Map<String, dynamic> response;
  final void Function(String question, String? station) onMore;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final status = str(response['status']);
    final citations = asMaps(response['citations']);
    final sentences = asMaps(asMap(response['answer'])?['sentences']);
    final badges = (response['badges'] as List?)?.map((b) => '$b').toSet().toList() ?? const [];
    final notices = asMaps(response['notices']);
    final context0 = asMap(response['context']);
    final referral = str(response['referral']);
    final (headBg, headFg, headIcon, headText) = switch (status) {
      'abstained' || 'clarify' => (NvColors.ambarBg, NvColors.ambar, Icons.info_outline_rounded, status == 'clarify' ? '¿Me cuentas un poco más?' : 'Sin información oficial suficiente'),
      'referred' => (NvColors.rojoBg, NvColors.rojo, Icons.support_agent_rounded, 'Consulta al personal del parque'),
      'refused' => (NvColors.rojoBg, NvColors.rojo, Icons.shield_outlined, 'No puedo hacer eso'),
      _ => (NvColors.salvia, NvColors.bosque, Icons.verified_outlined, 'Respuesta con fuente'),
    };
    Map<String, dynamic>? cite(dynamic n) {
      final i = (n is num) ? n.toInt() : int.tryParse('$n');
      if (i == null || i < 1 || i > citations.length) return null;
      return citations[i - 1];
    }

    final speakText = [...sentences.map((s) => str(s['text'])), if (referral.isNotEmpty) referral].join(' ');
    final timings = asMap(response['timings_ms']) ?? const {};
    final llm = asMap(response['llm']);
    final meta = [
      _modeLabel(str(response['mode'])),
      if (response['cached'] == true) 'caché de esta sesión',
      '${timings['total'] ?? '?'} ms',
      if (llm != null && llm['gen_tokens'] != null) '${llm['gen_tokens']} tokens',
      'conocimiento v${response['kb_version'] ?? 1}',
      str(response['model']),
    ].where((x) => x.isNotEmpty).join(' · ');
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: headBg, width: 2)),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        liveRegion: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            color: headBg,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              Icon(headIcon, color: headFg, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(headText, style: TextStyle(color: headFg, fontWeight: FontWeight.w800, fontSize: 14.5))),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final s in sentences)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: s['kind'] == 'literal' ? const EdgeInsets.only(left: 10) : EdgeInsets.zero,
                  decoration: s['kind'] == 'literal'
                      ? const BoxDecoration(border: Border(left: BorderSide(color: NvColors.dorado, width: 3)))
                      : null,
                  child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
                    Text(s['kind'] == 'literal' ? '«${str(s['text']).replaceAll(RegExp(r'^«|»\.?$'), '')}»' : str(s['text']),
                        style: TextStyle(fontSize: 16, height: 1.5, color: NvColors.texto, fontWeight: s['kind'] == 'regla' ? FontWeight.w700 : FontWeight.w400)),
                    if (cite(s['cite']) != null) CitationChip(citation: cite(s['cite'])!, compact: true, onOpen: (c) => openSource(context, c)),
                  ]),
                ),
              if (badges.isNotEmpty) ...[
                Wrap(spacing: 6, runSpacing: 6, children: [for (final b in badges) if (badgeLabels.containsKey(b)) BadgeChip(b)]),
                const SizedBox(height: 10),
              ],
              for (final n in notices)
                if (str(n['text']).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InfoCard(
                      tone: switch (str(n['type'])) {
                        'contradiction' || 'dated' => InfoTone.amber,
                        'cultural' => InfoTone.violet,
                        'health' => InfoTone.red,
                        _ => InfoTone.beige,
                      },
                      icon: switch (str(n['type'])) {
                        'contradiction' || 'dated' || 'health' => Icons.warning_amber_rounded,
                        'cultural' => Icons.auto_stories_outlined,
                        _ => Icons.info_outline,
                      },
                      text: str(n['text']),
                    ),
                  ),
              if (context0 != null && asMaps(context0['sentences']).isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFF2F8FB), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFA9CCE0))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(context0['title']), style: const TextStyle(color: NvColors.glaciar, fontWeight: FontWeight.w800, fontSize: 13.5)),
                    const SizedBox(height: 6),
                    for (final s in asMaps(context0['sentences']))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
                          Text(str(s['text']), style: const TextStyle(fontSize: 14.5, color: NvColors.texto)),
                          if (cite(s['cite']) != null) CitationChip(citation: cite(s['cite'])!, compact: true, onOpen: (c) => openSource(context, c)),
                        ]),
                      ),
                  ]),
                ),
              if (referral.isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: NvColors.bosque, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    const Icon(Icons.support_agent_rounded, color: Colors.white),
                    const SizedBox(width: 10),
                    Expanded(child: Text(referral, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14.5))),
                  ]),
                ),
              if (citations.isNotEmpty) ...[
                const Text('Fuentes', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: NvColors.texto)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final c in citations) CitationChip(citation: c, onOpen: (x) => openSource(context, x))]),
                const SizedBox(height: 10),
              ],
              Row(children: [
                if (response['more_available'] == true && status == 'answered')
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => onMore(str(response['question']), response['station'] as String?),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Ampliar'),
                    ),
                  ),
                if (response['more_available'] == true && status == 'answered') const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => app.speech.toggle(speakText),
                    icon: const Icon(Icons.volume_up_outlined),
                    label: const Text('Escuchar'),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              Text(meta, style: const TextStyle(fontSize: 11.5, color: NvColors.muted)),
              const SizedBox(height: 10),
            ]),
          ),
        ]),
      ),
    );
  }

  static String _modeLabel(String mode) => switch (mode) {
        'politica' => 'Política del Guardián',
        'verificada' => 'Respuesta verificada',
        'discrepancia' => 'Registro de diferencias',
        'grafo' => 'Grafo de conocimiento',
        'literal' => 'Texto literal',
        'ia_local_verificada' => 'IA local + verificación',
        'literal_normativo' => 'Texto normativo literal',
        'abstencion' => 'Abstención segura',
        'estacion' => 'Resumen de estación',
        'aviso_vigente' => 'Aviso vigente',
        _ => mode,
      };
}

class _InputBar extends StatelessWidget {
  const _InputBar({required this.controller, required this.busy, required this.onSend});
  final TextEditingController controller;
  final bool busy;
  final VoidCallback onSend;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: BoxDecoration(color: NvColors.nieve, border: Border(top: BorderSide(color: Theme.of(context).dividerColor))),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: controller,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(hintText: '¿Qué te gustaría saber?'),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 56,
            height: 56,
            child: FilledButton(
              onPressed: busy ? null : onSend,
              style: FilledButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(56, 56), backgroundColor: NvColors.paramo),
              child: busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : const Icon(Icons.send_rounded, semanticLabel: 'Enviar pregunta'),
            ),
          ),
        ]),
      );
}

