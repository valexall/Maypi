import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/tracking_bootstrap.dart';
import 'features/tracking/presentation/citizen_location_access.dart';

void main() {
  const mode = String.fromEnvironment('MAYPI_MODE', defaultValue: 'demo');
  final app = mode == 'demo'
      ? const MaypiApp()
      : const TrackingBootstrap(mode: mode);
  runApp(mode == 'operator' ? app : CitizenLocationAccess(child: app));
}
