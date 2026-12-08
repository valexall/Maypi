import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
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
                      label:
                          status == TrackingStatus.active &&
                              route?.source == RouteSource.gps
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

class SampleRoutePreview extends StatelessWidget {
  const SampleRoutePreview({
    required this.height,
    required this.onTap,
    super.key,
  });

  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Ruta activa de demostración. Abrir mapa ciudadano',
      child: Material(
        color: _mapSurface,
        shape: _mapShape,
        elevation: 2,
        shadowColor: const Color(0x28216348),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ExcludeSemantics(
            child: SizedBox(
              height: height,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final iconSize = (width * 0.098).clamp(30.0, 42.0);

                  return CustomPaint(
                    painter: const _RoutePainter(),
                    child: Stack(
                      children: [
                        Positioned(
                          left: width * 0.145 - iconSize / 2,
                          top: height * 0.71 - iconSize / 2,
                          child: _Marker(
                            color: AppColors.brandGreen,
                            size: iconSize,
                            icon: Icons.local_shipping_rounded,
                          ),
                        ),
                        Positioned(
                          left: width * 0.875 - iconSize / 2,
                          top: height * 0.23 - iconSize / 2,
                          child: _Marker(
                            color: AppColors.gpsMint,
                            size: iconSize,
                            icon: CupertinoIcons.house,
                            outlined: true,
                          ),
                        ),
                        Positioned(
                          bottom: 13,
                          right: 11,
                          child: _RouteBadge(
                            maxWidth: width * 0.62,
                            label: 'Ruta activa',
                            active: true,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Marker extends StatelessWidget {
  const _Marker({
    required this.color,
    required this.size,
    required this.icon,
    this.outlined = false,
  });

  final Color color;
  final double size;
  final IconData icon;
  final bool outlined;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: outlined ? Border.all(color: Colors.white, width: 2.5) : null,
      boxShadow: const [
        BoxShadow(
          color: Color(0x22061039),
          blurRadius: 8,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: Icon(icon, color: Colors.white, size: size * 0.55),
  );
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

class _RoutePainter extends CustomPainter {
  const _RoutePainter();

  @override
  void paint(Canvas canvas, Size size) {
    Offset point(double x, double y) => Offset(size.width * x, size.height * y);

    final street = Paint()
      ..color = const Color(0xFFFDFEFE)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = size.width * 0.007;

    for (var column = 0; column < 8; column++) {
      final x = 0.03 + column * 0.138;
      canvas.drawLine(point(x, 0), point(x, 1), street);
    }
    for (final y in [0.065, 0.34, 0.61, 0.89]) {
      canvas.drawLine(point(0, y), point(1, y), street);
    }
    final dot = Paint()..color = const Color(0xFFCDDFD6);
    for (var column = 0; column < 14; column++) {
      for (var row = 0; row < 7; row++) {
        canvas.drawCircle(
          point(0.03 + column * 0.069, 0.065 + row * 0.137),
          size.width * 0.003,
          dot,
        );
      }
    }

    street.strokeWidth = size.width * 0.022;
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height * 0.28)
        ..lineTo(size.width * 0.39, size.height * 0.35)
        ..lineTo(size.width * 0.64, size.height * 0.19)
        ..lineTo(size.width, size.height * 0.23),
      street,
    );
    canvas.drawLine(point(0.555, 0), point(0.55, 1), street);
    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.14, size.height)
        ..lineTo(size.width * 0.32, size.height * 0.72)
        ..quadraticBezierTo(
          size.width * 0.35,
          size.height * 0.70,
          size.width * 0.43,
          size.height * 0.72,
        )
        ..lineTo(size.width * 0.80, size.height * 0.84),
      street,
    );

    final route = Path()
      ..moveTo(size.width * 0.145, size.height * 0.77)
      ..cubicTo(
        size.width * 0.24,
        size.height * 0.80,
        size.width * 0.29,
        size.height * 0.72,
        size.width * 0.35,
        size.height * 0.70,
      )
      ..cubicTo(
        size.width * 0.44,
        size.height * 0.67,
        size.width * 0.50,
        size.height * 0.69,
        size.width * 0.55,
        size.height * 0.51,
      )
      ..cubicTo(
        size.width * 0.60,
        size.height * 0.33,
        size.width * 0.66,
        size.height * 0.31,
        size.width * 0.875,
        size.height * 0.24,
      );
    canvas.drawPath(
      route,
      Paint()
        ..color = AppColors.brandGreen
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = size.width * 0.016,
    );
  }

  @override
  bool shouldRepaint(_RoutePainter oldDelegate) => false;
}
