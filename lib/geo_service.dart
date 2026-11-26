import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_compass/flutter_compass.dart';

class GeoService extends ChangeNotifier {
  Position? position;

  /// El rumbo llega a 30-60 Hz. Va en su propio notifier para que solo se
  /// reconstruyan los widgets que lo muestran, no toda la app.
  final ValueNotifier<double?> headingNotifier = ValueNotifier<double?>(null);
  double? get heading => headingNotifier.value;
  String status = 'Ubicación desactivada';
  bool tracking = false;
  StreamSubscription<Position>? _positionSub;
  StreamSubscription<CompassEvent>? _compassSub;
  void Function(Position)? onPosition;

  bool _starting = false;

  void _accept(Position pos) {
    if (!tracking) return;
    position = pos;
    status = 'Ubicación activa · precisión ±${pos.accuracy.toStringAsFixed(0)} m';
    notifyListeners();
    onPosition?.call(pos);
  }

  Future<bool> start() async {
    if (_starting) return tracking;
    _starting = true;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        status = 'Enciende la ubicación del teléfono para usar el radar.';
        notifyListeners();
        return false;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        status = 'Necesitamos permiso de ubicación. Actívalo en Ajustes.';
        notifyListeners();
        return false;
      }
      await _positionSub?.cancel();
      tracking = true;
      if (position == null) status = 'Buscando señal GPS…';
      notifyListeners();
      startCompass();
      // El stream arranca de inmediato; no se espera a la primera lectura
      // precisa (en interiores puede tardar mucho y la UI parecía congelada).
      _positionSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 3),
      ).listen(_accept, onError: (Object e) {
        status = 'No se pudo leer el GPS';
        notifyListeners();
      });
      if (!kIsWeb && position == null) {
        try {
          final last = await Geolocator.getLastKnownPosition();
          if (last != null && position == null) _accept(last);
        } catch (_) {/* Sin última posición: se espera al stream. */}
      }
      unawaited(Geolocator.getCurrentPosition(locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 15),
      )).then(_accept).catchError((Object _) {}));
      return true;
    } catch (e) {
      status = 'No se pudo obtener tu ubicación. Intenta de nuevo.';
      tracking = false;
      notifyListeners();
      return false;
    } finally {
      _starting = false;
    }
  }

  /// La brújula no necesita permisos ni GPS: arranca sola al abrir la ruta.
  void startCompass() {
    if (_compassSub != null || kIsWeb ||
        !(defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
      return;
    }
    _compassSub = FlutterCompass.events?.listen((e) {
      final h = e.heading;
      final prev = headingNotifier.value;
      // Ignora micro-variaciones del sensor; la esfera ya suaviza el resto.
      if (h == null || prev == null || _angleDelta(h, prev) >= .5) {
        headingNotifier.value = h == null ? null : (h + 360) % 360;
      }
    });
  }

  Future<void> stop() async {
    await _positionSub?.cancel();
    await _compassSub?.cancel();
    _positionSub = null;
    _compassSub = null;
    tracking = false;
    status = 'Ubicación desactivada';
    notifyListeners();
  }

  static double _angleDelta(double a, double b) {
    final d = (a - b).abs() % 360;
    return d > 180 ? 360 - d : d;
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _compassSub?.cancel();
    headingNotifier.dispose();
    super.dispose();
  }
}
