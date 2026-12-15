import 'package:flutter/material.dart';

import 'citizen_entry.dart';
import 'theme/app_theme.dart';

class MaypiApp extends StatelessWidget {
  const MaypiApp({
    super.key,
    this.entry = const CitizenEntry(),
    this.navigatorKey,
  });

  final Widget entry;
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Maypi',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    navigatorKey: navigatorKey,
    home: entry,
  );
}
