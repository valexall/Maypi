import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/active_route.dart';
import 'route_store.dart';

enum TrackingStatus {
  connecting('Conectando'),
  idle('Sin recorrido activo'),
  active('En ruta'),
  stale('Posición desactualizada'),
  offline('Sin conexión'),
  error('No se pudo cargar');

  const TrackingStatus(this.label);
  final String label;
}

class CitizenTracking extends ChangeNotifier {
  CitizenTracking(this._feed, this._signIn, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final RouteFeed _feed;
  final Future<void> Function() _signIn;
  final DateTime Function() _clock;
  StreamSubscription<bool>? _connectionSubscription;
  StreamSubscription<ActiveRoute?>? _routeSubscription;
  Timer? _clockTimer;
  Timer? _initialTimeout;
  bool _disposed = false;
  bool _authenticating = false;
  bool _connected = false;
  bool _hasSnapshot = false;
  bool _timedOut = false;
  bool _failed = false;
  ActiveRoute? route;

  Duration? get age {
    final latest = route?.latest;
    if (latest == null) return null;
    final difference = _clock().difference(latest.capturedAt);
    return difference.isNegative ? Duration.zero : difference;
  }

  TrackingStatus get status {
    if (_failed) return TrackingStatus.error;
    if (!_connected && (_hasSnapshot || _timedOut)) {
      return TrackingStatus.offline;
    }
    if (!_hasSnapshot) {
      return _timedOut ? TrackingStatus.error : TrackingStatus.connecting;
    }
    if (route == null) return TrackingStatus.idle;
    if (age! >= const Duration(minutes: 2)) return TrackingStatus.stale;
    return TrackingStatus.active;
  }

  String get detail {
    final currentAge = age;
    if (currentAge == null) {
      return route == null && status == TrackingStatus.idle
          ? 'El mapa se actualizará cuando inicie un recorrido.'
          : 'Sin posición disponible.';
    }
    final source = route?.source == RouteSource.demo ? 'Demostración · ' : '';
    final time = currentAge.inMinutes > 0
        ? '${currentAge.inMinutes} min'
        : '${currentAge.inSeconds} s';
    return '$sourceÚltima posición hace $time';
  }

  Future<void> connect() async {
    if (_authenticating || _disposed) return;
    _authenticating = true;
    _failed = false;
    _timedOut = false;
    _connected = false;
    _initialTimeout?.cancel();
    _report();
    try {
      await _connectionSubscription?.cancel();
      await _routeSubscription?.cancel();
      await _signIn().timeout(const Duration(seconds: 15));
      if (_disposed) return;
      _initialTimeout = Timer(const Duration(seconds: 12), () {
        _timedOut = true;
        _report();
      });
      _connectionSubscription = _feed.connection.listen((connected) {
        _connected = connected;
        _report();
      }, onError: _onFeedError);
      _routeSubscription = _feed.routes.listen((value) {
        _hasSnapshot = true;
        _initialTimeout?.cancel();
        _failed = false;
        route = value;
        _report();
      }, onError: _onFeedError);
      _clockTimer ??= Timer.periodic(
        const Duration(seconds: 5),
        (_) => _report(),
      );
    } on TimeoutException {
      _timedOut = true;
    } catch (_) {
      _failed = true;
    } finally {
      _authenticating = false;
      _report();
    }
  }

  void _onFeedError(Object error) {
    _failed = true;
    _report();
  }

  void _report() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _clockTimer?.cancel();
    _initialTimeout?.cancel();
    unawaited(_connectionSubscription?.cancel());
    unawaited(_routeSubscription?.cancel());
    super.dispose();
  }
}

class TrackingScope extends InheritedNotifier<CitizenTracking> {
  const TrackingScope({
    super.key,
    required CitizenTracking tracking,
    required super.child,
  }) : super(notifier: tracking);

  static CitizenTracking? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TrackingScope>()?.notifier;
}
