import 'package:flutter/material.dart';

import 'app/tracking_bootstrap.dart';

void main() {
  const mode = String.fromEnvironment('MAYPI_MODE', defaultValue: 'citizen');
  final binding = WidgetsFlutterBinding.ensureInitialized();
  runApp(
    TrackingBootstrap(
      mode: mode,
      firstFrame: binding.waitUntilFirstFrameRasterized,
    ),
  );
}
