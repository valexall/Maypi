import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maypi/app/launch/launch_overlay.dart';
import 'package:maypi/app/launch/launch_scene.dart';
import 'package:maypi/app/tracking_bootstrap.dart';
import 'package:maypi/features/tracking/presentation/citizen_location_access.dart';
import 'package:maypi/features/welcome/views/welcome_screen.dart';

void main() {
  test('crest fits the Android mask and clears the valley at rest', () {
    const start = LaunchScene(seconds: 0, crest: null);
    const end = LaunchScene(seconds: 2, crest: null);
    const nativeSize = Size.square(LaunchScene.nativeCanvas);
    const ratio = 1150 / 1367;
    final native = start.crestBounds(nativeSize, ratio);
    expect(native.center, nativeSize.center(Offset.zero));
    expect(
      (native.bottomRight - native.center).distance,
      lessThanOrEqualTo(96),
    );
    for (final size in const [
      Size(320, 568),
      Size(412, 915),
      Size(800, 1280),
      Size(915, 412),
    ]) {
      final crest = end.crestBounds(size, ratio);
      expect(crest.width / crest.height, closeTo(ratio, 0.001));
      expect(crest.top, greaterThan(0));
      expect(crest.left, greaterThan(0));
      expect(crest.bottom, lessThan(size.height * 0.52));
      expect(
        LaunchScene(seconds: 2.7, crest: null).crestBounds(size, ratio),
        crest,
      );
    }
  });

  testWidgets('native startup time does not consume the animation', (
    tester,
  ) async {
    final frame = Completer<void>();
    var exits = 0;
    await tester.pumpWidget(
      LaunchOverlay(
        ready: true,
        firstFrame: frame.future,
        onFinished: () => exits++,
      ),
    );
    await tester.pump(const Duration(seconds: 5));
    LaunchScene scene() =>
        tester.widget<CustomPaint>(find.byType(CustomPaint)).painter!
            as LaunchScene;
    expect(scene().seconds, 0);
    frame.complete();
    // Resolve the future, then establish the first vsync for its ticker.
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(scene().seconds, closeTo(0.6, 0.001));
    expect(exits, 0);
    await tester.pumpAndSettle();
    expect(exits, 1);
  });

  testWidgets('launch covers the welcome and delays GPS until the fade ends', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const TrackingBootstrap(mode: 'citizen'));
    await tester.pump();
    expect(find.byType(LaunchOverlay), findsOneWidget);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    bool gpsEnabled() => tester
        .widget<CitizenLocationAccess>(find.byType(CitizenLocationAccess))
        .enabled;
    expect(gpsEnabled(), isFalse);
    await tester.pump(const Duration(milliseconds: 2000));
    expect(gpsEnabled(), isFalse);
    expect(find.byType(LaunchOverlay), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 716));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(gpsEnabled(), isFalse);
    final target = tester.getRect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image == const AssetImage(LaunchScene.crestAsset),
      ),
    );
    final painter =
        tester
                .widget<CustomPaint>(
                  find.byWidgetPredicate(
                    (widget) =>
                        widget is CustomPaint && widget.painter is LaunchScene,
                  ),
                )
                .painter!
            as LaunchScene;
    expect(painter.target, target);
    expect(painter.alignmentProgress, inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 216));
    expect(find.byType(LaunchOverlay), findsNothing);
    expect(gpsEnabled(), isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byType(LaunchOverlay), findsNothing);
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('slow startup holds the final composition until ready', (
    tester,
  ) async {
    var exits = 0;
    Widget intro(bool ready) =>
        LaunchOverlay(ready: ready, onFinished: () => exits++);
    await tester.pumpWidget(intro(false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2716));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final painter =
        tester.widget<CustomPaint>(find.byType(CustomPaint)).painter!
            as LaunchScene;
    expect(painter.seconds, 2.7);
    expect(painter.pulse, greaterThan(0));
    expect(exits, 0);
    await tester.pumpWidget(intro(true));
    await tester.pumpAndSettle();
    expect(exits, 1);
  });

  testWidgets('reduced motion skips the journey and loading pulse', (
    tester,
  ) async {
    var exits = 0;
    Widget intro(bool ready) => MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: LaunchOverlay(ready: ready, onFinished: () => exits++),
    );
    await tester.pumpWidget(intro(false));
    await tester.pumpAndSettle();
    final painter =
        tester.widget<CustomPaint>(find.byType(CustomPaint)).painter!
            as LaunchScene;
    expect(painter.seconds, 2.7);
    expect(painter.pulse, 0);
    expect(exits, 0);
    await tester.pumpWidget(intro(true));
    await tester.pumpAndSettle();
    expect(exits, 1);
  });

  testWidgets('a configuration error remains actionable after startup', (
    tester,
  ) async {
    await tester.pumpWidget(const TrackingBootstrap(mode: 'invalid'));
    await tester.pumpAndSettle();
    expect(find.byType(LaunchOverlay), findsNothing);
    expect(find.text('Reintentar'), findsOneWidget);
  });
}
