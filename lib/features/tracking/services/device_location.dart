import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/active_route.dart';

enum LocationAction { retry, appSettings, locationSettings }

class LocationIssue implements Exception {
  const LocationIssue(this.message, [this.action = LocationAction.retry]);
  final String message;
  final LocationAction action;
}

Future<void> prepareLocation({
  bool precise = false,
  bool requestPermission = true,
}) async {
  var permission = await Geolocator.checkPermission();
  if (requestPermission && permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.deniedForever) {
    throw const LocationIssue(
      'Habilita el permiso de ubicación en Ajustes.',
      LocationAction.appSettings,
    );
  }
  if (permission != LocationPermission.whileInUse &&
      permission != LocationPermission.always) {
    throw const LocationIssue('Se necesita permiso para mostrar tu ubicación.');
  }
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const LocationIssue(
      'Activa la ubicación del teléfono.',
      LocationAction.locationSettings,
    );
  }
  if (precise &&
      await Geolocator.getLocationAccuracy() ==
          LocationAccuracyStatus.reduced) {
    throw const LocationIssue(
      'Activa la ubicación precisa para mostrar tu posición.',
      LocationAction.appSettings,
    );
  }
}

Future<LatLng> readCitizenLocation({required bool requestPermission}) async {
  await prepareLocation(requestPermission: requestPermission);
  final position = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 15),
    ),
  );
  return LatLng(position.latitude, position.longitude);
}

Future<void> prepareOperatorLocation() async {
  await prepareLocation(precise: true);
  const channel = MethodChannel('maypi/operator');
  if (await channel.invokeMethod<bool>('requestNotifications') != true) {
    throw const LocationIssue(
      'Habilita las notificaciones para que Android muestre el seguimiento activo.',
      LocationAction.appSettings,
    );
  }
}

Future<void> prepareOperatorPreview({required bool requestPermission}) =>
    prepareLocation(precise: true, requestPermission: requestPermission);

Stream<RoutePoint> operatorLocationStream({bool publishing = true}) =>
    Geolocator.getPositionStream(
          locationSettings: AndroidSettings(
            // The location service must also work without a visible activity
            // to resolve Google Play location settings.
            forceLocationManager: true,
            accuracy: LocationAccuracy.high,
            intervalDuration: Duration(seconds: 5),
            foregroundNotificationConfig: publishing
                ? ForegroundNotificationConfig(
                    notificationTitle: 'Maypi · Recorrido activo',
                    notificationText:
                        'Maypi puede compartir tu ubicación en el mapa ciudadano.',
                    notificationChannelName: 'Seguimiento de Maypi',
                    enableWakeLock: true,
                    setOngoing: true,
                  )
                : null,
          ),
        )
        .where((position) => !position.isMocked)
        .map(
          (position) => RoutePoint(
            LatLng(position.latitude, position.longitude),
            position.timestamp.toUtc(),
          ),
        );

Future<void> openLocationSettings(LocationAction action) async {
  if (action == LocationAction.appSettings) {
    await Geolocator.openAppSettings();
  } else if (action == LocationAction.locationSettings) {
    await Geolocator.openLocationSettings();
  }
}
