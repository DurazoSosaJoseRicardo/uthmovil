import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Permisos que la app necesita, tal como se muestran al usuario.
enum AppPermission { location, compass, nearbyWifi, bluetooth }

enum PermState {
  /// Concedido.
  granted,

  /// Aún no concedido; se puede pedir con el diálogo del sistema.
  denied,

  /// El sistema ya no muestra el diálogo: solo se activa desde Ajustes.
  blocked,

  /// Esta versión del sistema no pide permiso para esto (p. ej. la brújula).
  notRequired,

  /// Plataforma sin permisos en tiempo de ejecución (web / escritorio).
  unsupported,
}

/// Solicita y consulta los permisos de ubicación, brújula, redes cercanas
/// y Bluetooth, resolviendo las diferencias entre versiones de Android/iOS.
class PermissionsService extends ChangeNotifier {
  static const _device = MethodChannel('uthmovil/device');

  final Map<AppPermission, PermState> states = {
    for (final p in AppPermission.values) p: PermState.unsupported,
  };

  /// En Android, `status` no distingue "denegado para siempre"; solo el
  /// resultado de `request()` lo hace. Se recuerda aquí durante la sesión.
  final Set<Permission> _blocked = {};
  int _sdk = 0;
  bool _busy = false;
  bool get busy => _busy;

  bool get supported => !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
  bool get _android => defaultTargetPlatform == TargetPlatform.android;

  bool get anyBlocked => states.values.contains(PermState.blocked);
  bool get anyPending => states.values.contains(PermState.denied);
  bool get allGranted => states.values.every((s) => s == PermState.granted || s == PermState.notRequired);

  /// Permisos del sistema que respaldan cada permiso de la app.
  List<Permission> _systemFor(AppPermission p) {
    if (_android) {
      return switch (p) {
        AppPermission.location => [Permission.locationWhenInUse],
        AppPermission.compass => const [],
        // Android 13+: permiso propio. Antes, el escaneo Wi-Fi va por ubicación.
        AppPermission.nearbyWifi => _sdk >= 33 ? [Permission.nearbyWifiDevices] : const [],
        // Android 12+: SCAN + CONNECT. Antes, Bluetooth se concede al instalar.
        AppPermission.bluetooth => _sdk >= 31
            ? [Permission.bluetoothScan, Permission.bluetoothConnect] : const [],
      };
    }
    return switch (p) {
      AppPermission.location => [Permission.locationWhenInUse],
      AppPermission.bluetooth => [Permission.bluetooth],
      // iOS no tiene permiso previo de red local ni de brújula (va con ubicación).
      _ => const [],
    };
  }

  Future<void> _ensureSdk() async {
    if (!_android || _sdk > 0) return;
    try {
      _sdk = await _device.invokeMethod<int>('sdkInt') ?? 0;
    } catch (_) {
      _sdk = 33; // Si falla el canal, se asume un Android reciente (pide todo).
    }
  }

  PermState _combine(AppPermission p, Map<Permission, PermissionStatus> raw) {
    final perms = _systemFor(p);
    if (perms.isEmpty) {
      // Wi-Fi cercano en Android < 13 depende del permiso de ubicación.
      if (p == AppPermission.nearbyWifi && _android) return states[AppPermission.location]!;
      return PermState.notRequired;
    }
    var result = PermState.granted;
    for (final perm in perms) {
      final s = raw[perm] ?? PermissionStatus.denied;
      if (s.isGranted || s.isLimited || s.isProvisional) {
        _blocked.remove(perm);
        continue;
      }
      if (s.isPermanentlyDenied || s.isRestricted || _blocked.contains(perm)) {
        _blocked.add(perm);
        return PermState.blocked;
      }
      result = PermState.denied;
    }
    return result;
  }

  void _apply(Map<Permission, PermissionStatus> raw) {
    // Ubicación primero: Wi-Fi cercano en Android antiguo depende de ella.
    states[AppPermission.location] = _combine(AppPermission.location, raw);
    for (final p in AppPermission.values.where((p) => p != AppPermission.location)) {
      states[p] = _combine(p, raw);
    }
    notifyListeners();
  }

  List<Permission> get _allSystem =>
      {for (final p in AppPermission.values) ..._systemFor(p)}.toList();

  /// Consulta el estado actual sin mostrar diálogos.
  Future<void> refresh() async {
    if (!supported) return;
    await _ensureSdk();
    final raw = <Permission, PermissionStatus>{};
    for (final perm in _allSystem) {
      raw[perm] = await perm.status;
    }
    _apply(raw);
  }

  /// Muestra los diálogos del sistema para lo que aún falte conceder.
  Future<void> requestAll() async {
    if (!supported || _busy) return;
    _busy = true;
    notifyListeners();
    try {
      await _ensureSdk();
      final raw = <Permission, PermissionStatus>{};
      for (final perm in _allSystem) {
        raw[perm] = await perm.status;
      }
      final pending = raw.entries
          .where((e) => !e.value.isGranted && !e.value.isLimited && !_blocked.contains(e.key))
          .map((e) => e.key)
          .toList();
      if (pending.isNotEmpty) raw.addAll(await pending.request());
      _apply(raw);
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> openSettings() => openAppSettings();
}
