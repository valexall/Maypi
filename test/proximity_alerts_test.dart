import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:maypi/app/app.dart';
import 'package:maypi/features/home/presentation/citizen_home_screen.dart';
import 'package:maypi/features/proximity/presentation/proximity_screen.dart';
import 'package:maypi/features/proximity/services/proximity_alerts.dart';

void main() {
  const center = LatLng(-13.63, -72.88);

  test(
    'requests permission before registering and never saves a denied zone',
    () async {
      final store = _Store();
      final push = _Push();
      final alerts = ProximityAlerts(store, push);
      addTearDown(alerts.dispose);

      final zone = ProximityZone(center, 300);
      expect(await alerts.activate(zone), isFalse);
      expect(push.registrations, 0);
      expect(store.zone, isNull);
      push.grantPermission = true;
      expect(await alerts.activate(zone), isTrue);
      expect(store.zone, zone);
      expect(store.installation, 'test-fid');

      await alerts.disable();
      await alerts.refreshInstallation('new-fid');
      await alerts.syncRegistration();
      expect(store.zone, isNull);
      expect(store.installation, isNull);
      expect(push.registrations, 1);
    },
  );

  testWidgets('the bell explains when Supabase is absent', (tester) async {
    await tester.pumpWidget(const MaypiApp(entry: CitizenHomeScreen()));
    await tester.tap(find.byTooltip('Notificaciones'));
    await tester.pumpAndSettle();
    expect(find.byType(ProximityScreen), findsOneWidget);
    expect(find.textContaining('conectada a Supabase'), findsOneWidget);
    expect(find.text('Activar avisos'), findsNothing);
  });

  testWidgets('chooses a point and radius, saves the zone and turns it off', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = _Store();
    final push = _Push()..grantPermission = true;
    final alerts = ProximityAlerts(store, push);
    addTearDown(alerts.dispose);

    await tester.pumpWidget(
      ProximityScope(
        alerts: alerts,
        child: const MaypiApp(entry: CitizenHomeScreen()),
      ),
    );
    await tester.tap(find.byTooltip('Notificaciones'));
    await tester.pumpAndSettle();
    final activate = find.widgetWithText(FilledButton, 'Activar avisos');
    expect(tester.widget<FilledButton>(activate).onPressed, isNull);

    await tester.tap(find.byType(FlutterMap));
    await tester.tap(find.text('500 m'));
    await tester.pumpAndSettle();
    final circles = tester
        .widget<CircleLayer>(find.byType(CircleLayer))
        .circles;
    expect(circles.single.radius, 500);
    expect(circles.single.useRadiusInMeter, isTrue);
    expect(store.zone, isNull);
    await tester.ensureVisible(activate);
    await tester.tap(activate);
    await tester.pumpAndSettle();
    expect(store.zone?.center, circles.single.point);
    expect(store.zone?.radius, 500);
    expect(find.text('Avisos activados'), findsOneWidget);

    final disable = find.text('Desactivar avisos');
    await tester.ensureVisible(disable);
    await tester.tap(disable);
    await tester.pumpAndSettle();
    expect(store.zone, isNull);
    expect(find.text('Avisos desactivados'), findsOneWidget);
  });
}

class _Store implements ProximityZoneStore {
  ProximityZone? zone;
  String? installation;

  @override
  Future<ProximityZone?> read() async => zone;

  @override
  Future<void> save(ProximityZone zone, String installationId) async {
    this.zone = zone;
    installation = installationId;
  }

  @override
  Future<void> refreshInstallation(String installationId) async {
    if (zone != null) installation = installationId;
  }

  @override
  Future<void> disable() async {
    zone = null;
    installation = null;
  }
}

class _Push implements ProximityPush {
  bool grantPermission = false;
  bool allowed = false;
  int registrations = 0;

  @override
  Future<bool> initialize() async => true;

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<bool> requestPermission() async => allowed = grantPermission;

  @override
  Future<String?> registerInstallation() async {
    registrations++;
    return 'test-fid';
  }

  @override
  Future<void> setAutoInit(bool enabled) async {}

  @override
  void dispose() {}
}
