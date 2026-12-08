import 'package:flutter/foundation.dart';

import '../models/citizen_map_data.dart';
import '../services/sample_citizen_map_service.dart';

/// Estado y datos que consume la vista del mapa ciudadano.
class CitizenMapViewModel extends ChangeNotifier {
  CitizenMapViewModel({SampleCitizenMapService? service})
    : _mapData = (service ?? SampleCitizenMapService()).loadMapData();

  final CitizenMapData _mapData;

  CitizenMapData get mapData => _mapData;
}
