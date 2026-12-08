import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maypi/app/app.dart';
import 'package:maypi/features/home/presentation/citizen_home_screen.dart';
import 'package:maypi/features/map/views/widgets/citizen_map_overlays.dart';
import 'package:maypi/features/operator/presentation/operator_screen.dart';
import 'package:maypi/features/tracking/models/active_route.dart';
import 'package:maypi/features/tracking/services/citizen_tracking.dart';
import 'package:maypi/features/tracking/services/operator_tracking.dart';
import 'package:maypi/features/tracking/services/route_store.dart';
import 'package:maypi/features/tracking/services/supabase_route_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets(
    'Inicio and the map follow the shared feed without sample markers',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final feed = _TestStore();
      final now = DateTime.now();
      final tracking = CitizenTracking(feed, () async {}, clock: () => now);

      await tester.pumpWidget(
        TrackingScope(
          tracking: tracking,
          child: const MaypiApp(entry: CitizenHomeScreen()),
        ),
      );
      final connect = tracking.connect();
      await tester.pump();
      await connect;
      feed.connections.add(true);
      feed.events.add(null);
      await tester.pumpAndSettle();
      expect(find.text('8 min'), findsNothing);
      expect(find.text('Sin recorrido activo'), findsWidgets);

      await tester.tap(find.text('En vivo'));
      await tester.pumpAndSettle();
      expect(find.byType(TruckMarker), findsNothing);
      expect(find.byType(CitizenMarker), findsNothing);

      feed.events.add(_route(now));
      await tester.pumpAndSettle();
      final markers = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
      expect(markers.markers.single.point, const LatLng(-13.63, -72.88));

      feed.events.add(null);
      await tester.pumpAndSettle();
      expect(find.byType(TruckMarker), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      tracking.dispose();
      await feed.dispose();
    },
  );

  testWidgets('conductor checks permission and waits for route closure', (
    tester,
  ) async {
    final store = _TestOperatorStore();
    final auth = _TestOperatorAuth();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaypiApp(
        entry: CitizenHomeScreen(
          operatorBuilder: (_) => OperatorScreen(auth: auth, store: store),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Menú'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modo conductor'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'test@example.com');
    await tester.enterText(fields.at(1), 'test-password');
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('no está habilitada'), findsOneWidget);
    expect(find.text('Iniciar recorrido'), findsNothing);
    expect(auth.signOutCount, 1);

    store.authorized = true;
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();
    store.connections.add(false);
    store.events.add(_route(DateTime.now()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar recorrido anterior'));
    await tester.pumpAndSettle();
    expect(find.text('Cierre pendiente'), findsOneWidget);

    await tester.tap(find.byTooltip('Volver a Inicio'));
    await tester.pumpAndSettle();
    expect(find.byType(OperatorScreen), findsOneWidget);
    expect(find.text('Cerrar sesión'), findsNothing);
    expect(store.writes, isEmpty);

    store.connections.add(true);
    await tester.pumpAndSettle();
    expect(store.writes, ['finish']);
    await tester.tap(find.byTooltip('Volver a Inicio'));
    await tester.pumpAndSettle();
    expect(find.text('Hola 👋'), findsOneWidget);
  });

  test(
    'citizen keeps the last fix offline and distinguishes stale and closed',
    () async {
      final feed = _TestStore();
      final start = DateTime.now().toUtc();
      var now = start;
      final tracking = CitizenTracking(feed, () async {}, clock: () => now);
      addTearDown(feed.dispose);
      addTearDown(tracking.dispose);

      await tracking.connect();
      expect(tracking.status, TrackingStatus.connecting);
      feed.connections.add(true);
      feed.events.add(null);
      expect(tracking.status, TrackingStatus.idle);

      feed.events.add(_route(start));
      expect(tracking.status, TrackingStatus.active);
      expect(tracking.route!.latest.position.longitude, -72.88);
      now = start.add(const Duration(minutes: 2));
      expect(tracking.status, TrackingStatus.stale);
      feed.connections.add(false);
      expect(tracking.status, TrackingStatus.offline);
      expect(tracking.route, isNotNull);
      feed.connections.add(true);
      feed.events.addError(const FormatException());
      expect(tracking.status, TrackingStatus.error);
      feed.events.add(null);
      expect(tracking.status, TrackingStatus.idle);
      expect(tracking.route, isNull);
    },
  );

  test(
    'operator throttles, replays in order and stops capture while offline',
    () async {
      final store = _TestStore();
      final positions = StreamController<RoutePoint>.broadcast(sync: true);
      var permissionChecks = 0;
      final tracking = OperatorTracking(
        store,
        'operator',
        prepare: () async {
          permissionChecks++;
        },
        positions: () => positions.stream,
      );
      addTearDown(store.dispose);
      addTearDown(positions.close);
      addTearDown(tracking.dispose);
      store.connections.add(true);
      store.events.add(null);

      await tracking.prepareOnEntry();
      expect(permissionChecks, 1);
      expect(positions.hasListener, isFalse);
      expect(store.writes, isEmpty);
      expect(tracking.canStart, isTrue);
      await tracking.start();
      expect(permissionChecks, 2);
      final now = DateTime.now().toUtc();
      positions.add(_point(now));
      await pumpEventQueue();
      expect(store.writes, ['start']);
      expect(tracking.phase, OperatorPhase.sending);

      store.connections.add(false);
      positions.add(_point(now.add(const Duration(seconds: 1))));
      positions.add(_point(now.add(const Duration(seconds: 5))));
      positions.add(_point(now.add(const Duration(seconds: 10))));
      expect(tracking.pendingPoints, 2);
      store.connections.add(true);
      await pumpEventQueue();
      expect(store.writes, ['start', 'point 2', 'point 3']);
      expect(tracking.pendingPoints, 0);

      store.connections.add(false);
      await tracking.finish();
      expect(tracking.phase, OperatorPhase.closing);
      expect(positions.hasListener, isFalse);
      store.connections.add(true);
      await pumpEventQueue();
      expect(store.writes, ['start', 'point 2', 'point 3', 'finish']);
      expect(tracking.phase, OperatorPhase.idle);
    },
  );

  for (final lostAcknowledgment in [false, true]) {
    test(
      'finishing during the first write, lost acknowledgment: $lostAcknowledgment',
      () async {
        final store = _TestStore();
        final positions = StreamController<RoutePoint>.broadcast(sync: true);
        final tracking = OperatorTracking(
          store,
          'operator',
          prepare: () async {},
          positions: () => positions.stream,
        );
        addTearDown(store.dispose);
        addTearDown(positions.close);
        addTearDown(tracking.dispose);
        store.startGate = Completer<void>();
        store.connections.add(true);
        store.events.add(null);
        await tracking.start();
        positions.add(_point(DateTime.now()));
        await tracking.finish();
        expect(tracking.phase, OperatorPhase.closing);
        expect(positions.hasListener, isFalse);

        if (lostAcknowledgment) {
          store.connections.add(false);
          store.startGate!.completeError(
            TimeoutException('First write not acknowledged'),
          );
          await pumpEventQueue();
          expect(tracking.phase, OperatorPhase.closing);
          expect(store.writes, ['start']);
          store.connections.add(true);
        } else {
          store.startGate!.complete();
        }
        await pumpEventQueue();
        expect(store.writes, ['start', 'finish']);
        expect(tracking.phase, OperatorPhase.idle);
      },
    );
  }
}

RoutePoint _point(DateTime time) =>
    RoutePoint(const LatLng(-13.63, -72.88), time);

ActiveRoute _route(DateTime time) => ActiveRoute(
  id: 'route',
  ownerUid: 'operator',
  source: RouteSource.gps,
  points: [_point(time)],
);

class _TestStore extends Fake implements RoutePublisher {
  final connections = StreamController<bool>.broadcast(sync: true);
  final events = StreamController<ActiveRoute?>.broadcast(sync: true);
  final writes = <String>[];
  Completer<void>? startGate;

  @override
  Stream<bool> get connection => connections.stream;

  @override
  Stream<ActiveRoute?> get routes => events.stream;

  @override
  String newRouteId() => 'route';

  @override
  Future<void> start(String routeId, String uid, RoutePoint firstPoint) async {
    writes.add('start');
    await startGate?.future;
  }

  @override
  Future<void> publish(String routeId, int sequence, RoutePoint point) async {
    writes.add('point $sequence');
  }

  @override
  Future<void> finish(String routeId, String uid) async {
    writes.add('finish');
  }

  Future<void> dispose() async {
    await connections.close();
    await events.close();
  }
}

class _TestOperatorStore extends _TestStore implements SupabaseRouteStore {
  bool authorized = false;

  @override
  Future<bool> isOperator() async => authorized;
}

class _TestOperatorAuth extends Fake implements GoTrueClient {
  @override
  User? currentUser;

  int signOutCount = 0;

  @override
  Future<AuthResponse> signInWithPassword({
    String? email,
    String? phone,
    required String password,
    String? captchaToken,
  }) async {
    currentUser = const User(
      id: 'operator',
      aud: 'authenticated',
      appMetadata: {},
      userMetadata: {},
      createdAt: '2026-01-01T00:00:00Z',
    );
    return AuthResponse(user: currentUser);
  }

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.local}) async {
    signOutCount++;
    currentUser = null;
  }
}
