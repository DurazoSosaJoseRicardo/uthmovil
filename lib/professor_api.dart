import 'dart:convert';
import 'package:http/http.dart' as http;

/// API pública Orionis del profesor. Es de SOLO LECTURA.
/// Base: https://orionis.osoware.com/api/v1
class ProfessorApi {
  ProfessorApi(this.baseUrl, {http.Client? client})
      : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  Uri url(String path, [Map<String, String>? query]) {
    final root = baseUrl.replaceFirst(RegExp(r'/+$'), '');
    return Uri.parse('$root/api/v1/$path').replace(queryParameters: query);
  }

  Future<dynamic> get(String path, [Map<String, String>? query]) async {
    final response = await _client.get(url(path, query), headers: {
      'Accept': 'application/json',
    }).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('Orionis respondió HTTP ${response.statusCode}: /api/v1/$path');
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is Map && decoded['success'] == false) {
      throw Exception(decoded['message']?.toString() ?? 'Error de Orionis');
    }
    return decoded;
  }

  Future<dynamic> synchronize() => get('sincronizar'); // 5/min
  Future<dynamic> buildings() => get('edificios'); // 60/min
  Future<dynamic> building(String id) => get('edificios/${Uri.encodeComponent(id)}');
  Future<dynamic> accesses(String id) =>
      get('edificios/${Uri.encodeComponent(id)}/accesos');
  Future<dynamic> categories() => get('categorias');
  Future<dynamic> tags() => get('etiquetas');

  void close() => _client.close();
}

/// Desenvuelve el contrato real: {"success":true,"message":"...","data":[...]}
/// y acepta posibles variantes de los endpoints individuales.
List<Map<String, dynamic>> apiItems(dynamic source,
    {List<String> keys = const []}) {
  dynamic value = source;
  for (var depth = 0; depth < 5; depth++) {
    if (value is List) {
      return value.whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item)).toList();
    }
    if (value is! Map) break;
    final obj = Map<String, dynamic>.from(value);
    dynamic nested;
    for (final key in [...keys, 'data', 'edificios', 'accesos', 'categorias',
      'etiquetas', 'results', 'items', 'datos', 'resultado']) {
      if (obj[key] is List || obj[key] is Map) {
        nested = obj[key];
        break;
      }
    }
    if (nested == null) break;
    value = nested;
  }
  throw const FormatException('Formato de lista Orionis no reconocido');
}

Map<String, dynamic> apiObject(dynamic source) {
  if (source is! Map) {
    throw const FormatException('La ficha Orionis no es un objeto JSON');
  }
  final obj = Map<String, dynamic>.from(source);
  for (final key in ['data', 'edificio', 'building', 'resultado']) {
    if (obj[key] is Map) return apiObject(obj[key]);
  }
  return obj;
}

String? firstText(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final v = map[key];
    if (v is String && v.trim().isNotEmpty) return v.trim();
    if (v is num) return v.toString();
  }
  return null;
}

List<String> apiStrings(dynamic value) {
  if (value is String) {
    return value.split(RegExp(r'[,;\n]'))
        .map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  }
  if (value is! List) return [];
  return value.map((v) {
    if (v is Map) {
      return firstText(Map<String, dynamic>.from(v),
          ['nombre', 'name', 'etiqueta', 'label', 'descripcion']) ?? '';
    }
    return v.toString();
  }).where((s) => s.isNotEmpty).toList();
}

String normalizedName(String value) {
  var s = value.toLowerCase().trim();
  const replace = {'á':'a','é':'e','í':'i','ó':'o','ú':'u','ü':'u','ñ':'n'};
  replace.forEach((k, v) => s = s.replaceAll(k, v));
  return s.replaceAll(RegExp(r'[^a-z0-9]'), '');
}
