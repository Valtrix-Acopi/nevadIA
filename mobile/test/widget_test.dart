import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nevadia/services/device_services.dart';
import 'package:nevadia/state/app_state.dart';
import 'package:nevadia/ui/screens/assistant_screen.dart';
import 'package:nevadia/ui/screens/gate_screens.dart';
import 'package:nevadia/ui/theme.dart';

Widget _host(Widget child) => AppScope(
      notifier: AppState(),
      child: MaterialApp(theme: NvTheme.build(), home: Scaffold(body: SingleChildScrollView(child: child))),
    );

void main() {
  testWidgets('La tarjeta de respuesta muestra la cita con página, la insignia y la remisión', (tester) async {
    final response = {
      'status': 'answered',
      'mode': 'literal',
      'question': '¿Por qué debemos evitar pisar las dunas?',
      'answer': {
        'sentences': [
          {'text': 'Las dunas entran en las zonas de carácter intangible del PNNN.', 'cite': 1, 'kind': 'literal'},
        ],
      },
      'citations': [
        {'doc_id': 'uton2024', 'short_title': 'Guion UTON 2024', 'doc_title': 'Guion Ecoturístico UTON 2024', 'page': 7, 'quote': 'Las dunas…', 'rects': []},
      ],
      'badges': ['literal'],
      'notices': [],
      'referral': 'Las indicaciones vigentes sobre el recorrido las da tu guía o el personal del parque.',
      'kb_version': 1,
      'model': 'Sin modelo generativo (extractivo)',
      'timings_ms': {'total': 12},
    };
    await tester.pumpWidget(_host(AnswerCard(response: response, onMore: (_, _) {})));
    expect(find.text('Respuesta con fuente'), findsOneWidget);
    expect(find.text('p. 7'), findsOneWidget);
    expect(find.text('Guion UTON 2024 · p. 7'), findsOneWidget);
    expect(find.text('Texto literal de la fuente'), findsOneWidget);
    expect(find.textContaining('tu guía'), findsOneWidget);
  });

  testWidgets('Una abstención se presenta como «Sin información oficial suficiente»', (tester) async {
    final response = {
      'status': 'abstained',
      'mode': 'abstencion',
      'question': '¿Qué comen los cóndores?',
      'answer': {
        'sentences': [
          {'text': 'No cuento con información oficial suficiente para responder esta pregunta.', 'kind': 'nota'},
        ],
      },
      'citations': [],
      'badges': [],
      'notices': [],
      'referral': 'Consulta a tu guía o al personal autorizado del parque.',
      'timings_ms': {'total': 3},
    };
    await tester.pumpWidget(_host(AnswerCard(response: response, onMore: (_, _) {})));
    expect(find.text('Sin información oficial suficiente'), findsOneWidget);
    expect(find.textContaining('No cuento con información oficial'), findsOneWidget);
  });

  testWidgets('La bienvenida ofrece activar la autorización anónima de 24 horas', (tester) async {
    await tester.pumpWidget(AppScope(notifier: AppState(), child: MaterialApp(theme: NvTheme.build(), home: const WelcomeScreen())));
    expect(find.text('Comenzar a explorar'), findsOneWidget);
    expect(find.textContaining('Autorización anónima de 24 horas'), findsOneWidget);
  });

  test('Geocerca: punto dentro y fuera del polígono; desactivada si no hay polígono oficial', () {
    const square = [
      [4.0, -75.5],
      [4.0, -75.0],
      [5.0, -75.0],
      [5.0, -75.5],
    ];
    expect(Geofence.pointInPolygon(4.5, -75.2, square), isTrue);
    expect(Geofence.pointInPolygon(6.0, -75.2, square), isFalse);
    final g = Geofence(polygon: square, enabled: true);
    expect(g.check(lat: 4.5, lon: -75.2, accuracyM: 20, readAt: DateTime.now()), isNull);
    expect(g.check(lat: 6.0, lon: -75.2, accuracyM: 20, readAt: DateTime.now()), isNotNull);
    expect(g.check(lat: 4.5, lon: -75.2, accuracyM: 200, readAt: DateTime.now()), isNotNull);
    expect(Geofence().check(lat: 0, lon: 0, accuracyM: 999, readAt: DateTime(2000)), isNull);
  });
}
