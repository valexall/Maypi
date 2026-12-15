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
    Future<void> Function({required bool requestPermission})? preparePreview,
    Stream<RoutePoint> Function()? previewPositions,
  }) : _prepare = prepare ?? prepareOperatorLocation,
       _positions = positions ?? operatorLocationStream,
       _preparePreview = preparePreview ?? prepareOperatorPreview,
       _previewPositions =
           previewPositions ??
           (() => operatorLocationStream(publishing: false)) {
    _connectionSubscription = _store.connection.listen((value) {
      connected = value;
      if (value) _blocked = false;
      _report();
      unawaited(_drain());
    }, onError: _feedError);
    _routeSubscription = _store.routes.listen((value) {
      remoteRoute = value;
      routeLoaded = true;
      if (error == _routeReadError) error = null;
      _report();
    }, onError: _feedError);
  }

  static const _maxBuffered = 720;
  static const _routeReadError = 'No se pudo consultar el recorrido.';
  final RoutePublisher _store;
  final String uid;
  final Future<void> Function() _prepare;
  final Stream<RoutePoint> Function() _positions;
  final Future<void> Function({required bool requestPermission})
  _preparePreview;
  final Stream<RoutePoint> Function() _previewPositions;
  final _buffer = Queue<(int, RoutePoint)>();
  late final StreamSubscription<bool> _connectionSubscription;
  late final StreamSubscription<ActiveRoute?> _routeSubscription;
  StreamSubscription<RoutePoint>? _locationSubscription;
  StreamSubscription<RoutePoint>? _previewSubscription;
  Future<void>? _previewStop;
  Future<void>? _captureStop;
  Timer? _firstFixTimer;
  Timer? _previewFixTimer;
  String? _routeId;
  bool _created = false;
  bool _startAttempted = false;
  bool _draining = false;
  bool _blocked = false;
  bool _disposed = false;
  bool _preparing = false;
  bool _previewVisible = false;
  bool _preparingPreview = false;
  int _sequence = 0;
  DateTime? _lastCapture;
  DateTime? _startedAt;

  OperatorPhase phase = OperatorPhase.idle;
  ActiveRoute? remoteRoute;
  RoutePoint? localPosition;
  bool connected = false;
  bool routeLoaded = false;
  DateTime? lastSent;
  int droppedPoints = 0;
  String? error;
  LocationIssue? locationIssue;
  LocationIssue? previewIssue;

  int get pendingPoints => _buffer.length;
  bool get routeReadFailed => error == _routeReadError;
  bool get canRetry => _blocked && connected && phase != OperatorPhase.idle;
  bool get canStart =>
      phase == OperatorPhase.idle &&
      !_preparing &&
      !_preparingPreview &&
      connected &&
      routeLoaded &&
      remoteRoute == null;

  bool get canClosePrevious =>
      phase == OperatorPhase.idle && remoteRoute?.ownerUid == uid;

  ActiveRoute? get publishedRoute {
    final route = remoteRoute;
    return _routeId != null && route?.id == _routeId && route?.ownerUid == uid
        ? route
        : null;
  }

  void setPreviewVisible(bool visible, {bool requestPermission = false}) {
    if (_disposed) return;
    _previewVisible = visible;
    if (visible) {
      unawaited(refreshPreview(requestPermission: requestPermission));
    } else {
      if (phase == OperatorPhase.idle) localPosition = null;
      unawaited(_stopPreview());
    }
  }

  Future<void> refreshPreview({bool requestPermission = true}) async {
    if (!_canPreview || _preparingPreview || _previewSubscription != null) {
      return;
    }
    _preparingPreview = true;
    previewIssue = null;
    _report();
    try {
      await _previewStop;
      await _captureStop;
      if (!_canPreview) return;
      await _preparePreview(requestPermission: requestPermission);
      if (!_canPreview) return;
      _previewSubscription = _previewPositions().listen(
        (point) {
          if (!_canPreview || !_isRecent(point)) return;
          _previewFixTimer?.cancel();
          _updateLocalPosition(point);
          _report();
        },
        onError: (Object _) => _previewUnavailable(),
        onDone: _previewUnavailable,
      );
      _previewFixTimer = Timer(
        const Duration(seconds: 15),
        _previewUnavailable,
      );
    } on LocationIssue catch (issue) {
      _previewUnavailable(issue);
    } catch (_) {
      _previewUnavailable();
    } finally {
      _preparingPreview = false;
      _report();
    }
  }

  bool get _canPreview =>
      !_disposed && _previewVisible && phase == OperatorPhase.idle;

  static bool _isRecent(RoutePoint point) =>
      DateTime.now().difference(point.capturedAt) <=
      const Duration(seconds: 15);

  void _updateLocalPosition(RoutePoint point) {
    final previous = localPosition;
    if (previous == null || !point.capturedAt.isBefore(previous.capturedAt)) {
      localPosition = point;
    }
  }

  void _previewUnavailable([LocationIssue? issue]) {
    if (!_canPreview) return;
    localPosition = null;
    previewIssue =
        issue ??
        const LocationIssue(
          'No se obtuvo tu posición GPS. Inténtalo nuevamente.',
        );
    unawaited(_stopPreview());
    _report();
  }

  Future<void>? _stopPreview() {
    _previewFixTimer?.cancel();
    final subscription = _previewSubscription;
    _previewSubscription = null;
    if (subscription != null) _previewStop = subscription.cancel();
    return _previewStop;
  }

  Future<void>? _stopCapture() {
    final subscription = _locationSubscription;
    _locationSubscription = null;
    if (subscription != null) _captureStop = subscription.cancel();
    return _captureStop;
  }

  Future<void> start() async {
    if (!canStart || _disposed) return;
    final startedAt = DateTime.now().toUtc();
    _preparing = true;
    error = null;
    locationIssue = null;
    lastSent = null;
    droppedPoints = 0;
    _startedAt = startedAt;
    phase = OperatorPhase.locating;
    _report();
    try {
      await _stopPreview();
      if (_disposed || _startedAt != startedAt) return;
      await _prepare();
      if (_disposed || _startedAt != startedAt) return;
      _routeId = _store.newRouteId();
      _locationSubscription = _positions().listen(
        _capture,
        onError: _locationError,
        onDone: () => _locationError(StateError('Flujo GPS finalizado.')),
      );
      _firstFixTimer = Timer(const Duration(seconds: 40), () {
        if (_lastCapture != null) return;
        error =
            'No llegó una posición GPS válida. Inténtalo nuevamente al aire libre.';
        unawaited(finish());
      });
    } on LocationIssue catch (issue) {
      if (_disposed || _startedAt != startedAt) return;
      locationIssue = issue;
      error = issue.message;
      _reset();
    } catch (_) {
      if (_disposed || _startedAt != startedAt) return;
      error = 'No se pudo iniciar la captura GPS.';
      _reset();
    } finally {
      _preparing = false;
      _report();
    }
  }

  void _capture(RoutePoint point) {
    final startedAt = _startedAt;
    if (_disposed ||
        startedAt == null ||
        (phase != OperatorPhase.locating && phase != OperatorPhase.sending)) {
      return;
    }
    final previous = _lastCapture;
    if (point.capturedAt.isBefore(startedAt) || !_isRecent(point)) {
      return;
    }
    _updateLocalPosition(point);
    if (previous != null &&
        point.capturedAt.difference(previous) < const Duration(seconds: 5)) {
      _report();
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
    _startedAt = null;
    _blocked = false;
    _firstFixTimer?.cancel();
    _buffer.clear();
    // Capture ends immediately, even while the server confirms closure.
    final cancel = _stopCapture();
    unawaited(_stopPreview());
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
    if (_disposed ||
        (phase != OperatorPhase.locating && phase != OperatorPhase.sending)) {
      return;
    }
    if (kDebugMode) {
      debugPrint('Maypi: interrupción del flujo GPS (${failure.runtimeType}).');
    }
    error =
        'Se interrumpió el GPS. Inicia otro recorrido cuando vuelva la ubicación.';
    unawaited(finish());
  }

  void _feedError(Object _) {
    error = _routeReadError;
    _report();
  }

  void _reset() {
    phase = OperatorPhase.idle;
    _created = false;
    _startAttempted = false;
    _blocked = false;
    _routeId = null;
    _startedAt = null;
    _sequence = 0;
    _lastCapture = null;
    _buffer.clear();
    if (!_previewVisible) localPosition = null;
    unawaited(refreshPreview(requestPermission: false));
  }

  void _report() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _firstFixTimer?.cancel();
    unawaited(_stopCapture());
    unawaited(_stopPreview());
    unawaited(_routeSubscription.cancel());
    unawaited(_connectionSubscription.cancel());
    super.dispose();
  }
}
