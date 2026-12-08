import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../tracking/services/citizen_tracking.dart';

class CitizenMapHeader extends StatelessWidget {
  const CitizenMapHeader({required this.onRecenter, super.key});

  final VoidCallback onRecenter;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.deepGreen,
              borderRadius: BorderRadius.circular(15),
            ),
            child: ModalRoute.canPopOf(context) ?? false
                ? const BackButton(
                    color: Colors.white,
                    style: ButtonStyle(
                      backgroundColor: WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                    ),
                  )
                : const Icon(Icons.route_rounded, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Maypi',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Abancay · vista ciudadana',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Centrar mapa en el recorrido',
            onPressed: onRecenter,
            icon: const Icon(Icons.my_location_rounded),
          ),
        ],
      ),
    ),
  );
}

class MapControls extends StatelessWidget {
  const MapControls({
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onRecenter,
    this.onLocate,
    super.key,
  });

  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onRecenter;
  final VoidCallback? onLocate;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Acercar mapa',
            onPressed: onZoomIn,
            icon: const Icon(Icons.add_rounded),
          ),
          IconButton(
            tooltip: 'Alejar mapa',
            onPressed: onZoomOut,
            icon: const Icon(Icons.remove_rounded),
          ),
          IconButton(
            tooltip: onLocate == null
                ? 'Centrar en Abancay'
                : 'Usar mi ubicación',
            onPressed: onLocate ?? onRecenter,
            icon: const Icon(Icons.near_me_rounded),
          ),
        ],
      ),
    ),
  );
}

class RouteSummaryCard extends StatelessWidget {
  const RouteSummaryCard({super.key, this.tracking});

  final CitizenTracking? tracking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = tracking?.status ?? TrackingStatus.active;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.gpsGreen.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.local_shipping_rounded,
                    color: AppColors.gpsGreen,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Camión recolector',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        tracking == null
                            ? 'Ubicación de demostración'
                            : status.label,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (tracking == null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.gpsGreen.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'En ruta',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.gpsGreen,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Divider(),
            ),
            Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: AppColors.brandGreen,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tracking?.detail ??
                        'Prototipo independiente · recorrido de muestra',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
            if (status == TrackingStatus.error ||
                status == TrackingStatus.offline)
              TextButton(
                onPressed: tracking?.connect,
                child: const Text('Reintentar'),
              ),
            const SizedBox(height: 12),
            const Row(
              children: [
                _LegendItem(color: AppColors.gpsGreen, label: 'Recorrido'),
                SizedBox(width: 18),
                _LegendItem(color: AppColors.citizenBlue, label: 'Ciudadano'),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '© OpenStreetMap contributors',
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.labelSmall),
    ],
  );
}

class TruckMarker extends StatelessWidget {
  const TruckMarker({super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: AppColors.gpsGreen,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26061039),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: const Icon(
          Icons.local_shipping_rounded,
          size: 20,
          color: Colors.white,
        ),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Camión',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.text,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ],
  );
}

class CitizenMarker extends StatelessWidget {
  const CitizenMarker({super.key});

  static const width = 156.0;
  static const height = 112.0;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Usted está aquí',
    excludeSemantics: true,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: AppColors.citizenBlue),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: SizedBox(
                  height: 20,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Usted está aquí',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: AppColors.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        // The blue circle remains centered on the geographic point.
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.citizenBlue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [
              BoxShadow(
                color: Color(0x26061039),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(
            Icons.person_rounded,
            color: Colors.white,
            size: 22,
          ),
        ),
      ],
    ),
  );
}
