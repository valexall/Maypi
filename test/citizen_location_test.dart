import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';
import 'package:maypi/app/app.dart';
import 'package:maypi/features/home/presentation/citizen_home_screen.dart';
import 'package:maypi/features/map/views/widgets/citizen_map_overlays.dart';
import 'package:maypi/features/tracking/presentation/citizen_location_access.dart';
import 'package:maypi/features/tracking/services/abancay_streets.dart';
import 'package:maypi/features/tracking/services/citizen_address.dart';
import 'package:maypi/features/tracking/services/device_location.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled streets resolve a nearby road in Abancay', () async {
    expect(
      await nearestAbancayStreet(const LatLng(-13.634, -72.881)),
      isNotNull,
    );
    expect(await nearestAbancayStreet(const LatLng(-12.046, -77.043)), isNull);
  });

  test('address labels prefer streets and skip plus codes', () {
    expect(
      citizenAddressLabel([
        const Placemark(thoroughfare: ' Jr. Lima ', locality: 'Abancay'),
      ]),
      'Jr. Lima',
    );
    expect(
      citizenAddressLabel([
        const Placemark(street: 'Av. Tamburco, Abancay', locality: 'Abancay'),
      ]),
      'Av. Tamburco',
    );
    expect(
      citizenAddressLabel([
        const Placemark(street: '96GJ+27, Abancay', locality: 'Abancay'),
      ]),
      'Abancay',
    );
    expect(citizenAddressLabel([const Placemark(street: '96GJ+27')]), isNull);
  });

  testWidgets('the map shows the citizen fix without a tracking service', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final firstFix = Completer<LatLng>();
    final permissionRequests = <bool>[];
    const firstPosition = LatLng(-13.634, -72.881);
    const updatedPosition = LatLng(-13.635, -72.882);

    await tester.pumpWidget(
      CitizenLocationAccess(
        readPosition: ({required requestPermission}) {
          permissionRequests.add(requestPermission);
          return requestPermission
              ? firstFix.future
              : Future.value(updatedPosition);
        },
        resolveAddress: (position) async =>
            position == firstPosition ? 'Jr. Lima' : 'Av. Tamburco',
        child: const MaypiApp(entry: CitizenHomeScreen()),
      ),
    );
    expect(permissionRequests, [true]);
    await tester.pump();
    expect(find.text('Buscando ubicación…'), findsOneWidget);

    await tester.tap(find.text('En vivo'));
    await tester.pumpAndSettle();
    expect(find.byType(CitizenMarker), findsNothing);
    expect(find.byType(TruckMarker), findsNothing);
    expect(find.text('Seguimiento no disponible'), findsOneWidget);

    firstFix.complete(firstPosition);
    await tester.pumpAndSettle();
    LatLng markerPosition() => tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .singleWhere((marker) => marker.child is CitizenMarker)
        .point;
    expect(markerPosition(), firstPosition);
    expect(find.text('Usted está aquí'), findsOneWidget);

    _returnFromSettings(tester);
    await tester.pumpAndSettle();
    expect(permissionRequests, [true, false]);
    expect(markerPosition(), updatedPosition);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Av. Tamburco'), findsOneWidget);
  });

  testWidgets('denial leaves the map available and allows manual retry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final permissionRequests = <bool>[];

    await tester.pumpWidget(
      CitizenLocationAccess(
        readPosition: ({required requestPermission}) async {
          permissionRequests.add(requestPermission);
          if (permissionRequests.length < 3) {
            throw const LocationIssue('Permiso denegado.');
          }
          return const LatLng(-13.634, -72.881);
        },
        resolveAddress: (_) async => throw StateError('Geocoder offline'),
        child: const MaypiApp(entry: CitizenHomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Usar mi ubicación'), findsOneWidget);
    expect(find.text('En vivo'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);

    _returnFromSettings(tester);
    await tester.pumpAndSettle();
    expect(permissionRequests, [true, false]);

    await tester.tap(find.text('Usar mi ubicación'));
    await tester.pumpAndSettle();
    expect(permissionRequests, [true, false, true]);
    expect(find.text('Calle no disponible'), findsOneWidget);
    await tester.tap(find.text('En vivo'));
    await tester.pumpAndSettle();
    expect(find.text('Usted está aquí'), findsOneWidget);
  });
}

void _returnFromSettings(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}
