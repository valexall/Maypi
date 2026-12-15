import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../tracking/models/active_route.dart';
import '../../../tracking/services/citizen_tracking.dart';

const _mapSurface = Color(0xFFEDF3F0);
const _mapShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(24)),
  side: BorderSide(color: AppColors.border),
);

class LiveRoutePreview extends StatelessWidget {
  const LiveRoutePreview({
    required this.height,
    required this.route,
    required this.status,
    required this.onTap,
    super.key,
  });

  final double height;
  final ActiveRoute? route;
  final TrackingStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _mapSurface,
    shape: _mapShape,
    clipBehavior: Clip.antiAlias,
    elevation: 2,
    shadowColor: const Color(0x28216348),
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (route case final value?)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 45),
                child: CustomPaint(painter: _LiveRoutePainter(value)),
              )
            else
              const Center(child: Icon(Icons.map_outlined, size: 38)),
            Positioned(
              bottom: 11,
              left: 11,
              right: 11,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (route != null)
                    Expanded(
                      child: Text(
                        'Vista esquemática',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  Flexible(
                    child: _RouteBadge(
                      maxWidth: 200,
                      label: status == TrackingStatus.active
                          ? 'GPS Activo'
                          : status.label,
                      active: status == TrackingStatus.active,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _LiveRoutePainter extends CustomPainter {
  const _LiveRoutePainter(this.route);

  final ActiveRoute route;

  @override
  void paint(Canvas canvas, Size size) {
    final points = route.points.map((point) => point.position).toList();
    var west = points.first.longitude;
    var east = west;
    var south = points.first.latitude;
    var north = south;
    for (final point in points) {
      west = math.min(west, point.longitude);
      east = math.max(east, point.longitude);
      south = math.min(south, point.latitude);
      north = math.max(north, point.latitude);
    }
    final aspect = math.cos((north + south) * math.pi / 360).abs();
    final scale = math.min(
      size.width / math.max((east - west) * aspect, 0.00001),
      size.height / math.max(north - south, 0.00001),
    );
    final path = Path();
    Offset end = Offset.zero;
    for (final (index, point) in points.indexed) {
      end = Offset(
        size.width / 2 + (point.longitude - (east + west) / 2) * aspect * scale,
        size.height / 2 - (point.latitude - (north + south) / 2) * scale,
      );
      if (index == 0) {
        path.moveTo(end.dx, end.dy);
      } else {
        path.lineTo(end.dx, end.dy);
      }
    }
    final paint = Paint()
      ..color = AppColors.brandGreen
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
    canvas.drawCircle(end, 9, Paint()..color = Colors.white);
    canvas.drawCircle(end, 6, Paint()..color = AppColors.brandGreen);
  }

  @override
  bool shouldRepaint(_LiveRoutePainter oldDelegate) =>
      oldDelegate.route != route;
}

class _RouteBadge extends StatelessWidget {
  const _RouteBadge({
    required this.maxWidth,
    required this.label,
    required this.active,
  });

  final double maxWidth;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 3,
    shadowColor: const Color(0x22061039),
    shape: const StadiumBorder(),
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.circle,
              color: active ? AppColors.gpsMint : AppColors.muted,
              size: 8,
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppColors.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
