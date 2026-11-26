import 'package:flutter_test/flutter_test.dart';
import 'package:uthmovil/models.dart';

void main() {
  test('Distancia es cero para coordenadas idénticas', () {
    expect(distanceMeters(29.0, -110.0, 29.0, -110.0), closeTo(0, 0.001));
  });

  test('Rumbo este entre puntos de la misma latitud', () {
    expect(bearingDegrees(0, 0, 0, 1), closeTo(90, 0.1));
  });

  test('No se calcula ruta si el destino no tiene accesos GPS', () {
    const edificio = CampusBuilding(
      id: 1, code: 'A', name: 'Rectoría', category: 'Administrativo',
      description: '', services: [], keywords: [], hours: '', imageX: 20,
      imageY: 30, gpsPoints: [], photos: [],
    );
    expect(nearestAccess(edificio, 29.0, -110.0), isNull);
  });
}
