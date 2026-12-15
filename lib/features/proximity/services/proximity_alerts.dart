import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProximityZone {
  const ProximityZone(this.center, this.radius, {this.registered = false});

  static const radii = [150, 300, 500];
  static const defaultRadius = 300;

  final LatLng center;
  final int radius;
  final bool registered;
}

abstract interface class ProximityZoneStore {
  Future<ProximityZone?> read();
  Future<void> save(ProximityZone zone, String installationId);
  Future<void> refreshInstallation(String installationId);
  Future<void> disable();
}

class SupabaseProximityZoneStore implements ProximityZoneStore {
  SupabaseProximityZoneStore(this._client, this._ensureSession);

  final SupabaseClient _client;
  final Future<void> Function() _ensureSession;

  Future<T> _rpc<T>(String name, [Map<String, Object>? params]) async {
    await _ensureSession().timeout(const Duration(seconds: 12));
    return await _client
        .rpc<T>(name, params: params)
        .timeout(const Duration(seconds: 8));
  }

  @override
  Future<ProximityZone?> read() async {
    final rows = await _rpc<List<dynamic>>('maypi_get_proximity_zone');
    if (rows.isEmpty) return null;
    final zone = rows.single as Map<String, dynamic>;
    return ProximityZone(
      LatLng(
        (zone['latitude'] as num).toDouble(),
        (zone['longitude'] as num).toDouble(),
      ),
      zone['radius_m'] as int,
      registered: zone['registered'] as bool,
    );
  }

  @override
  Future<void> save(ProximityZone zone, String installationId) async {
    await _rpc<void>('maypi_save_proximity_zone', {
      'p_latitude': zone.center.latitude,
      'p_longitude': zone.center.longitude,
      'p_radius_m': zone.radius,
      'p_installation_id': installationId,
    });
  }

  @override
  Future<void> refreshInstallation(String installationId) async {
    await _rpc<void>('maypi_refresh_proximity_installation', {
      'p_installation_id': installationId,
    });
  }

  @override
  Future<void> disable() async {
    await _rpc<void>('maypi_disable_proximity_zone');
  }
}

abstract interface class ProximityPush {
  Future<bool> initialize();
  Future<bool> isAllowed();
  Future<bool> requestPermission();
  Future<String?> registerInstallation();
  Future<void> setAutoInit(bool enabled);
  void dispose();
}

typedef ProximitySettings = ({
  bool available,
  bool allowed,
  ProximityZone? zone,
});

class ProximityAlerts {
  ProximityAlerts(this._store, this._push);

  final ProximityZoneStore _store;
  final ProximityPush _push;
  Future<void> _writes = Future<void>.value();
  bool _disposed = false;

  Future<ProximitySettings> read() async {
    final available = await _push.initialize();
    if (!available) return (available: false, allowed: false, zone: null);
    return (
      available: true,
      allowed: await _push.isAllowed(),
      zone: await _store.read(),
    );
  }

  Future<bool> activate(ProximityZone zone) => _write(() async {
    if (!await _push.initialize()) {
      throw const ProximityIssue(
        'Los avisos push no están configurados en esta versión.',
      );
    }
    if (!await _push.isAllowed() && !await _push.requestPermission()) {
      return false;
    }
    final installationId = await _push.registerInstallation();
    if (installationId == null || installationId.isEmpty) {
      throw const ProximityIssue(
        'Android no pudo registrar este teléfono para recibir avisos.',
      );
    }
    await _store.save(zone, installationId);
    await _push.setAutoInit(true);
    return true;
  });

  Future<void> disable() => _write(() async {
    await _store.disable();
    await _push.setAutoInit(false);
  });

  Future<void> syncRegistration() => _write(() async {
    if (!await _push.initialize() || !await _push.isAllowed()) return;
    if (await _store.read() == null) return;
    final installationId = await _push.registerInstallation();
    if (installationId != null && installationId.isNotEmpty) {
      await _store.refreshInstallation(installationId);
      await _push.setAutoInit(true);
    }
  });

  Future<void> refreshInstallation(String installationId) => _write(() async {
    if (installationId.isNotEmpty && await _push.isAllowed()) {
      await _store.refreshInstallation(installationId);
    }
  });

  Future<T> _write<T>(Future<T> Function() action) {
    final result = _writes.then((_) {
      if (_disposed) throw StateError('Proximity alerts disposed');
      return action();
    });
    _writes = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  void dispose() {
    _disposed = true;
    _push.dispose();
  }
}

class ProximityIssue implements Exception {
  const ProximityIssue(this.message);

  final String message;
}

class ProximityScope extends InheritedWidget {
  const ProximityScope({super.key, required this.alerts, required super.child});

  final ProximityAlerts alerts;

  static ProximityAlerts? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ProximityScope>()?.alerts;

  @override
  bool updateShouldNotify(ProximityScope oldWidget) =>
      oldWidget.alerts != alerts;
}
