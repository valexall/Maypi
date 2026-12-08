import 'package:latlong2/latlong.dart';

/// Muestra los datos necesarios para representar el mapa ciudadano.
///
/// La ubicación y el recorrido del camión son de demostración.
class CitizenMapData {
  CitizenMapData({
    required this.center,
    required this.truckPosition,
    required List<LatLng> route,
  }) : route = List.unmodifiable(route);

  final LatLng center;
  final LatLng truckPosition;
  final List<LatLng> route;
}
