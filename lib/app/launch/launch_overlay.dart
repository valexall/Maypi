import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'launch_scene.dart';

/// Stays above the navigator until the destination can paint its first frame.
class LaunchOverlay extends StatefulWidget {
  const LaunchOverlay({
    super.key,
    required this.ready,
    required this.onFinished,
    this.firstFrame,
    this.welcomeCrest,
  });

  final bool ready;
  final VoidCallback onFinished;
  final Future<void>? firstFrame;
  final GlobalKey? welcomeCrest;

  @override
  State<LaunchOverlay> createState() => _LaunchOverlayState();
}

class _LaunchOverlayState extends State<LaunchOverlay>
    with TickerProviderStateMixin {
  late final _intro =
      AnimationController(vsync: this, duration: LaunchScene.introDuration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _updateExit();
        });
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final _exit =
      AnimationController(vsync: this, duration: LaunchScene.fadeDuration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) widget.onFinished();
        });
  bool _reduced = false;
  Rect? _target;
  ImageInfo? _crest;
  bool _deferred = false;
  final _stream = const AssetImage(
    LaunchScene.crestAsset,
  ).resolve(ImageConfiguration.empty);
  late final _listener = ImageStreamListener(
    (image, synchronous) {
      _crest?.dispose();
      _crest = image;
      if (!synchronous) setState(() {});
      _releaseFrame();
    },
    // A damaged image must not block startup or a notification indefinitely.
    onError: (Object error, StackTrace? stack) => _releaseFrame(),
  );

  void _releaseFrame() {
    if (!_deferred) return;
    _deferred = false;
    WidgetsBinding.instance.allowFirstFrame();
  }

  @override
  void initState() {
    super.initState();
    // Keep Android's crest visible while the shared welcome asset decodes.
    if (widget.firstFrame != null &&
        !WidgetsBinding.instance.firstFrameRasterized) {
      WidgetsBinding.instance.deferFirstFrame();
      _deferred = true;
    }
    _stream.addListener(_listener);
    // On slow cold starts Android still covers Flutter during the first draw.
    // Start the clock only once the engine has actually produced that frame.
    widget.firstFrame?.then((_) {
      if (mounted && !_reduced) _intro.forward();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) {
      _pulse.stop();
      _intro.value = 1;
      _updateExit();
    } else if (widget.firstFrame == null && _intro.isDismissed) {
      _intro.forward();
    }
  }

  @override
  void didUpdateWidget(LaunchOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ready != widget.ready) _updateExit();
  }

  void _updateExit() {
    if (!_intro.isCompleted || _exit.isAnimating || _exit.isCompleted) return;
    if (widget.ready) {
      _pulse.stop();
      // The welcome may be absent (returning citizen, operator or error).
      // In that case the whole scene simply fades into its destination.
      final box = widget.welcomeCrest?.currentContext?.findRenderObject();
      if (!_reduced && box is RenderBox && box.hasSize) {
        _target = box.localToGlobal(Offset.zero) & box.size;
      }
      _exit.forward();
    } else if (!_reduced && !_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarContrastEnforced: false,
    ),
    child: AbsorbPointer(
      child: Semantics(
        label: 'Maypi',
        textDirection: TextDirection.ltr,
        child: AnimatedBuilder(
          animation: Listenable.merge([_intro, _pulse, _exit]),
          builder: (context, _) {
            final fade = _target == null
                ? _exit.value
                : const Interval(
                    0.52,
                    1,
                    curve: Curves.easeInOut,
                  ).transform(_exit.value);
            return Opacity(
              opacity: 1 - fade,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: LaunchScene(
                    crest: _crest?.image,
                    seconds: _intro.value * LaunchScene.introSeconds,
                    pulse: _pulse.value,
                    target: _target,
                    alignmentProgress: const Interval(
                      0,
                      0.52,
                      curve: Curves.easeInOut,
                    ).transform(_exit.value),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );

  @override
  void dispose() {
    _stream.removeListener(_listener);
    _crest?.dispose();
    _releaseFrame();
    _intro.dispose();
    _pulse.dispose();
    _exit.dispose();
    super.dispose();
  }
}
