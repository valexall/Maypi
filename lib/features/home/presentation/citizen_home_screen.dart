import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../app/theme/app_theme.dart';
import '../../map/views/citizen_map_screen.dart';
import '../../tracking/presentation/citizen_location_access.dart';
import '../../tracking/presentation/location_prompt.dart';
import '../../tracking/services/citizen_tracking.dart';
import 'widgets/sample_route_preview.dart';

class CitizenHomeScreen extends StatelessWidget {
  const CitizenHomeScreen({super.key, this.operatorBuilder});

  final WidgetBuilder? operatorBuilder;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    ),
    child: _HomeScaffold(operatorBuilder: operatorBuilder),
  );
}

class _HomeScaffold extends StatefulWidget {
  const _HomeScaffold({this.operatorBuilder});

  final WidgetBuilder? operatorBuilder;

  @override
  State<_HomeScaffold> createState() => _HomeScaffoldState();
}

class _HomeScaffoldState extends State<_HomeScaffold> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.surface,
    body: SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tracking = TrackingScope.of(context);
          final width = math.min(constraints.maxWidth, 500.0);
          final scale = width / 400;
          final status = tracking?.status;
          void openMap() => _openMap(context);

          return SingleChildScrollView(
            controller: _scrollController,
            padding: EdgeInsets.only(top: 13 * scale, bottom: 22 * scale),
            child: Center(
              child: SizedBox(
                width: width,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20 * scale),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _BrandHeader(
                        scale: scale,
                        operatorBuilder: widget.operatorBuilder,
                      ),
                      SizedBox(height: 12 * scale),
                      Semantics(
                        header: true,
                        child: Text(
                          'Hola 👋',
                          style: _type(25 * scale, weight: FontWeight.w700),
                        ),
                      ),
                      SizedBox(height: 6 * scale),
                      Row(
                        children: [
                          Expanded(child: _LocationHeader(scale: scale)),
                          if (tracking == null ||
                              status == TrackingStatus.active)
                            const _RouteStatus(),
                        ],
                      ),
                      if (tracking == null)
                        Text(
                          'Datos de demostración',
                          textAlign: TextAlign.right,
                          style: _type(10, color: AppColors.muted),
                        ),
                      if (status == TrackingStatus.error ||
                          status == TrackingStatus.offline)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: tracking?.connect,
                            child: const Text('Reintentar'),
                          ),
                        ),
                      SizedBox(height: 17 * scale),
                      _NextCollection(
                        scale: scale,
                        onTap: openMap,
                        tracking: tracking,
                      ),
                      SizedBox(height: 17 * scale),
                      if (tracking == null)
                        SampleRoutePreview(height: 180 * scale, onTap: openMap)
                      else
                        LiveRoutePreview(
                          height: 180 * scale,
                          route: tracking.route,
                          status: tracking.status,
                          onTap: openMap,
                        ),
                      SizedBox(height: 20 * scale),
                      _Shortcuts(scale: scale),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
    bottomNavigationBar: _HomeNavigation(
      onHome: () => _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      ),
    ),
  );
}

class _LocationHeader extends StatelessWidget {
  const _LocationHeader({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) {
    final location = CitizenLocationAccess.of(context);
    final address = location?.locating == true
        ? 'Buscando ubicación…'
        : location?.position == null
        ? 'Usar mi ubicación'
        : location?.address ??
              (location?.resolvingAddress == true
                  ? 'Buscando calle…'
                  : 'Calle no disponible');
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: location == null || location.locating
          ? null
          : () => locateCitizen(context, location),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 3, horizontal: 3 * scale),
        child: Row(
          children: [
            Icon(
              Icons.location_on_rounded,
              color: const Color(0xFFD93E6B),
              size: 18 * scale,
            ),
            SizedBox(width: 7 * scale),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          address,
                          style: _type(14.5 * scale, color: AppColors.muted),
                        ),
                      ),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 19 * scale,
                        color: AppColors.muted,
                      ),
                    ],
                  ),
                  if (address.startsWith('Cerca de '))
                    Text(
                      '© OpenStreetMap',
                      style: _type(9, color: AppColors.muted),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.scale, this.operatorBuilder});

  final double scale;
  final WidgetBuilder? operatorBuilder;

  void _openOperator(BuildContext context) {
    final builder = operatorBuilder;
    if (builder == null) {
      _showInformation(
        context,
        'Modo conductor',
        'El modo conductor requiere una versión de Maypi conectada a Supabase.',
      );
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: builder));
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Image.asset(
        'assets/images/maypi_escudo_abancay.png',
        width: 42 * scale,
        height: 42 * scale,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        excludeFromSemantics: true,
      ),
      SizedBox(width: 7 * scale),
      Expanded(
        child: Text(
          'Maypi',
          style: _type(
            26 * scale,
            color: AppColors.brandGreen,
            weight: FontWeight.w700,
          ),
        ),
      ),
      PopupMenuButton<void>(
        tooltip: 'Menú',
        icon: const Icon(Icons.more_vert),
        itemBuilder: (context) => [
          PopupMenuItem<void>(
            onTap: () => _openOperator(context),
            child: const Text('Modo conductor'),
          ),
        ],
      ),
      Material(
        color: Colors.white,
        shape: const CircleBorder(side: BorderSide(color: AppColors.border)),
        elevation: 1,
        shadowColor: const Color(0x20216348),
        child: IconButton(
          tooltip: 'Notificaciones',
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.text,
            fixedSize: Size.square(math.max(48, 41 * scale)),
            shape: const CircleBorder(),
          ),
          onPressed: () => _showInformation(
            context,
            'Notificaciones',
            'Todavía no hay notificaciones disponibles en el prototipo.',
          ),
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(CupertinoIcons.bell, size: 20 * scale),
              Positioned(
                top: -1,
                right: -2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.orange,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: SizedBox.square(dimension: 9 * scale),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class _RouteStatus extends StatelessWidget {
  const _RouteStatus();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.mint,
      border: Border.all(color: const Color(0xFFAAF0D7)),
      borderRadius: BorderRadius.circular(32),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.circle, size: 7, color: AppColors.gpsMint),
          const SizedBox(width: 6),
          Text(
            TrackingStatus.active.label,
            style: _type(
              12.5,
              color: AppColors.gpsGreen,
              weight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12 * scale,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final item in [
        _HomeItem.schedules,
        _HomeItem.points,
        _HomeItem.report,
      ])
        Expanded(
          child: Material(
            color: Colors.white,
            elevation: 2,
            shadowColor: const Color(0x28216348),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17 * scale),
              side: const BorderSide(color: AppColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _showItem(context, item),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: 104 * scale),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 13 * scale,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 50 * scale,
                        height: 50 * scale,
                        decoration: BoxDecoration(
                          color: item.tileColor,
                          borderRadius: BorderRadius.circular(17 * scale),
                        ),
                        child: Icon(
                          item.icon,
                          color: item.color,
                          size: 27 * scale,
                        ),
                      ),
                      SizedBox(height: 7 * scale),
                      Text(
                        item.label,
                        textAlign: TextAlign.center,
                        style: _type(14.5 * scale, weight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _NextCollection extends StatelessWidget {
  const _NextCollection({
    required this.scale,
    required this.onTap,
    required this.tracking,
  });

  final double scale;
  final VoidCallback onTap;
  final CitizenTracking? tracking;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(25 * scale);
    final isDemo = tracking == null;
    return Material(
      color: AppColors.deepGreen,
      borderRadius: radius,
      elevation: 5,
      shadowColor: const Color(0x33216348),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.brandGreen, AppColors.deepGreen],
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Positioned(
                right: -67 * scale,
                bottom: -80 * scale,
                child: Container(
                  width: 172 * scale,
                  height: 172 * scale,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0x0DFFFFFF),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(21 * scale),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        _CollectionIcon(scale: scale),
                        SizedBox(width: 14 * scale),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isDemo ? 'LLEGA EN' : 'SEGUIMIENTO DEL CAMIÓN',
                                style: _type(
                                  12.5 * scale,
                                  color: AppColors.sage,
                                ),
                              ),
                              if (isDemo)
                                Text.rich(
                                  TextSpan(
                                    text: '8',
                                    style: _type(
                                      33 * scale,
                                      color: Colors.white,
                                      weight: FontWeight.w700,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: ' min',
                                        style: TextStyle(fontSize: 18 * scale),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                Text(
                                  tracking!.status.label,
                                  style: _type(
                                    17 * scale,
                                    color: Colors.white,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        SizedBox(width: 6 * scale),
                        Container(
                          width: 41 * scale,
                          height: 41 * scale,
                          decoration: BoxDecoration(
                            color: const Color(0x26FFFFFF),
                            borderRadius: BorderRadius.circular(16 * scale),
                            border: Border.all(color: const Color(0x1FFFFFFF)),
                          ),
                          child: Icon(
                            CupertinoIcons.arrow_right,
                            color: Colors.white,
                            size: 23 * scale,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 22 * scale),
                    if (isDemo) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: ColoredBox(
                          color: const Color(0x3BFFFFFF),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: 0.65,
                              child: Container(
                                height: 8 * scale,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(99),
                                  gradient: const LinearGradient(
                                    colors: [
                                      AppColors.yellow,
                                      AppColors.orange,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 8 * scale),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              'En camino',
                              style: _type(11.5 * scale, color: AppColors.sage),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              'Cerca de tu cuadra',
                              textAlign: TextAlign.right,
                              style: _type(
                                11.5 * scale,
                                color: Colors.white,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          tracking!.detail,
                          style: _type(12 * scale, color: AppColors.sage),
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
}

class _CollectionIcon extends StatelessWidget {
  const _CollectionIcon({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) => Container(
    width: 50 * scale,
    height: 50 * scale,
    decoration: BoxDecoration(
      color: const Color(0x26FFFFFF),
      borderRadius: BorderRadius.circular(17 * scale),
      border: Border.all(color: const Color(0x1FFFFFFF)),
    ),
    child: Icon(
      Icons.local_shipping_outlined,
      size: 28 * scale,
      color: Colors.white,
    ),
  );
}

enum _HomeItem {
  home('Inicio', Icons.home_rounded),
  live('En vivo', Icons.route_outlined),
  schedules(
    'Horarios',
    Icons.calendar_today_outlined,
    color: AppColors.brandGreen,
    tileColor: AppColors.sage,
    detail:
        'Los horarios de recolección estarán disponibles en una futura etapa.',
  ),
  points(
    'Puntos',
    Icons.location_on_outlined,
    color: AppColors.gpsGreen,
    tileColor: AppColors.mint,
    detail: 'Aún no hay puntos de reciclaje registrados en el prototipo.',
  ),
  report(
    'Reportar',
    CupertinoIcons.exclamationmark_triangle,
    color: AppColors.orange,
    tileColor: AppColors.warmSurface,
    detail:
        'El envío de reportes de residuos estará disponible en una futura etapa.',
  );

  const _HomeItem(
    this.label,
    this.icon, {
    this.color = AppColors.muted,
    this.tileColor = Colors.white,
    this.detail = '',
  });

  final String label;
  final IconData icon;
  final Color color;
  final Color tileColor;
  final String detail;
}

class _HomeNavigation extends StatelessWidget {
  const _HomeNavigation({required this.onHome});

  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 4,
    shadowColor: const Color(0x1A216348),
    clipBehavior: Clip.antiAlias,
    child: SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
            child: Row(
              children: [
                for (final item in [
                  _HomeItem.home,
                  _HomeItem.live,
                  _HomeItem.schedules,
                  _HomeItem.report,
                ])
                  Expanded(
                    child: _HomeDestination(
                      item: item,
                      onTap: item == _HomeItem.home
                          ? onHome
                          : () => _showItem(context, item),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _HomeDestination extends StatelessWidget {
  const _HomeDestination({required this.item, required this.onTap});

  final _HomeItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final selected = item == _HomeItem.home;
    final color = selected ? AppColors.brandGreen : AppColors.muted;
    return Semantics(
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 34,
              decoration: BoxDecoration(
                color: selected ? AppColors.sage : Colors.transparent,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(item.icon, size: 23, color: color),
            ),
            Text(
              item.label,
              textAlign: TextAlign.center,
              style: _type(
                10.5,
                color: color,
                weight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

TextStyle _type(
  double size, {
  Color color = AppColors.text,
  FontWeight weight = FontWeight.w500,
}) => GoogleFonts.poppins(
  color: color,
  fontSize: size,
  fontWeight: weight,
  height: 1.2,
  letterSpacing: -0.2,
);

void _openMap(BuildContext context) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const CitizenMapScreen()));
}

void _showItem(BuildContext context, _HomeItem item) {
  if (item == _HomeItem.live) {
    _openMap(context);
  } else {
    _showInformation(context, item.label, item.detail);
  }
}

void _showInformation(BuildContext context, String title, String detail) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(detail),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'Entendido',
            style: TextStyle(color: AppColors.deepGreen),
          ),
        ),
      ],
    ),
  );
}
