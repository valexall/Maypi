import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';

import 'abancay_streets.dart';

typedef ResolveCitizenAddress = Future<String?> Function(LatLng position);

Future<String?> resolveCitizenAddress(LatLng position) async {
  var places = <Placemark>[];
  try {
    places = await Geocoding()
        .placemarkFromCoordinates(position.latitude, position.longitude)
        .timeout(const Duration(seconds: 4));
  } catch (_) {
    // A missing system result can still be resolved locally in Abancay.
  }
  final street = _streetLabel(places);
  if (street != null) return street;
  final nearby = await nearestAbancayStreet(position);
  return nearby == null ? _areaLabel(places) : 'Cerca de $nearby';
}

String? citizenAddressLabel(List<Placemark> places) =>
    _streetLabel(places) ?? _areaLabel(places);

String? _streetLabel(List<Placemark> places) {
  for (final place in places) {
    final street = _usableLabel(place.thoroughfare);
    if (street != null) return street;

    // Android may supply a full address line even without a thoroughfare.
    final firstLine = place.street?.split(RegExp(r'[,\n]')).first;
    final line = _usableLabel(firstLine);
    final area = [
      place.subLocality,
      place.locality,
      place.subAdministrativeArea,
      place.administrativeArea,
      place.country,
    ].map((value) => value?.trim().toLowerCase());
    if (line != null && !area.contains(line.toLowerCase())) return line;
  }
  return null;
}

String? _areaLabel(List<Placemark> places) {
  for (final place in places) {
    for (final value in [
      place.subLocality,
      place.locality,
      place.subAdministrativeArea,
    ]) {
      final label = _usableLabel(value);
      if (label != null) return label;
    }
  }
  return null;
}

final _plusCode = RegExp(
  r'^[23456789CFGHJMPQRVWX]{4,8}\+[23456789CFGHJMPQRVWX]{2,3}\b',
  caseSensitive: false,
);
final _numbersOnly = RegExp(r'^\d+\s*[a-z]?$', caseSensitive: false);

String? _usableLabel(String? value) {
  final label = value?.trim();
  if (label == null ||
      label.isEmpty ||
      _numbersOnly.hasMatch(label) ||
      _plusCode.hasMatch(label)) {
    return null;
  }
  return label;
}
