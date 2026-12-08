import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

Future<List<Object?>>? _roadData;

Future<String?> nearestAbancayStreet(LatLng position) async {
  if (position.latitude < -13.665 ||
      position.latitude > -13.607 ||
      position.longitude < -72.919 ||
      position.longitude > -72.848) {
    return null;
  }
  final roads = await (_roadData ??= _loadRoads());
  return nearestStreetName(position, roads);
}

Future<List<Object?>> _loadRoads() async {
  final data = jsonDecode(
    await rootBundle.loadString('assets/map/abancay_streets.json'),
  );
  return List<Object?>.of((data as Map<String, dynamic>)['roads'] as List);
}

String? nearestStreetName(LatLng position, List<Object?> roads) {
  const latitudeScale = 111320.0;
  final longitudeScale =
      latitudeScale * math.cos(position.latitude * math.pi / 180);
  var minDistanceSquared = 60.0 * 60.0;
  String? nearest;

  for (final road in roads) {
    final row = road as List;
    final points = (row[1] as List).cast<int>();
    for (var i = 2; i < points.length; i += 2) {
      final ay = (points[i - 2] / 1e6 - position.latitude) * latitudeScale;
      final ax = (points[i - 1] / 1e6 - position.longitude) * longitudeScale;
      final by = (points[i] / 1e6 - position.latitude) * latitudeScale;
      final bx = (points[i + 1] / 1e6 - position.longitude) * longitudeScale;
      final dx = bx - ax;
      final dy = by - ay;
      final lengthSquared = dx * dx + dy * dy;
      final fraction = lengthSquared == 0
          ? 0.0
          : (-(ax * dx + ay * dy) / lengthSquared).clamp(0.0, 1.0);
      final x = ax + fraction * dx;
      final y = ay + fraction * dy;
      final distanceSquared = x * x + y * y;
      if (distanceSquared < minDistanceSquared) {
        minDistanceSquared = distanceSquared.toDouble();
        nearest = row[0] as String;
      }
    }
  }
  return nearest;
}
