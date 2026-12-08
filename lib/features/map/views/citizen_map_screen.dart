import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/theme/app_theme.dart';
import '../../tracking/presentation/citizen_location_access.dart';
import '../../tracking/presentation/location_prompt.dart';
import '../../tracking/services/citizen_location.dart';
import '../../tracking/services/citizen_tracking.dart';
import '../viewmodels/citizen_map_view_model.dart';
import 'widgets/citizen_map_overlays.dart';

class CitizenMapScreen extends StatefulWidget {
  const CitizenMapScreen({super.key});

  @override
  State<CitizenMapScreen> createState() => _CitizenMapScreenState();
}

class _CitizenMapScreenState extends State<CitizenMapScreen> {
  static const _initialZoom = 15.0;

  final _mapController = MapController();
  late final CitizenMapViewModel _viewModel;
  CitizenTracking? _tracking;
  CitizenLocation? _location;
  bool _mapReady = false;
  bool _centeredOnCitizen = false;
  String? _centeredRouteId;

  @override
  void initState() {
    super.initState();
    _viewModel = CitizenMapViewModel();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tracking = TrackingScope.of(context);
    _location = CitizenLocationAccess.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _centerOnNewData());
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        final mapData = _viewModel.mapData;
        final tracking = _tracking;
        final activeRoute = tracking?.route;
        final truck = tracking == null
            ? mapData.truckPosition
            : activeRoute?.latest.position;
        final location = _location;
        final citizen = location?.position;
        final route = tracking == null
            ? mapData.route
            : activeRoute?.points.map((point) => point.position).toList() ??
                  const <LatLng>[];
        return Stack(
          children: [
            Positioned.fill(
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter:
                      citizen ?? activeRoute?.latest.position ?? mapData.center,
                  initialZoom: _initialZoom,
                  minZoom: 12,
                  maxZoom: 19,
                  onMapReady: () {
                    _mapReady = true;
                    _centerOnNewData();
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.maypi',
                  ),
                  PolylineLayer(
                    polylines: [
                      if (route.length > 1)
                        Polyline(
                          points: route,
                          color: AppColors.gpsGreen,
                          strokeWidth: 5,
                          borderColor: Colors.white,
                          borderStrokeWidth: 2,
                        ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      if (truck != null)
                        Marker(
                          point: truck,
                          width: 122,
                          height: 48,
                          child: const TruckMarker(),
                        ),
                      if (citizen != null)
                        Marker(
                          point: citizen,
                          width: CitizenMarker.width,
                          height: CitizenMarker.height,
                          alignment: Alignment.center,
                          child: const CitizenMarker(),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  children: [
                    CitizenMapHeader(onRecenter: _recenter),
                    const Spacer(),
                    Align(
                      alignment: Alignment.centerRight,
                      child: MapControls(
                        onZoomIn: () => _zoom(1),
                        onZoomOut: () => _zoom(-1),
                        onRecenter: _recenter,
                        onLocate: location == null
                            ? null
                            : () => _locate(location),
                      ),
                    ),
                    const SizedBox(height: 16),
                    RouteSummaryCard(tracking: tracking),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  void _zoom(double by) {
    if (!_mapReady) return;
    final camera = _mapController.camera;
    _mapController.move(camera.center, camera.zoom + by);
  }

  void _recenter() {
    if (!_mapReady) return;
    _mapController.move(
      _tracking?.route?.latest.position ?? _viewModel.mapData.center,
      _initialZoom,
    );
  }

  void _centerOnNewData() {
    if (!mounted || !_mapReady) return;
    final position = _location?.position;
    if (position != null && !_centeredOnCitizen) {
      _centeredOnCitizen = true;
      _mapController.move(position, _initialZoom);
      return;
    }
    final route = _tracking?.route;
    if (!_centeredOnCitizen && route != null && route.id != _centeredRouteId) {
      _centeredRouteId = route.id;
      _recenter();
    }
  }

  Future<void> _locate(CitizenLocation location) async {
    if (location.position == null && !await locateCitizen(context, location)) {
      return;
    }
    final position = location.position;
    if (mounted && _mapReady && position != null) {
      _centeredOnCitizen = true;
      _mapController.move(position, _initialZoom);
    }
  }
}
