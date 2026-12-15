import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

part 'valley.dart';

/// The app and the video exporter sample the same scene in seconds.
class LaunchScene extends CustomPainter {
  const LaunchScene({
    required this.seconds,
    required this.crest,
    this.pulse = 0,
    this.target,
    this.alignmentProgress = 0,
  });

  static const crestAsset = 'assets/images/maypi_escudo_abancay.png';
  static const introDuration = Duration(milliseconds: 2700);
  static const fadeDuration = Duration(milliseconds: 300);
  static final introSeconds = introDuration.inMilliseconds / 1000;
  static const nativeCanvas = 288.0;
  static const nativeHeight = 146.0;

  final double seconds;
  final double pulse;
  final ui.Image? crest;
  final Rect? target;
  final double alignmentProgress;

  double _beat(double start, double end, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((seconds - start) / (end - start)).clamp(0.0, 1.0));

  // Keep the entire ribbon inside Android's 192 dp circular safe area.
  // As the landscape rises, leave the lower half of the frame for the valley.
  Rect crestBounds(Size size, double aspectRatio) {
    final rise = _beat(0.08, 0.96, Curves.easeInOutCubic);
    final grow = _beat(0, 0.6, Curves.easeInOut);
    final height = ui.lerpDouble(
      nativeHeight,
      math.min(size.width * 0.76, size.height * 0.42),
      grow,
    )!;
    final base = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * (0.5 - 0.20 * rise)),
      width: height * aspectRatio,
      height: height,
    );
    final box = target;
    if (box == null) return base;
    final fitted = applyBoxFit(BoxFit.contain, Size(aspectRatio, 1), box.size);
    return Rect.lerp(
      base,
      Alignment.bottomCenter.inscribe(fitted.destination, box),
      alignmentProgress,
    )!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final light = _beat(0, 0.75, Curves.easeOutSine);
    final breath = math.pow(math.sin(math.pi * pulse), 2).toDouble();
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.30),
          radius: size.height / size.shortestSide * (0.77 + 0.06 * breath),
          colors: [
            Color.lerp(AppColors.brandGreen, const Color(0xFF65AE81), light)!,
            AppColors.brandGreen,
            Color.lerp(AppColors.brandGreen, const Color(0xFF103E35), light)!,
          ],
          stops: const [0, 0.57, 1],
        ).createShader(bounds),
    );
    if (seconds > 0.6) {
      _valley(
        canvas,
        size,
        _beat(0.6, 1.31),
        _beat(0.78, 1.4),
        _beat(1, 2, Curves.easeInOutSine),
      );
    }

    final image = crest;
    if (image == null) return;
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final dest = crestBounds(size, src.width / src.height);
    if (light > 0) {
      final blur = dest.height * 0.035;
      canvas.drawImageRect(
        image,
        src,
        dest.shift(Offset(0, blur * 0.72)),
        Paint()
          ..colorFilter = ColorFilter.mode(
            const Color(0xFF052F26).withValues(alpha: light * 0.38),
            BlendMode.srcIn,
          )
          ..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
      );
    }
    canvas.drawImageRect(
      image,
      src,
      dest,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(LaunchScene oldDelegate) =>
      seconds != oldDelegate.seconds ||
      pulse != oldDelegate.pulse ||
      crest != oldDelegate.crest ||
      target != oldDelegate.target ||
      alignmentProgress != oldDelegate.alignmentProgress;
}
