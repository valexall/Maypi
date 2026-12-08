import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../models/active_route.dart';
import 'device_location.dart';
import 'route_store.dart';

enum OperatorPhase { idle, locating, sending, closing }

class OperatorTracking extends ChangeNotifier {
  OperatorTracking(
    this._store,
    this.uid, {
    Future<void> Function()? prepare,
    Stream<RoutePoint> Function()? positions,
  }) : _prepare = prepare ?? prepareOperatorLocation,
       _positions = positions ?? operatorLocationStream {
    _connectionSubscription = _store.connection.listen((value) {
      connected = value;
      if (value) _blocked = false;
      _report();
      unawaited(_drain());
    }, onError: _feedError);
    _routeSubscription = _store.routes.listen((value) {
      remoteRoute = value;
      routeLoaded = true;
      _report();
    }, onError: _feedError);
  }

  static const _maxBuffered = 720;
  final RoutePublisher _store;
  final String uid;
  final Future<void> Function() _prepare;
  final Stream<RoutePoint> Function() _positions;
  final _buffer = Queue<(int, RoutePoint)>();
  late final StreamSubscription<bool> _connectionSubscription;
  late final StreamSubscription<ActiveRoute?> _routeSubscription;
  StreamSubscription<RoutePoint>? _locationSubscription;
  Timer? _firstFixTimer;
  String? _routeId;
  bool _created = false;
  bool _startAttempted = false;
  bool _draining = false;
  bool _blocked = false;
  bool _disposed = false;
  bool _preparing = false;
  int _sequence = 0;
  DateTime? _lastCapture;

  OperatorPhase phase = OperatorPhase.idle;
  ActiveRoute? remoteRoute;
  bool connected = false;
  bool routeLoaded = false;
  DateTime? lastSent;
  int droppedPoints = 0;
  String? error;
  LocationIssue? locationIssue;

  int get pendingPoints => _buffer.length;
  bool get canRetry => _blocked && connected && phase != OperatorPhase.idle;
  bool get canStart =>
      phase == OperatorPhase.idle &&
      !_preparing &&
      connected &&
      routeLoaded &&
      remoteRoute == null;

  bool get canClosePrevious =>
      phase == OperatorPhase.idle && remoteRoute?.ownerUid == uid;

  Future<void> prepareOnEntry() async {
    if (_disposed || _preparing || phase != OperatorPhase.idle) return;
    _preparing = true;
    _report();
    try {
      await _prepare();
    } on LocationIssue catch (issue) {
      locationIssue = issue;
      error = issue.message;
    } catch (_) {
      error = 'No se pudieron comprobar los permisos del operador.';
    } finally {
      _preparing = false;
      _report();
    }
  }

  Future<void> start() async {
    if (!canStart || _disposed) return;
    _preparing = true;
    error = null;
    locationIssue = null;
    lastSent = null;
    droppedPoints = 0;
    phase = OperatorPhase.locating;
    _report();
    try {
      await _prepare();
      if (_disposed || phase != OperatorPhase.locating) return;
      _routeId = _store.newRouteId();
      _locationSubscription = _positions().listen(
        _capture,
        onError: _locationError,
      );
      _firstFixTimer = Timer(const Duration(seconds: 40), () {
        if (_lastCapture != null) return;
        error =
            'No llegó una posición GPS válida. Inténtalo nuevamente al aire libre.';
        unawaited(finish());
      });
    } on LocationIssue catch (issue) {
      locationIssue = issue;
      error = issue.message;
      _reset();
    } catch (_) {
      error = 'No se pudo iniciar la captura GPS.';
      _reset();
    } finally {
      _preparing = false;
      _report();
    }
  }

  void _capture(RoutePoint point) {
    if (_disposed ||
        (phase != OperatorPhase.locating && phase != OperatorPhase.sending)) {
      return;
    }
    final previous = _lastCapture;
    if (previous == null &&
        DateTime.now().difference(point.capturedAt) >
            const Duration(seconds: 15)) {
      return;
    }
    if (previous != null &&
        point.capturedAt.difference(previous) < const Duration(seconds: 5)) {
      return;
    }
    _firstFixTimer?.cancel();
    _lastCapture = point.capturedAt;
    if (_buffer.length == _maxBuffered) {
      droppedPoints++;
    } else {
      _buffer.add((++_sequence, point));
    }
    _report();
    unawaited(_drain());
  }

  void retry() {
    _blocked = false;
    error = null;
    _report();
    unawaited(_drain());
  }

  Future<void> finish() async {
    if (_disposed || phase == OperatorPhase.closing) return;
    if (phase == OperatorPhase.idle) {
      if (!canClosePrevious) return;
      _routeId = remoteRoute!.id;
      _created = true;
      _startAttempted = true;
    }
    phase = OperatorPhase.closing;
    _blocked = false;
    _firstFixTimer?.cancel();
    _buffer.clear();
    // Capture ends immediately, even while the server confirms closure.
    final subscription = _locationSubscription;
    _locationSubscription = null;
    final cancel = subscription?.cancel();
    _report();
    unawaited(_drain());
    await cancel;
  }

  Future<void> _drain() async {
    if (_draining || _disposed || _blocked) return;
    _draining = true;
    try {
      while (!_disposed && !_blocked) {
        final id = _routeId;
        if (phase == OperatorPhase.closing) {
          if (_startAttempted && id != null) {
            if (!connected) break;
            await _store.finish(id, uid);
          }
          if (!_disposed) _reset();
          break;
        }
        if (!connected || id == null || _buffer.isEmpty) break;
        final entry = _buffer.first;
        if (!_created) {
          _startAttempted = true;
          await _store.start(id, uid, entry.$2);
          _created = true;
        } else {
          await _store.publish(id, entry.$1, entry.$2);
        }
        if (_disposed) return;
        if (_buffer.isNotEmpty && _buffer.first.$1 == entry.$1) {
          _buffer.removeFirst();
        }
        if (phase != OperatorPhase.closing) phase = OperatorPhase.sending;
        lastSent = entry.$2.capturedAt;
        error = null;
        _report();
      }
    } catch (failure) {
      if (_disposed) return;
      if (!_created && failure is StateError) {
        error = failure.message.toString();
        _startAttempted = false;
        unawaited(finish());
        _reset();
      } else {
        _blocked = true;
        error = phase == OperatorPhase.closing
            ? 'No se confirmó el cierre. Reintenta la sincronización.'
            : 'No se confirmó el envío. Revisa la conexión y reintenta.';
      }
    } finally {
      _draining = false;
      _report();
      // An aborted initial transaction cannot leave a pending route.
      if (!_disposed &&
          phase == OperatorPhase.closing &&
          !_startAttempted &&
          !_blocked) {
        _reset();
        _report();
      }
    }
  }

  void _locationError(Object failure) {
    if (kDebugMode) {
      debugPrint('Maypi: interrupción del flujo GPS (${failure.runtimeType}).');
    }
    error =
        'Se interrumpió el GPS. Inicia otro recorrido cuando vuelva la ubicación.';
    unawaited(finish());
  }

  void _feedError(Object _) {
    error = 'No se pudo consultar el recorrido.';
    _report();
  }

  void _reset() {
    phase = OperatorPhase.idle;
    _created = false;
    _startAttempted = false;
    _blocked = false;
    _routeId = null;
    _sequence = 0;
    _lastCapture = null;
    _buffer.clear();
  }

  void _report() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _firstFixTimer?.cancel();
    unawaited(_locationSubscription?.cancel());
    unawaited(_routeSubscription.cancel());
    unawaited(_connectionSubscription.cancel());
    super.dispose();
  }
}
