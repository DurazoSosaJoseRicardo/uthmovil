import 'dart:math' as math;

class GpsPoint {
  const GpsPoint({required this.label, required this.kind,
    required this.latitude, required this.longitude});

  final String label;
  final String kind;
  final double latitude;
  final double longitude;

  factory GpsPoint.fromJson(Map<String, dynamic> j) => GpsPoint(
    label: (j['label'] ?? 'Acceso').toString(),
    kind: (j['kind'] ?? 'ENTRADA').toString(),
    latitude: (j['latitude'] as num).toDouble(),
    longitude: (j['longitude'] as num).toDouble(),
  );

  /// Orionis emplea latitud, longitud, tipo_punto, nombre y es_principal.
  /// Se excluyen puntos PERIMETRO, porque no son puertas para navegación.
  static GpsPoint? fromOrionis(Map<String, dynamic> j) {
    final kind = (j['tipo_punto'] ?? '').toString().toUpperCase();
    final label = (j['nombre'] ?? 'Entrada').toString();
    if (kind.contains('PERIMETRO') || label.toUpperCase().contains('PERIMETRO')) {
      return null;
    }
    if (!kind.contains('ENTRADA') && j['es_principal'] != true) {
      return null;
    }
    final lat = _coordinate(j['latitud']);
    final lon = _coordinate(j['longitud']);
    if (lat == null || lon == null || lat.abs() > 90 || lon.abs() > 180 ||
        (lat == 0 && lon == 0)) {
      return null;
    }
    return GpsPoint(label: label, kind: kind, latitude: lat, longitude: lon);
  }

  /// Puntos PERIMETRO de Orionis: no son puertas, pero dibujan el contorno
  /// del edificio y permiten saber si el usuario está dentro.
  static GpsPoint? perimeterFromOrionis(Map<String, dynamic> j) {
    final kind = (j['tipo_punto'] ?? '').toString().toUpperCase();
    final label = (j['nombre'] ?? 'Perímetro').toString();
    if (!kind.contains('PERIMETRO') && !label.toUpperCase().contains('PERIMETRO')) {
      return null;
    }
    final lat = _coordinate(j['latitud']);
    final lon = _coordinate(j['longitud']);
    if (lat == null || lon == null || lat.abs() > 90 || lon.abs() > 180 ||
        (lat == 0 && lon == 0)) {
      return null;
    }
    return GpsPoint(label: label, kind: 'PERIMETRO', latitude: lat, longitude: lon);
  }

  static double? _coordinate(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
}

class CampusBuilding {
  const CampusBuilding({
    required this.id, required this.code, required this.name,
    required this.category, required this.description,
    required this.services, required this.keywords, required this.hours,
    required this.imageX, required this.imageY,
    required this.gpsPoints, required this.photos,
    this.serverId, this.croquisName,
    this.perimeter = const [], this.coverageRadius,
  });

  final int id; // ID del croquis local: no es el ID de la API externa.
  final String code;
  final String name;
  final String category;
  final String description;
  final List<String> services;
  final List<String> keywords;
  final String hours;
  final double imageX;
  final double imageY;
  final List<GpsPoint> gpsPoints;
  final List<String> photos;
  final String? serverId; // ID numérico de Orionis: 25, 26, ...
  final String? croquisName; // Denominación del croquis original.
  final List<GpsPoint> perimeter; // Contorno del edificio (Orionis).
  final double? coverageRadius; // radio_cobertura de Orionis, en metros.

  /// Nombre descriptivo cuando Orionis usa uno genérico ("Edificio E").
  String? get alias {
    final c = croquisName;
    return c != null && c.trim().isNotEmpty && c != name ? c : null;
  }

  /// Frase para cuando el usuario está dentro: "Estás en el edificio E".
  String get hereText => RegExp(r'^[A-Za-z]$').hasMatch(code)
      ? 'Estás en el edificio $code' : 'Estás en $name';

  bool get onCroquis => imageX >= 0 && imageX <= 100 && imageY >= 0 && imageY <= 100;
  bool get hasGpsAccess => gpsPoints.isNotEmpty;
  bool get isFromOrionis => serverId != null;

  Map<String, dynamic> toJson() => {
    'id': id, 'code': code, 'name': name, 'category': category,
    'description': description, 'services': services, 'keywords': keywords,
    'hours': hours, 'image_x': imageX, 'image_y': imageY,
    'server_id': serverId, 'croquis_name': croquisName,
    'gps_points': gpsPoints.map((p) => {
      'label': p.label, 'kind': p.kind, 'latitude': p.latitude,
      'longitude': p.longitude, 'verified': true,
    }).toList(),
    'photos': photos.map((url) => {'url':url}).toList(),
    'perimeter': perimeter.map((p) => {'latitude': p.latitude, 'longitude': p.longitude}).toList(),
    'coverage_radius': coverageRadius,
  };

  factory CampusBuilding.fromJson(Map<String, dynamic> j) {
    List<String> strings(dynamic value) => value is List
        ? value.map((e) => e.toString()).toList() : <String>[];
    final points = <GpsPoint>[];
    if (j['gps_points'] is List) {
      for (final raw in j['gps_points'] as List) {
        if (raw is Map && raw['latitude'] is num && raw['longitude'] is num &&
          raw['verified'] == true) {
          points.add(GpsPoint.fromJson(Map<String, dynamic>.from(raw)));
        }
      }
    }
    final perimeter = <GpsPoint>[];
    if (j['perimeter'] is List) {
      for (final raw in j['perimeter'] as List) {
        if (raw is Map && raw['latitude'] is num && raw['longitude'] is num) {
          perimeter.add(GpsPoint(label: 'Perímetro', kind: 'PERIMETRO',
              latitude: (raw['latitude'] as num).toDouble(),
              longitude: (raw['longitude'] as num).toDouble()));
        }
      }
    }
    final photos = <String>[];
    if (j['photos'] is List) {
      for (final raw in j['photos'] as List) {
        if (raw is Map && raw['url'] is String) photos.add(raw['url'] as String);
      }
    }
    return CampusBuilding(
      id: (j['id'] as num).toInt(),
      code: (j['code'] ?? '').toString(),
      name: (j['name'] ?? '').toString(),
      category: (j['category'] ?? '').toString(),
      description: (j['description'] ?? '').toString(),
      services: strings(j['services']), keywords: strings(j['keywords']),
      hours: (j['hours'] ?? 'Por confirmar').toString(),
      imageX: (j['image_x'] as num).toDouble(),
      imageY: (j['image_y'] as num).toDouble(),
      gpsPoints: points, photos: photos,
      serverId: j['server_id']?.toString(),
      croquisName: j['croquis_name']?.toString(),
      perimeter: perimeter,
      coverageRadius: (j['coverage_radius'] as num?)?.toDouble(),
    );
  }

  bool matches(String query) {
    String simplify(String text) {
      var s = text.toLowerCase();
      const map = {'á':'a','é':'e','í':'i','ó':'o','ú':'u','ü':'u'};
      map.forEach((k,v) => s=s.replaceAll(k,v));
      return s;
    }
    final haystack = '$code $name ${croquisName ?? ''} $category '
        '$description ${services.join(' ')} ${keywords.join(' ')}';
    return simplify(haystack).contains(simplify(query.trim()));
  }
}

class NavigationMeasure {
  const NavigationMeasure({required this.meters, required this.bearing, required this.access});
  final double meters;
  final double bearing;
  final GpsPoint access;
}

NavigationMeasure? nearestAccess(CampusBuilding building, double latitude, double longitude) {
  NavigationMeasure? best;
  for (final point in building.gpsPoints) {
    final d = distanceMeters(latitude, longitude, point.latitude, point.longitude);
    if (best == null || d < best.meters) {
      best = NavigationMeasure(meters:d,
        bearing:bearingDegrees(latitude,longitude,point.latitude,point.longitude),
        access:point);
    }
  }
  return best;
}

/// Relación del usuario con un edificio: dentro, o a cuántos metros de su borde.
typedef Presence = ({bool inside, double meters, double bearing});

/// Determina si el usuario está DENTRO del edificio.
///
/// Con 3 o más puntos (contorno + entradas) se forma el polígono del edificio
/// y se prueba si la posición cae dentro; se tolera el error del GPS (hasta
/// 15 m), que bajo techo empeora. Sin contorno se usa el radio de cobertura
/// de Orionis alrededor de cada punto. Así, en el fondo del edificio E ya no
/// marca "40 m" (distancia a la puerta) sino "Estás en el edificio E".
Presence? presenceIn(CampusBuilding b, double lat, double lon, {double accuracy = 0}) {
  final pts = [...b.perimeter, ...b.gpsPoints];
  if (pts.isEmpty) return null;
  // Proyección local en metros con el usuario en el origen.
  final kx = 111320 * math.cos(lat * math.pi / 180);
  const ky = 110540.0;
  final xy = [for (final p in pts) ((p.longitude - lon) * kx, (p.latitude - lat) * ky)];
  final cx = xy.fold<double>(0, (a, p) => a + p.$1) / xy.length;
  final cy = xy.fold<double>(0, (a, p) => a + p.$2) / xy.length;
  final bearing = (math.atan2(cx, cy) * 180 / math.pi + 360) % 360;

  if (xy.length >= 3) {
    final hull = _convexHull(xy);
    if (hull.length >= 3) {
      if (_containsOrigin(hull)) return (inside: true, meters: 0.0, bearing: bearing);
      var d = double.infinity;
      for (var i = 0; i < hull.length; i++) {
        d = math.min(d, _segmentDistance(hull[i], hull[(i + 1) % hull.length]));
      }
      final tolerance = math.min(accuracy, 15.0) + 3; // Muros y sombra GPS.
      return d <= tolerance
          ? (inside: true, meters: 0.0, bearing: bearing)
          : (inside: false, meters: d, bearing: bearing);
    }
  }
  var d = double.infinity;
  for (final p in xy) {
    d = math.min(d, math.sqrt(p.$1 * p.$1 + p.$2 * p.$2));
  }
  final inside = d <= (b.coverageRadius ?? 20);
  return (inside: inside, meters: inside ? 0.0 : d, bearing: bearing);
}

/// Edificio en el que está el usuario, o el más cercano.
({CampusBuilding building, Presence presence})? locateUser(
    Iterable<CampusBuilding> buildings, double lat, double lon, {double accuracy = 0}) {
  ({CampusBuilding building, Presence presence})? best;
  for (final b in buildings) {
    final p = presenceIn(b, lat, lon, accuracy: accuracy);
    if (p == null) continue;
    if (best == null || p.meters < best.presence.meters) best = (building: b, presence: p);
  }
  return best;
}

/// Contorno del edificio como (lat, lon) ordenados, para dibujarlo en el mapa.
List<(double, double)> footprintOf(CampusBuilding b) {
  final pts = [for (final p in [...b.perimeter, ...b.gpsPoints]) (p.longitude, p.latitude)];
  if (pts.length < 3) return const [];
  final hull = _convexHull(pts);
  return hull.length < 3 ? const [] : [for (final q in hull) (q.$2, q.$1)];
}

/// Centro aproximado del edificio (lat, lon); null si no tiene coordenadas.
(double, double)? centerOf(CampusBuilding b) {
  final pts = [...b.perimeter, ...b.gpsPoints];
  if (pts.isEmpty) return null;
  final lat = pts.fold<double>(0, (a, p) => a + p.latitude) / pts.length;
  final lon = pts.fold<double>(0, (a, p) => a + p.longitude) / pts.length;
  return (lat, lon);
}

List<(double, double)> _convexHull(List<(double, double)> points) {
  final p = [...points]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  double cross((double, double) o, (double, double) a, (double, double) b) =>
      (a.$1 - o.$1) * (b.$2 - o.$2) - (a.$2 - o.$2) * (b.$1 - o.$1);
  final lower = <(double, double)>[];
  for (final q in p) {
    while (lower.length >= 2 && cross(lower[lower.length - 2], lower.last, q) <= 0) {
      lower.removeLast();
    }
    lower.add(q);
  }
  final upper = <(double, double)>[];
  for (final q in p.reversed) {
    while (upper.length >= 2 && cross(upper[upper.length - 2], upper.last, q) <= 0) {
      upper.removeLast();
    }
    upper.add(q);
  }
  lower.removeLast();
  upper.removeLast();
  return [...lower, ...upper];
}

/// ¿El origen (el usuario) está dentro del polígono? (ray casting)
bool _containsOrigin(List<(double, double)> poly) {
  var inside = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final (xi, yi) = poly[i];
    final (xj, yj) = poly[j];
    if ((yi > 0) != (yj > 0) && 0 < (xj - xi) * (0 - yi) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
}

/// Distancia del origen al segmento a-b.
double _segmentDistance((double, double) a, (double, double) b) {
  final dx = b.$1 - a.$1, dy = b.$2 - a.$2;
  final len2 = dx * dx + dy * dy;
  final t = len2 == 0 ? 0.0 : ((-a.$1 * dx - a.$2 * dy) / len2).clamp(0.0, 1.0);
  final x = a.$1 + t * dx, y = a.$2 + t * dy;
  return math.sqrt(x * x + y * y);
}

double distanceMeters(double lat1, double lon1, double lat2, double lon2) {
  const radius=6371000.0;
  double r(double degrees) => degrees*math.pi/180;
  final dLat=r(lat2-lat1);
  final dLon=r(lon2-lon1);
  final a=math.pow(math.sin(dLat/2),2)+math.cos(r(lat1))*math.cos(r(lat2))*math.pow(math.sin(dLon/2),2);
  return radius*2*math.atan2(math.sqrt(a),math.sqrt(1-a));
}

double bearingDegrees(double lat1, double lon1, double lat2, double lon2) {
  double r(double degrees) => degrees*math.pi/180;
  final diff=r(lon2-lon1);
  final y=math.sin(diff)*math.cos(r(lat2));
  final x=math.cos(r(lat1))*math.sin(r(lat2))-
      math.sin(r(lat1))*math.cos(r(lat2))*math.cos(diff);
  return (math.atan2(y,x)*180/math.pi+360)%360;
}
