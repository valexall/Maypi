import 'package:flutter/material.dart';

import 'citizen_entry.dart';
import 'theme/app_theme.dart';

class MaypiApp extends StatelessWidget {
  const MaypiApp({super.key, this.entry = const CitizenEntry()});

  final Widget entry;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Maypi',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    home: entry,
  );
}
