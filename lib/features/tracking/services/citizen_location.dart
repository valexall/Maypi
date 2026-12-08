import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'citizen_address.dart';
import 'device_location.dart';

typedef ReadCitizenPosition =
    Future<LatLng> Function({required bool requestPermission});

class CitizenLocation extends ChangeNotifier {
  CitizenLocation({
    ReadCitizenPosition read = readCitizenLocation,
    ResolveCitizenAddress resolveAddress = resolveCitizenAddress,
  }) : _read = read,
       _resolveAddress = resolveAddress;

  final ReadCitizenPosition _read;
  final ResolveCitizenAddress _resolveAddress;
  Future<LatLng?>? _pending;
  bool _disposed = false;
  bool _locating = false;
  LatLng? _position;
  LocationIssue? _issue;
  String? _address;
  bool _resolvingAddress = false;
  int _addressRequest = 0;

  bool get locating => _locating;
  LatLng? get position => _position;
  LocationIssue? get issue => _issue;
  String? get address => _address;
  bool get resolvingAddress => _resolvingAddress;

  Future<LatLng?> locate({bool requestPermission = true}) {
    if (_disposed) return Future.value(null);
    return _pending ??= _locate(requestPermission);
  }

  Future<LatLng?> _locate(bool requestPermission) async {
    _locating = true;
    _issue = null;
    notifyListeners();
    try {
      final position = await Future.sync(
        () => _read(requestPermission: requestPermission),
      );
      if (_disposed) return null;
      _setPosition(position);
      if (_address == null && !_resolvingAddress) {
        unawaited(_lookupAddress(position));
      }
    } on LocationIssue catch (issue) {
      _setPosition(null);
      _issue = issue;
    } catch (_) {
      _setPosition(null);
      _issue = const LocationIssue(
        'No se obtuvo tu ubicación. Inténtalo nuevamente.',
      );
    } finally {
      _pending = null;
      _locating = false;
      if (!_disposed) notifyListeners();
    }
    return _position;
  }

  void _setPosition(LatLng? position) {
    if (_position == position) return;
    _position = position;
    _addressRequest++;
    _address = null;
    _resolvingAddress = false;
  }

  Future<void> _lookupAddress(LatLng position) async {
    final request = ++_addressRequest;
    _resolvingAddress = true;
    String? address;
    try {
      address = await _resolveAddress(
        position,
      ).timeout(const Duration(seconds: 8));
    } catch (_) {
      // The GPS position is still valid when the system geocoder is unavailable.
    }
    if (_disposed || request != _addressRequest) return;
    _address = address;
    _resolvingAddress = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
