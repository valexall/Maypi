// Run from the repository root with flutter test tool/export_launch.dart.
// Set FFMPEG to the executable path if it isn't on PATH.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maypi/app/launch/launch_scene.dart';

// Package the original artwork in a transparent 288 dp Android splash canvas.
// Its content bounds come from the same first frame the Flutter engine paints.
Future<void> _exportAndroidCrest(ui.Image crest) async {
  const size = ui.Size.square(LaunchScene.nativeCanvas);
  const density = 4;
  final pixels = (size.width * density).round();
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(density.toDouble());
  final scene = LaunchScene(seconds: 0, crest: crest);
  canvas.drawImageRect(
    crest,
    ui.Rect.fromLTWH(0, 0, crest.width.toDouble(), crest.height.toDouble()),
    scene.crestBounds(size, crest.width / crest.height),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  final icon = await picture.toImage(pixels, pixels);
  picture.dispose();
  final bytes = await icon.toByteData(format: ui.ImageByteFormat.png);
  icon.dispose();
  final output = File(
    'android/app/src/main/res/drawable-xxxhdpi/maypi_crest.png',
  );
  await output.parent.create(recursive: true);
  await output.writeAsBytes(bytes!.buffer.asUint8List());
}

void main() {
  testWidgets(
    'Render the standalone Maypi intro',
    (tester) async {
      await tester.runAsync(() async {
        final asset = await rootBundle.load(LaunchScene.crestAsset);
        final codec = await ui.instantiateImageCodec(
          asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
        );
        final crest = (await codec.getNextFrame()).image;
        codec.dispose();
        addTearDown(crest.dispose);
        await _exportAndroidCrest(crest);
        const size = ui.Size(360, 640);
        const fps = 60;
        final duration = LaunchScene.introDuration + LaunchScene.fadeDuration;
        final frames = (duration.inMilliseconds * fps / 1000).round();
        final ffmpeg =
            await Process.start(Platform.environment['FFMPEG'] ?? 'ffmpeg', [
              '-hide_banner',
              '-loglevel',
              'error',
              '-y',
              '-f',
              'rawvideo',
              '-pixel_format',
              'rgba',
              '-video_size',
              '1080x1920',
              '-framerate',
              fps.toString(),
              '-i',
              'pipe:0',
              '-an',
              '-c:v',
              'libx264',
              '-pix_fmt',
              'yuv420p',
              '-crf',
              '16',
              '-movflags',
              '+faststart',
              'Maypi-intro.mp4',
            ]);
        final errors = ffmpeg.stderr
            .transform(const SystemEncoding().decoder)
            .join();
        try {
          for (var frame = 0; frame < frames; frame++) {
            final recorder = ui.PictureRecorder();
            final canvas = ui.Canvas(recorder)..scale(3);
            // Keep the logo at the end instead of blending in a user-specific screen.
            LaunchScene(seconds: frame / fps, crest: crest).paint(canvas, size);
            final picture = recorder.endRecording();
            final image = await picture.toImage(1080, 1920);
            picture.dispose();
            final bytes = await image.toByteData();
            image.dispose();
            ffmpeg.stdin.add(bytes!.buffer.asUint8List());
            await ffmpeg.stdin.flush();
          }
        } finally {
          await ffmpeg.stdin.close();
          final result = await ffmpeg.exitCode;
          expect(result, 0, reason: await errors);
        }
      });
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
