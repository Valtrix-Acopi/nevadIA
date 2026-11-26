import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/auth_service.dart';
import '../../state/app_state.dart';
import '../media.dart';
import '../theme.dart';
import '../widgets.dart';
import 'info_screens.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NvColors.bosque,
      body: SafeArea(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.85, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutBack,
              builder: (context, v, child) => Transform.scale(scale: v, child: child),
              child: const NvLogo(light: true, scale: 1.6),
            ),
            const SizedBox(height: 28),
            const Text('Donde termina la señal,\ncomienza la inteligencia.',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 16, height: 1.4, fontWeight: FontWeight.w500)),
            const SizedBox(height: 36),
            const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: NvColors.dorado)),
            const SizedBox(height: 12),
            const Text('Preparando el conocimiento del páramo…', style: TextStyle(color: Color(0xFFCFE0C5), fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}

class ErrorScreen extends StatelessWidget {
  const ErrorScreen({super.key, required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: InfoCard(tone: InfoTone.red, icon: Icons.error_outline, title: 'No se pudo iniciar NevadIA', text: message),
          ),
        ),
      );
}

/// Bienvenida y activación con autorización anónima de 24 horas (sin cuentas, sin datos personales).
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _controller = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _activate([String? raw]) async {
    final text = (raw ?? _controller.text).trim();
    if (text.isEmpty) {
      setState(() => _error = 'Pega el código de autorización que te entregaron en la taquilla.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await AppScope.read(context).activate(text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = r.state == AuthState.valid ? null : r.message;
    });
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) {
      _controller.text = data!.text!.trim();
      await _activate();
    }
  }

  void _showActivationSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: NvColors.nieve,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: StatefulBuilder(builder: (ctx, setSheet) {
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Eyebrow('Activación sin internet'),
            const SizedBox(height: 8),
            Text('Tu autorización de 24 horas', style: Theme.of(ctx).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text('La recibes al ingresar al parque (taquilla de Brisas o tu guía). Ábrela con NevadIA o pega aquí el código.',
                style: Theme.of(ctx).textTheme.bodyMedium),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              minLines: 2,
              maxLines: 4,
              style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
              decoration: const InputDecoration(hintText: 'NV1.…'),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(onPressed: _paste, icon: const Icon(Icons.content_paste_rounded), label: const Text('Pegar')),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          await _activate();
                          if (ctx.mounted && _error == null) Navigator.of(ctx).pop();
                          setSheet(() {});
                        },
                  child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : const Text('Activar'),
                ),
              ),
            ]),
            if (_error != null) ...[const SizedBox(height: 12), InfoCard(tone: InfoTone.amber, icon: Icons.info_outline, text: _error!)],
          ]);
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(padding: EdgeInsets.zero, children: [
          NvHeader(onSettings: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccessibilityScreen()))),
          SizedBox(
            height: 320,
            child: Stack(fit: StackFit.expand, children: [
              Image.asset(NvMedia.frailejones, fit: BoxFit.cover, excludeFromSemantics: true),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xCC0E2419)]),
                ),
              ),
              const Positioned(top: 14, right: 14, child: AiBadge()),
              const Positioned(
                left: 20,
                bottom: 22,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  NvLogo(light: true, scale: 1.45),
                  SizedBox(height: 14),
                  Text('Donde termina la señal,\ncomienza la inteligencia.',
                      style: TextStyle(color: Colors.white, fontSize: 16, height: 1.35, fontWeight: FontWeight.w600)),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 30),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Eyebrow('Bienvenido al páramo'),
              const SizedBox(height: 10),
              Semantics(header: true, child: Text('Tu aventura\ncomienza aquí.', style: t.displaySmall)),
              const SizedBox(height: 12),
              Text('Explora Los Nevados. Descubre especies, paisajes e historias con un compañero que respeta la naturaleza y te muestra la fuente oficial de cada respuesta.',
                  style: t.bodyMedium),
              const SizedBox(height: 18),
              const Wrap(spacing: 18, runSpacing: 8, children: [
                Pill(icon: Icons.wifi_off_rounded, label: 'Funciona sin conexión'),
                Pill(icon: Icons.verified_user_outlined, label: 'Sin crear una cuenta'),
              ]),
              const SizedBox(height: 20),
              const InfoCard(
                text: 'Autorización anónima de 24 horas. Se valida en tu teléfono, sin internet, y no contiene datos personales.',
              ),
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: _showActivationSheet,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded),
                label: const Text('Comenzar a explorar'),
              ),
              const SizedBox(height: 14),
              Text('NevadIA no reemplaza a tu guía: en temas de seguridad, clima o accesos, sigue siempre sus indicaciones.',
                  textAlign: TextAlign.center, style: t.bodySmall),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Autorización vencida, inválida o reloj inconsistente: la app se bloquea y explica cómo continuar.
class AccessBlockedScreen extends StatelessWidget {
  const AccessBlockedScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final r = app.authResult;
    final t = Theme.of(context).textTheme;
    final (title, icon) = switch (r.state) {
      AuthState.expired => ('Tu autorización terminó', Icons.timer_off_outlined),
      AuthState.clock => ('Revisa la hora del teléfono', Icons.schedule_rounded),
      _ => ('Acceso restringido', Icons.lock_outline_rounded),
    };
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 16, 24, 24), children: [
          const NvLogo(),
          const SizedBox(height: 40),
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: NvColors.salvia, borderRadius: BorderRadius.circular(22)),
            child: Icon(icon, size: 36, color: NvColors.bosque),
          ),
          const SizedBox(height: 22),
          Semantics(header: true, child: Text(title, style: t.headlineMedium)),
          const SizedBox(height: 10),
          Text(r.message ?? 'Necesitas una autorización vigente de UTON para usar NevadIA.', style: t.bodyLarge),
          const SizedBox(height: 18),
          const InfoCard(
            icon: Icons.info_outline,
            text: 'Las autorizaciones duran exactamente 24 horas y no se renuevan solas. Solicita una nueva en la taquilla de Brisas o a tu guía.',
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () async {
              await app.auth.clear();
              await app.refreshAuth();
            },
            icon: const Icon(Icons.key_rounded),
            label: const Text('Ingresar una nueva autorización'),
          ),
        ]),
      ),
    );
  }
}
