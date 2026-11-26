import 'package:material_ui/material_ui.dart';

import 'screens/info_screens.dart';

List<Map<String, dynamic>> asMaps(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

Map<String, dynamic>? asMap(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : null;

String str(dynamic v) => v == null ? '' : '$v';

/// Identificador de una entidad del catálogo (el motor usa la clave 'entity').
String entityId(Map<String, dynamic> e) => str(e['entity'] ?? e['id']);

void openSource(BuildContext context, Map<String, dynamic> citation) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => SourceViewerScreen(citation: citation)));
}

void openSettings(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AccessibilityScreen()));
}

IconData iconForInterest(String id) => switch (id) {
      'agua' => Icons.water_drop_outlined,
      'flora' => Icons.spa_outlined,
      'fauna' => Icons.flutter_dash,
      'geologia' => Icons.landscape_outlined,
      'glaciar' => Icons.ac_unit_rounded,
      'cultura' => Icons.auto_stories_outlined,
      'conservacion' => Icons.eco_outlined,
      _ => Icons.explore_outlined,
    };

IconData iconForStation(String id) => switch (id) {
      'brisas' => Icons.door_front_door_outlined,
      'aguacerales' => Icons.water_drop_outlined,
      'arenales' => Icons.waves_rounded,
      'lunares' => Icons.terrain_rounded,
      'tumbas' => Icons.filter_hdr_outlined,
      _ => Icons.place_outlined,
    };

String typeLabel(String type) => switch (type) {
      'fauna' => 'Fauna',
      'flora' => 'Flora',
      'geoforma' => 'Geología',
      'proceso' => 'Proceso natural',
      'riesgo' => 'Seguridad',
      'cultura' => 'Cultura',
      'historia' => 'Historia',
      _ => 'Páramo',
    };
