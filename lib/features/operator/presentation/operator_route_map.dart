import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/theme/app_theme.dart';
import '../../map/models/map_defaults.dart';
import '../../tracking/models/active_route.dart';

class OperatorRouteMap extends StatefulWidget {
  const OperatorRouteMap({
    super.key,
    required this.position,
    required this.route,
  });

  final LatLng? position;
  final ActiveRoute? route;

  @override
  State<OperatorRouteMap> createState() => _OperatorRouteMapState();
}

class _OperatorRouteMapState extends State<OperatorRouteMap> {
  final _controller = MapController();
  bool _ready = false;

  @override
  void didUpdateWidget(OperatorRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position == null && widget.position != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _centerOnDriver();
      });
    }
  }

  void _centerOnDriver() {
    final position = widget.position;
    if (_ready && position != null) {
      _controller.move(position, _controller.camera.zoom);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final position = widget.position;
    final route = widget.route?.points.map((point) => point.position).toList();
    return Stack(
      fit: StackFit.expand,
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: position ?? abancayMapCenter,
            initialZoom: 16,
            minZoom: 12,
            maxZoom: 19,
            onMapReady: () {
              _ready = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _centerOnDriver();
              });
            },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.irissoft.maypi',
            ),
            if (route != null && route.length > 1)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: route,
                    color: AppColors.brandGreen,
                    strokeWidth: 6,
                    borderColor: Colors.white,
                    borderStrokeWidth: 2,
                  ),
                ],
              ),
            if (position != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: position,
                    width: 50,
                    height: 50,
                    child: const _TruckMapMarker(),
                  ),
                ],
              ),
          ],
        ),
        Positioned(
          top: 8,
          left: 14,
          child: Material(
            color: Colors.white.withValues(alpha: 0.95),
            elevation: 1,
            shape: const StadiumBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Text(
                '© OpenStreetMap contributors',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: AppColors.deepGreen),
              ),
            ),
          ),
        ),
        if (position != null)
          Positioned(
            top: 8,
            right: 12,
            child: IconButton(
              tooltip: 'Centrar en mi ubicación',
              icon: const Icon(Icons.my_location_rounded),
              onPressed: _centerOnDriver,
            ),
          ),
      ],
    );
  }
}

class _TruckMapMarker extends StatelessWidget {
  const _TruckMapMarker();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Mi ubicación',
    child: Container(
      width: 50,
      height: 50,
      decoration: const BoxDecoration(
        color: Color(0x33216348),
        shape: BoxShape.circle,
      ),
      padding: const EdgeInsets.all(5),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.brandGreen,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
        ),
        child: const Icon(
          Icons.local_shipping_rounded,
          size: 20,
          color: Colors.white,
        ),
      ),
    ),
  );
}
