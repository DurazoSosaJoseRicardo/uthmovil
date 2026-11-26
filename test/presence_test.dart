import 'package:flutter_test/flutter_test.dart';
import 'package:uthmovil/models.dart';
import 'package:uthmovil/orionis_mapper.dart';

/// Datos reales de Orionis para el Edificio E (1 entrada + 4 perímetros).
final edificioE = mergeOrionis(null, {
  'id': 29, 'codigo': 'E', 'nombre': 'Edificio E', 'radio_cobertura': 20,
  'accesos': [
    {'nombre': 'Entrada Edificio E', 'latitud': 29.009697, 'longitud': -110.902807,
      'tipo_punto': 'ENTRADA_PRINCIPAL', 'es_principal': true},
    {'nombre': 'Perimetro Poniente', 'latitud': 29.009843, 'longitud': -110.903242, 'tipo_punto': 'PERIMETRO'},
    {'nombre': 'Perimetro NoroEste', 'latitud': 29.009985, 'longitud': -110.902557, 'tipo_punto': 'PERIMETRO'},
    {'nombre': 'Perimetro SurOriente', 'latitud': 29.009663, 'longitud': -110.902539, 'tipo_punto': 'PERIMETRO'},
    {'nombre': 'Perimetro SurPoniente', 'latitud': 29.009462, 'longitud': -110.903185, 'tipo_punto': 'PERIMETRO'},
  ],
});

void main() {
  test('Se guardan el contorno y el radio de cobertura', () {
    expect(edificioE.gpsPoints, hasLength(1));
    expect(edificioE.perimeter, hasLength(4));
    expect(edificioE.coverageRadius, 20);
    final back = CampusBuilding.fromJson(edificioE.toJson());
    expect(back.perimeter, hasLength(4));
  });

  test('Dentro del ala poniente del E: "Estás en el edificio", no "40 m"', () {
    const lat = 29.00972, lon = -110.90312;
    // A la puerta hay ~30-40 m, que era lo que mostraba antes.
    expect(nearestAccess(edificioE, lat, lon)!.meters, greaterThan(28));
    final p = presenceIn(edificioE, lat, lon, accuracy: 25)!;
    expect(p.inside, isTrue);
    expect(p.meters, 0);
    expect(edificioE.hereText, 'Estás en el edificio E');
  });

  test('Fuera del edificio da la distancia a su borde', () {
    final p = presenceIn(edificioE, 29.0106, -110.9029, accuracy: 5)!;
    expect(p.inside, isFalse);
    expect(p.meters, greaterThan(50));
  });

  test('La tolerancia del GPS cuenta como dentro junto al muro', () {
    // ~7 m al norte del muro norte (que a esta longitud está en 29.009914).
    final p = presenceIn(edificioE, 29.009975, -110.902900, accuracy: 10);
    expect(p!.inside, isTrue);
  });
}
