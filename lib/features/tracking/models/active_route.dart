import 'package:latlong2/latlong.dart';

enum RouteSource { gps, demo }

class RoutePoint {
  const RoutePoint(this.position, this.capturedAt);

  final LatLng position;
  final DateTime capturedAt;

  factory RoutePoint.fromRow(Map<String, dynamic> row) {
    final latitude = row['latitude'];
    final longitude = row['longitude'];
    final timestamp = row['captured_at'];
    final capturedAt = timestamp is String
        ? DateTime.tryParse(timestamp)
        : null;
    if (latitude is! num ||
        !latitude.isFinite ||
        latitude.abs() > 90 ||
        longitude is! num ||
        !longitude.isFinite ||
        longitude.abs() > 180 ||
        capturedAt == null) {
      throw const FormatException('Coordenadas o fecha inválidas');
    }
    return RoutePoint(
      LatLng(latitude.toDouble(), longitude.toDouble()),
      capturedAt.toUtc(),
    );
  }
}

class ActiveRoute {
  ActiveRoute({
    required this.id,
    required this.ownerUid,
    required this.source,
    required Iterable<RoutePoint> points,
  }) : points = List.unmodifiable(points) {
    if (this.points.isEmpty) {
      throw const FormatException('Recorrido sin puntos');
    }
  }

  final String id;
  final String ownerUid;
  final RouteSource source;
  final List<RoutePoint> points;

  RoutePoint get latest => points.last;
}
