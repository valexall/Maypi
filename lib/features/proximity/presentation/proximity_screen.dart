import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/theme/app_theme.dart';
import '../../map/models/map_defaults.dart';
import '../../tracking/presentation/citizen_location_access.dart';
import '../../tracking/presentation/location_prompt.dart';
import '../services/proximity_alerts.dart';

class ProximityScreen extends StatefulWidget {
  const ProximityScreen({super.key, required this.alerts});

  final ProximityAlerts? alerts;

  @override
  State<ProximityScreen> createState() => _ProximityScreenState();
}

class _ProximityScreenState extends State<ProximityScreen> {
  final _map = MapController();
  late final AppLifecycleListener _lifecycle;
  ProximitySettings? _settings;
  LatLng? _center;
  int _radius = ProximityZone.defaultRadius;
  bool _busy = false;
  bool _ready = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => _load(keepDraft: true));
    unawaited(_load());
  }

  Future<void> _load({bool keepDraft = false}) => _run(() async {
    final settings = await widget.alerts?.read();
    if (!mounted) return;
    if (!keepDraft || _settings == null) {
      _center = settings?.zone?.center;
      _radius = settings?.zone?.radius ?? ProximityZone.defaultRadius;
      if (_center case final center? when _ready) {
        _map.move(center, _map.camera.zoom);
      }
    }
    _settings = settings;
  });

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on ProximityIssue catch (issue) {
      _message = issue.message;
    } catch (_) {
      _message = 'No se pudieron sincronizar los avisos. Inténtalo nuevamente.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final alerts = widget.alerts;
    final center = _center;
    if (alerts == null || center == null) return;
    final zone = ProximityZone(center, _radius, registered: true);
    await _run(() async {
      final enabled = await alerts.activate(zone);
      _settings = enabled
          ? (available: true, allowed: true, zone: zone)
          : (available: true, allowed: false, zone: _settings?.zone);
      if (!enabled) {
        _message = 'Habilita las notificaciones de Maypi en Ajustes.';
      }
    });
  }

  Future<void> _disable() async {
    final alerts = widget.alerts;
    final settings = _settings;
    if (alerts == null || settings == null) return;
    await _run(() async {
      await alerts.disable();
      _settings = (
        available: settings.available,
        allowed: settings.allowed,
        zone: null,
      );
    });
  }

  Future<void> _useMyLocation() async {
    final location = CitizenLocationAccess.of(context);
    if (location == null ||
        !await locateCitizen(context, location) ||
        !mounted) {
      return;
    }
    if (location.position case final center?) {
      setState(() => _center = center);
      if (_ready) _map.move(center, _map.camera.zoom);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final center = _center;
    final active =
        settings?.allowed == true && settings?.zone?.registered == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Avisos de proximidad')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (widget.alerts == null)
              const Text(
                'Los avisos requieren una versión de Maypi conectada a Supabase.',
              )
            else if (settings?.available == false)
              const Text(
                'Esta versión de Maypi no tiene notificaciones push configuradas para este teléfono.',
              )
            else if (settings != null) ...[
              Text(
                active ? 'Avisos activados' : 'Avisos desactivados',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              const Text(
                'Marca el lugar donde quieres recibir el aviso. El círculo indica a qué distancia del punto debe llegar el camión.',
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 280,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: FlutterMap(
                        mapController: _map,
                        options: MapOptions(
                          initialCenter: center ?? abancayMapCenter,
                          initialZoom: 15,
                          minZoom: 12,
                          maxZoom: 19,
                          onMapReady: () => _ready = true,
                          onTap: (_, point) {
                            if (!_busy) setState(() => _center = point);
                          },
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.irissoft.maypi',
                          ),
                          if (center != null) ...[
                            CircleLayer(
                              circles: [
                                CircleMarker(
                                  point: center,
                                  radius: _radius.toDouble(),
                                  useRadiusInMeter: true,
                                  color: AppColors.brandGreen.withValues(
                                    alpha: 0.18,
                                  ),
                                  borderColor: AppColors.brandGreen,
                                  borderStrokeWidth: 2,
                                ),
                              ],
                            ),
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: center,
                                  child: const Icon(
                                    Icons.location_on,
                                    color: AppColors.deepGreen,
                                    semanticLabel: 'Punto de aviso',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Positioned(
                      left: 8,
                      bottom: 8,
                      child: ColoredBox(
                        color: AppColors.surface,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          child: Text(
                            '© OpenStreetMap contributors',
                            style: TextStyle(fontSize: 10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (CitizenLocationAccess.of(context) != null)
                TextButton.icon(
                  onPressed: _busy ? null : _useMyLocation,
                  icon: const Icon(Icons.my_location_rounded),
                  label: const Text('Usar mi ubicación actual'),
                ),
              const SizedBox(height: 8),
              Text(
                'Radio de aviso',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final radius in ProximityZone.radii)
                    ChoiceChip(
                      label: Text('$radius m'),
                      selected: _radius == radius,
                      onSelected: _busy
                          ? null
                          : (_) => setState(() => _radius = radius),
                    ),
                ],
              ),
              if (settings.zone != null && !settings.allowed)
                TextButton(
                  onPressed: Geolocator.openAppSettings,
                  child: const Text('Abrir Ajustes de Maypi'),
                ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: _busy || center == null ? null : _save,
                child: Text(active ? 'Guardar cambios' : 'Activar avisos'),
              ),
              if (settings.zone != null)
                TextButton(
                  onPressed: _busy ? null : _disable,
                  child: const Text('Desactivar avisos'),
                ),
            ],
            if (_message case final message?) ...[
              const SizedBox(height: 8),
              Semantics(liveRegion: true, child: Text(message)),
              if (settings == null && widget.alerts != null)
                TextButton(
                  onPressed: _busy ? null : _load,
                  child: const Text('Reintentar'),
                ),
              if (settings != null &&
                  !settings.allowed &&
                  settings.zone == null)
                TextButton(
                  onPressed: Geolocator.openAppSettings,
                  child: const Text('Abrir Ajustes de Maypi'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
