import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/active_route.dart';
import 'route_store.dart';

class SupabaseRouteStore implements RoutePublisher {
  SupabaseRouteStore(this._client);

  static const _timeout = Duration(seconds: 8);
  static const _pageSize = 500;
  final SupabaseClient _client;
  late final _connections = StreamController<bool>.broadcast();
  late final _routes = StreamController<ActiveRoute?>.broadcast(
    onListen: _listen,
    onCancel: _stop,
  );

  RealtimeChannel? _channel;
  Timer? _resync;
  int _generation = 0;
  int? _syncing;
  bool _resyncRequested = false;
  bool _subscribed = false;
  bool? _online;
  int? _revision;
  ActiveRoute? _cached;

  @override
  Stream<bool> get connection => _connections.stream;

  @override
  Stream<ActiveRoute?> get routes => _routes.stream;

  Future<bool> isOperator() async =>
      await _client.rpc<bool>('maypi_is_operator').timeout(_timeout);

  void _listen() {
    final generation = ++_generation;
    _channel = _client
        .channel('maypi-tracking-$generation')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'maypi_tracking_state',
          callback: (_) => _requestSync(generation),
        )
        .subscribe((status, error) {
          if (generation != _generation) return;
          _subscribed = status == RealtimeSubscribeStatus.subscribed;
          if (_subscribed) {
            _requestSync(generation);
          } else {
            _setOnline(false);
          }
        });
    // Poll as a safety net for missed events and for the HTTP side of reconnects.
    _resync = Timer.periodic(const Duration(seconds: 12), (_) {
      _requestSync(generation);
    });
    _requestSync(generation);
  }

  void _stop() {
    _generation++;
    _resync?.cancel();
    final channel = _channel;
    _channel = null;
    _subscribed = false;
    _online = null;
    _revision = null;
    _cached = null;
    _resyncRequested = false;
    if (channel != null) unawaited(_removeChannel(channel));
  }

  Future<void> _removeChannel(RealtimeChannel channel) async {
    try {
      await _client.removeChannel(channel);
    } catch (_) {
      // Callbacks from a retired channel are already ignored.
    }
  }

  void _requestSync(int generation) {
    if (generation != _generation) return;
    if (_syncing == generation) {
      _resyncRequested = true;
      return;
    }
    unawaited(_sync(generation));
  }

  Future<void> _sync(int generation) async {
    _syncing = generation;
    try {
      final state = await _client
          .from('maypi_tracking_state')
          .select('route_id, operator_id, last_sequence, revision')
          .eq('slot', 1)
          .single()
          .timeout(_timeout);
      if (generation != _generation) return;
      final revision = state['revision'] as int;
      if (_revision != revision) {
        final id = state['route_id'] as String?;
        ActiveRoute? route;
        if (id != null) {
          final lastSequence = state['last_sequence'] as int;
          final cached = _cached;
          final points = <RoutePoint>[if (cached?.id == id) ...cached!.points];
          while (points.length < lastSequence) {
            final page = await _client
                .from('maypi_route_points')
                .select('sequence, latitude, longitude, captured_at')
                .eq('route_id', id)
                .gt('sequence', points.length)
                .lte('sequence', lastSequence)
                .order('sequence')
                .limit(_pageSize)
                .timeout(_timeout);
            if (generation != _generation) return;
            // Closing the route may have removed these rows after the state read.
            if (page.isEmpty) return;
            for (final row in page) {
              if (row['sequence'] != points.length + 1) {
                throw const FormatException('Secuencia de puntos incompleta');
              }
              points.add(RoutePoint.fromRow(row));
            }
          }
          route = ActiveRoute(
            id: id,
            ownerUid: state['operator_id'] as String,
            source: RouteSource.gps,
            points: points,
          );
        }
        _cached = route;
        _revision = revision;
        _routes.add(route);
      }
      _setOnline(_subscribed);
    } on PostgrestException catch (error, stack) {
      if (generation != _generation) return;
      _setOnline(false);
      _revision = null;
      _routes.addError(error, stack);
    } on FormatException catch (error, stack) {
      if (generation != _generation) return;
      _setOnline(false);
      _revision = null;
      _routes.addError(error, stack);
    } catch (_) {
      if (generation == _generation) _setOnline(false);
    } finally {
      if (generation == _generation) {
        _syncing = null;
        if (_resyncRequested) {
          _resyncRequested = false;
          _requestSync(generation);
        }
      }
    }
  }

  void _setOnline(bool value) {
    if (_online == value) return;
    _online = value;
    _connections.add(value);
  }

  @override
  String newRouteId() => const Uuid().v4();

  @override
  Future<void> start(String routeId, String uid, RoutePoint firstPoint) async {
    try {
      await _client
          .rpc<void>(
            'maypi_start_route',
            params: {'p_route_id': routeId, ..._pointParams(firstPoint)},
          )
          .timeout(_timeout);
    } on PostgrestException catch (error) {
      if (error.code == 'M0001') {
        throw StateError('Ya hay un recorrido activo.');
      }
      if (error.code == 'M0002') {
        throw StateError('Este recorrido ya se cerró.');
      }
      rethrow;
    }
  }

  @override
  Future<void> publish(String routeId, int sequence, RoutePoint point) async {
    await _client
        .rpc<void>(
          'maypi_publish_point',
          params: {
            'p_route_id': routeId,
            'p_sequence': sequence,
            ..._pointParams(point),
          },
        )
        .timeout(_timeout);
  }

  Map<String, Object> _pointParams(RoutePoint point) => {
    'p_latitude': point.position.latitude,
    'p_longitude': point.position.longitude,
    'p_captured_at': point.capturedAt.toUtc().toIso8601String(),
  };

  @override
  Future<void> finish(String routeId, String uid) async {
    await _client
        .rpc<void>('maypi_finish_route', params: {'p_route_id': routeId})
        .timeout(_timeout);
  }
}
