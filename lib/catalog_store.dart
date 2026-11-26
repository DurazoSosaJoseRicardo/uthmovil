import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';
import 'orionis_mapper.dart';
import 'professor_api.dart';

class CatalogStore extends ChangeNotifier {
  static const apiBase = String.fromEnvironment(
    'API_URL', defaultValue: 'https://orionis.osoware.com');
  static const cacheKey = 'uthmovil_orionis_catalog_v4';
  static const syncedKey = 'uthmovil_orionis_last_sync_v4';
  static const attemptedKey = 'uthmovil_orionis_last_attempt_v4';

  final ProfessorApi api = ProfessorApi(apiBase);
  List<CampusBuilding> buildings = [];
  List<String> categories = [];
  List<String> tags = [];
  String lastSync = 'Nunca';
  bool syncing = false;
  String? error;
  bool _disposed = false;
  DateTime? _lastAttempt;
  final Map<String, DateTime> _lastDetail = {};

  void _changed() { if (!_disposed) notifyListeners(); }

  /// Muestra inmediatamente el croquis empaquetado y recupera luego la caché.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      lastSync = prefs.getString(syncedKey) ?? 'Nunca';
      _lastAttempt = DateTime.tryParse(prefs.getString(attemptedKey) ?? '');
      final fallback = await rootBundle.loadString('assets/data/buildings.json');
      final cached = prefs.getString(cacheKey);
      try {
        _setList(jsonDecode(cached ?? fallback));
      } catch (_) {
        _setList(jsonDecode(fallback));
      }
      _changed();
      // Una descarga automática como máximo por hora. 5/min en Orionis.
      if (_lastAttempt == null ||
          DateTime.now().difference(_lastAttempt!).inMinutes >= 60) {
        unawaited(sync());
      }
    } catch (e) {
      error = 'No se pudo abrir el catálogo local: $e';
      _changed();
    }
  }

  void _setList(dynamic value) {
    if (value is! List) throw const FormatException('Catálogo inválido');
    final list = value.whereType<Map>().map((m) =>
        CampusBuilding.fromJson(Map<String, dynamic>.from(m))).toList();
    if (list.isEmpty) throw const FormatException('Catálogo vacío');
    buildings = list..sort((a,b) => a.id.compareTo(b.id));
  }

  List<CampusBuilding> _merge(List<Map<String, dynamic>> remote) {
    final result = [...buildings];
    final positions = <String,int>{};
    for (var i = 0; i < result.length; i++) {
      positions[result[i].code.trim().toUpperCase()] = i;
    }
    for (final item in remote) {
      final code = (firstText(item,['codigo','code']) ?? '').toUpperCase();
      if (code.isEmpty) continue;
      final index=positions[code];
      try {
        final parsed = mergeOrionis(index == null ? null : result[index],item);
        if (index != null) {
          result[index] = parsed;
        } else {
          positions[code] = result.length;
          result.add(parsed);
        }
      } catch (_) { /* Se conserva el dato local si una fila tiene errores. */ }
    }
    return result..sort((a,b) => a.id.compareTo(b.id));
  }

  Future<void> _persist(List<CampusBuilding> next) async {
    final prefs=await SharedPreferences.getInstance();
    await prefs.setString(cacheKey,jsonEncode(next.map((b)=>b.toJson()).toList()));
    lastSync=DateTime.now().toLocal().toString().substring(0,16);
    await prefs.setString(syncedKey,lastSync);
    buildings=next;
    _changed();
  }

  Future<bool> sync() async {
    if (syncing) return false;
    final now=DateTime.now();
    if (_lastAttempt != null && now.difference(_lastAttempt!).inSeconds < 15) {
      error='Espera al menos 15 segundos antes de volver a sincronizar (límite Orionis: 5/min).';
      _changed();
      return false;
    }
    _lastAttempt=now;
    syncing=true;
    error=null;
    _changed();
    try {
      final prefs=await SharedPreferences.getInstance();
      await prefs.setString(attemptedKey,now.toIso8601String());
      List<Map<String,dynamic>> remote;
      try {
        remote=apiItems(await api.synchronize());
      } catch (_) {
        // La ficha resumida /edificios sirve como respaldo, aunque no trae GPS.
        remote=apiItems(await api.buildings());
      }
      if (remote.isEmpty) throw const FormatException('Orionis devolvió cero edificios');
      await _persist(_merge(remote));
      // Se usan también /categorias y /etiquetas; si fallan no anulan el catálogo.
      unawaited(loadMetadata());
      return true;
    } catch (e) {
      error='No se pudo sincronizar con Orionis. El croquis y los datos guardados siguen disponibles. ($e)';
      _changed();
      return false;
    } finally {
      syncing=false;
      _changed();
    }
  }

  Future<void> loadMetadata() async {
    try {
      final response=await api.categories();
      categories=apiItems(response).map((m)=>firstText(m,['nombre','name']) ?? '')
          .where((s)=>s.isNotEmpty).toSet().toList()..sort();
      _changed();
    } catch (_) { /* El directorio sigue usando categorías del catálogo. */ }
    try {
      final response=await api.tags();
      tags=apiItems(response).map((m)=>firstText(m,['nombre','name']) ?? '')
          .where((s)=>s.isNotEmpty).toSet().toList()..sort();
      _changed();
    } catch (_) { /* Las etiquetas de cada edificio se conservan. */ }
  }

  /// GET /edificios/{id} y GET /edificios/{id}/accesos al abrir la ficha.
  /// 60/min; la caché temporal evita consultas repetidas al cambiar de pestaña.
  Future<void> refreshBuilding(CampusBuilding b) async {
    final serverId=b.serverId;
    if (serverId==null) return;
    final previous=_lastDetail[serverId];
    if (previous != null && DateTime.now().difference(previous).inMinutes < 5) return;
    _lastDetail[serverId]=DateTime.now();
    try {
      final detail=apiObject(await api.building(serverId));
      final index=buildings.indexWhere((v)=>v.code==b.code);
      if (index<0) return;
      Map<String,dynamic> payload={...detail};
      try {
        final accesses=apiItems(await api.accesses(serverId));
        payload['accesos']=accesses;
      } catch (_) { /* Si fallan accesos, conservar los de /sincronizar. */ }
      if (!payload.containsKey('codigo')) payload['codigo']=b.code;
      if (!payload.containsKey('id')) payload['id']=serverId;
      final next=[...buildings];
      next[index]=mergeOrionis(buildings[index],payload);
      await _persist(next);
    } catch (_) {
      _lastDetail.remove(serverId);
    }
  }

  CampusBuilding? byId(int? id) {
    for (final b in buildings) { if (b.id == id) return b; }
    return buildings.isNotEmpty ? buildings.first : null;
  }

  @override
  void dispose() { _disposed=true; api.close(); super.dispose(); }
}
