import 'package:latlong2/latlong.dart';

import '../models/citizen_map_data.dart';

/// Provee datos estáticos para el prototipo mientras no exista una fuente real.
class SampleCitizenMapService {
  CitizenMapData loadMapData() => CitizenMapData(
    center: const LatLng(-13.6333, -72.8814),
    truckPosition: const LatLng(-13.6312, -72.8794),
    route: const [
      LatLng(-13.6363, -72.8873),
      LatLng(-13.6357, -72.8855),
      LatLng(-13.6350, -72.8837),
      LatLng(-13.6336, -72.8822),
      LatLng(-13.6321, -72.8808),
      LatLng(-13.6312, -72.8794),
    ],
  );
}
