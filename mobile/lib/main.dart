import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'services/auth_service.dart';
import 'state/app_state.dart';
import 'ui/screens/gate_screens.dart';
import 'ui/screens/shell.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.white,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  final state = AppState();
  state.boot();
  runApp(AppScope(notifier: state, child: const NevadiaApp()));
}

class NevadiaApp extends StatefulWidget {
  const NevadiaApp({super.key});
  @override
  State<NevadiaApp> createState() => _NevadiaAppState();
}

class _NevadiaAppState extends State<NevadiaApp> with WidgetsBindingObserver {
  String? _pendingToken;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pendingToken = _tokenFrom(Uri.tryParse(PlatformDispatcher.instance.defaultRouteName));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Enlace de activación sin internet: `nevadia://activar?t=NV1...` (taquilla, guía o NFC).
  static String? _tokenFrom(Uri? uri) {
    if (uri == null) return null;
    final t = uri.queryParameters['t'];
    if (t != null && t.startsWith('NV1.')) return t;
    return null;
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    final t = _tokenFrom(routeInformation.uri);
    if (t == null) return false;
    await AppScope.read(context).activate(t);
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) AppScope.read(context).refreshAuth();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (_pendingToken != null && app.booted) {
      final t = _pendingToken!;
      _pendingToken = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => app.activate(t));
    }
    return MaterialApp(
      title: 'NevadIA',
      debugShowCheckedModeBanner: false,
      theme: NvTheme.build(highContrast: app.highContrast),
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: app.largeText ? TextScaler.linear(mq.textScaler.scale(1) * 1.25) : mq.textScaler,
            disableAnimations: app.reduceMotion || mq.disableAnimations,
          ),
          child: child!,
        );
      },
      home: const _Gate(),
    );
  }
}

class _Gate extends StatelessWidget {
  const _Gate();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final Widget page;
    if (!app.booted) {
      page = const SplashScreen();
    } else if (app.loadError != null) {
      page = ErrorScreen(message: app.loadError!);
    } else if (app.authorized) {
      page = const Shell();
    } else if (app.authResult.state == AuthState.none) {
      page = const WelcomeScreen();
    } else {
      page = const AccessBlockedScreen();
    }
    return AnimatedSwitcher(duration: const Duration(milliseconds: 350), child: KeyedSubtree(key: ValueKey(page.runtimeType), child: page));
  }
}
