import 'models.dart';
import 'professor_api.dart';

/// Proyecta los datos del profesor sobre el croquis SIN confundir sus IDs.
/// Ej.: Orionis ID=25/código=A, mientras que el croquis local usa ID=1.
CampusBuilding mergeOrionis(CampusBuilding? local, Map<String, dynamic> remote) {
  final code = (firstText(remote, ['codigo', 'code']) ?? local?.code ?? '').trim().toUpperCase();
  if (code.isEmpty) throw const FormatException('El edificio no tiene código');

  final remoteId = firstText(remote, ['id']);
  final categoryValue = remote['categoria'];
  final category = categoryValue is Map
      ? firstText(Map<String, dynamic>.from(categoryValue), ['nombre', 'name'])
      : categoryValue is String ? categoryValue : null;

  final services = apiStrings(remote['dependencias']);
  final tags = apiStrings(remote['etiquetas']);
  final imageUrl = firstText(remote, ['foto_url', 'foto', 'image_url']);
  final gps = <GpsPoint>[];
  final perimeter = <GpsPoint>[];
  if (remote['accesos'] is List) {
    for (final raw in remote['accesos'] as List) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final access = GpsPoint.fromOrionis(map);
      if (access != null) gps.add(access);
      final edge = GpsPoint.perimeterFromOrionis(map);
      if (edge != null) perimeter.add(edge);
    }
  }
  final radius = remote['radio_cobertura'];
  final coverage = radius is num ? radius.toDouble() : double.tryParse('${radius ?? ''}');

  final prior = local;
  return CampusBuilding(
    id: prior?.id ?? 100000 + (int.tryParse(remoteId ?? '') ?? code.codeUnits.fold<int>(0,(a,b)=>a+b)),
    code: code,
    name: firstText(remote, ['nombre', 'name']) ?? prior?.name ?? 'Edificio $code',
    // La categoría del servidor es distinta del esquema UX inicial: respetarla.
    category: category ?? prior?.category ?? 'Sin categoría',
    description: firstText(remote, ['descripcion', 'description']) ?? prior?.description ?? '',
    services: services.isNotEmpty ? services : prior?.services ?? const [],
    keywords: <String>{...?prior?.keywords, ...tags, code, 'Edificio $code'}.toList(),
    hours: prior?.hours ?? 'Por confirmar',
    imageX: prior?.imageX ?? -1,
    imageY: prior?.imageY ?? -1,
    gpsPoints: remote.containsKey('accesos') ? gps : prior?.gpsPoints ?? const [],
    photos: imageUrl != null ? [imageUrl] : prior?.photos ?? const [],
    serverId: remoteId ?? prior?.serverId,
    croquisName: prior?.croquisName ?? prior?.name,
    perimeter: remote.containsKey('accesos') ? perimeter : prior?.perimeter ?? const [],
    coverageRadius: (coverage != null && coverage > 0) ? coverage : prior?.coverageRadius,
  );
}
