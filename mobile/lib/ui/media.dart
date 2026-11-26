/// Imágenes locales (sin red). Las del prototipo del equipo son ilustraciones generadas con IA;
/// las del reto son ilustraciones conceptuales oficiales de la presentación de UTON.
class NvMedia {
  static const condor = 'assets/img/nevados-condor.jpg';
  static const frailejones = 'assets/img/nevados-frailejones.jpg';
  static const paisaje = 'assets/img/nevados-landscape.jpg';
  static const portada = 'assets/img/reto_ilustracion_1.jpg';

  static const stations = {
    'brisas': 'assets/img/reto_ilustracion_1.jpg',
    'aguacerales': 'assets/img/reto_ilustracion_2.jpg',
    'arenales': 'assets/img/reto_ilustracion_3.jpg',
    'lunares': 'assets/img/reto_ilustracion_4.jpg',
    'tumbas': 'assets/img/reto_ilustracion_5.jpg',
  };

  /// Etiqueta honesta del origen de cada imagen.
  static String badgeFor(String path) =>
      path.contains('reto_ilustracion') ? 'Ilustración oficial del reto' : 'Imagen ilustrativa · IA';

  /// Imagen de referencia por entidad. Solo se usa una imagen específica cuando muestra esa especie o paisaje;
  /// en otro caso se usa un paisaje del páramo (nunca la foto de otra especie).
  static String forEntity(String id, String type) {
    switch (id) {
      case 'condor':
        return condor;
      case 'frailejon':
      case 'pajonal':
        return frailejones;
      case 'musgo':
      case 'condensacion':
        return stations['aguacerales']!;
      case 'dunas':
      case 'loricaria':
        return stations['arenales']!;
      case 'gelifraccion':
      case 'oxidacion':
      case 'estrias':
        return stations['lunares']!;
      case 'lajas':
      case 'lahares':
      case 'liquen':
        return stations['tumbas']!;
    }
    return paisaje;
  }
}
