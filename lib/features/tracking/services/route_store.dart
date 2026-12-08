import '../models/active_route.dart';

abstract interface class RouteFeed {
  Stream<bool> get connection;
  Stream<ActiveRoute?> get routes;
}

abstract interface class RoutePublisher implements RouteFeed {
  String newRouteId();
  Future<void> start(String routeId, String uid, RoutePoint firstPoint);
  Future<void> publish(String routeId, int sequence, RoutePoint point);
  Future<void> finish(String routeId, String uid);
}
