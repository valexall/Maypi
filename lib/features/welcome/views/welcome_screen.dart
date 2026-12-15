import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../app/theme/app_theme.dart';

enum _WelcomeSlide {
  introduction(
    'maypi_escudo_abancay',
    'Tu ciudad limpia,\na tiempo',
    'Recojo puntual y reciclaje inteligente en\nAbancay',
  ),
  route(
    'welcome_route_green',
    'Sigue el recorrido',
    'Conoce en vivo la ubicación del\ncamión recolector.',
    illustrationWidth: 0.72,
  ),
  report(
    'welcome_report_green',
    'Reporta acumulaciones',
    'Informa puntos con acumulación\nde residuos para una rápida atención.',
    illustrationWidth: 0.64,
  );

  const _WelcomeSlide(
    this.asset,
    this.title,
    this.description, {
    this.illustrationWidth = 0.59,
  });

  final String asset;
  final String title;
  final String description;
  final double illustrationWidth;

  bool get isIntroduction => this == introduction;
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.onStart,
    this.crestKey,
    this.completing = false,
  });

  final VoidCallback onStart;
  final Key? crestKey;
  final bool completing;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  static const _background = Color(0xFFF8FBF8);
  static const _bottomBackground = AppColors.sage;
  final _controller = PageController();
  int _currentPage = 0;

  bool get _isLastPage => _currentPage == _WelcomeSlide.values.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _advance() {
    if (_controller.position.isScrollingNotifier.value) return;

    if (!_isLastPage) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOutCubic,
      );
      return;
    }

    widget.onStart();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: _bottomBackground,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    ),
    child: Scaffold(
      backgroundColor: _background,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, 0.58, 1],
            colors: [_background, AppColors.surface, _bottomBackground],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = math.min(constraints.maxWidth, 560.0);
              final height = constraints.maxHeight;
              final landscapeHeight = math.min(width * 0.37, height * 0.22);
              final footerGap = math.min(width * 0.073, height * 0.055);
              final buttonHeight = (width * 0.135).clamp(58.0, 76.0);
              final bottomSpace = (height * 0.045).clamp(24.0, 62.0);

              return Column(
                children: [
                  Expanded(
                    child: PageView(
                      controller: _controller,
                      onPageChanged: (page) => setState(() {
                        _currentPage = page;
                      }),
                      children: [
                        for (final slide in _WelcomeSlide.values)
                          _WelcomePage(
                            crestKey: slide.isIntroduction
                                ? widget.crestKey
                                : null,
                            slide: slide,
                            width: width,
                            height: height,
                          ),
                      ],
                    ),
                  ),
                  Image.asset(
                    'assets/images/welcome_landscape_green.png',
                    width: constraints.maxWidth,
                    height: landscapeHeight,
                    fit: BoxFit.fill,
                    alignment: Alignment.bottomCenter,
                    filterQuality: FilterQuality.high,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(height: 2),
                  _PageIndicator(
                    controller: _controller,
                    currentPage: _currentPage,
                  ),
                  SizedBox(height: footerGap),
                  SizedBox(
                    width: width * 0.86,
                    child: _StartButton(
                      label: _isLastPage ? 'Comenzar' : 'Continuar',
                      height: buttonHeight,
                      onPressed: widget.completing ? null : _advance,
                    ),
                  ),
                  SizedBox(height: bottomSpace),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage({
    required this.crestKey,
    required this.slide,
    required this.width,
    required this.height,
  });

  final Key? crestKey;
  final _WelcomeSlide slide;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final isIntroduction = slide.isIntroduction;
    final artworkWidth = math.min(
      width * slide.illustrationWidth,
      isIntroduction ? (height < 680 ? 226.0 : 310.0) : height * 0.51,
    );
    final artworkHeight = isIntroduction
        ? artworkWidth
        : math.min(width * 0.625, height * 0.41);
    final topSpace = isIntroduction
        ? (height * 0.064).clamp(28.0, 72.0)
        : math.max(height * 0.427 - artworkHeight, 24.0);

    return SingleChildScrollView(
      key: PageStorageKey(slide),
      primary: false,
      padding: EdgeInsets.fromLTRB(width * 0.045, topSpace, width * 0.045, 0),
      child: Center(
        child: _WelcomeCopy(
          crestKey: crestKey,
          slide: slide,
          width: width,
          artworkWidth: artworkWidth,
          artworkHeight: artworkHeight,
        ),
      ),
    );
  }
}

class _WelcomeCopy extends StatelessWidget {
  const _WelcomeCopy({
    required this.crestKey,
    required this.slide,
    required this.width,
    required this.artworkWidth,
    required this.artworkHeight,
  });

  final Key? crestKey;
  final _WelcomeSlide slide;
  final double width;
  final double artworkWidth;
  final double artworkHeight;

  @override
  Widget build(BuildContext context) {
    final isIntroduction = slide.isIntroduction;
    final textTheme = Theme.of(context).textTheme;
    final headline = textTheme.headlineMedium?.copyWith(
      color: AppColors.brandGreen,
      fontSize: isIntroduction
          ? (artworkWidth * 0.105).clamp(25.0, 31.0)
          : (width * 0.070).clamp(20.0, 39.0),
      fontWeight: FontWeight.w800,
      fontStyle: FontStyle.italic,
      height: 1.25,
      letterSpacing: -0.6,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/images/${slide.asset}.png',
          key: crestKey,
          width: artworkWidth,
          height: artworkHeight,
          alignment: Alignment.bottomCenter,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          semanticLabel: isIntroduction ? 'Maypi' : null,
          excludeFromSemantics: !isIntroduction,
        ),
        SizedBox(height: isIntroduction ? 14 : width * 0.025),
        Semantics(
          header: true,
          child: Text(
            slide.title,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(textStyle: headline),
          ),
        ),
        SizedBox(height: isIntroduction ? 10 : width * 0.033),
        Text(
          slide.description,
          textAlign: TextAlign.center,
          style: textTheme.bodyLarge?.copyWith(
            color: AppColors.muted,
            fontSize: isIntroduction ? 16 : (width * 0.042).clamp(14.0, 24.0),
            fontWeight: FontWeight.w500,
            height: isIntroduction ? 1.45 : 1.3,
            letterSpacing: -0.1,
          ),
        ),
      ],
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({required this.controller, required this.currentPage});

  final PageController controller;
  final int currentPage;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Página ${currentPage + 1} de ${_WelcomeSlide.values.length}',
    child: AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final position = controller.hasClients
            ? controller.page ?? currentPage.toDouble()
            : currentPage.toDouble();

        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 10,
          children: [
            for (final slide in _WelcomeSlide.values)
              _buildDot((1 - (position - slide.index).abs()).clamp(0.0, 1.0)),
          ],
        );
      },
    ),
  );

  Widget _buildDot(double progress) => Container(
    width: 11 + 23 * progress,
    height: 11,
    decoration: BoxDecoration(
      color: Color.lerp(AppColors.sage, AppColors.brandGreen, progress),
      borderRadius: BorderRadius.circular(20),
    ),
  );
}

class _StartButton extends StatelessWidget {
  const _StartButton({
    required this.label,
    required this.height,
    required this.onPressed,
  });

  final String label;
  final double height;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(height / 2),
      boxShadow: const [
        BoxShadow(
          color: Color(0x3D216348),
          blurRadius: 22,
          offset: Offset(0, 12),
        ),
      ],
    ),
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: Size(0, height),
        backgroundColor: AppColors.brandGreen,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.titleLarge?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 10,
        children: [
          Flexible(child: Text(label, textAlign: TextAlign.center)),
          const Icon(Icons.arrow_forward_rounded, size: 29),
        ],
      ),
    ),
  );
}
