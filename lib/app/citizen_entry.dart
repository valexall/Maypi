import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/home/presentation/citizen_home_screen.dart';
import '../features/welcome/views/welcome_screen.dart';

class CitizenEntry extends StatefulWidget {
  const CitizenEntry({
    super.key,
    this.operatorBuilder,
    this.preferences,
    this.onReady,
    this.crestKey,
  });

  final WidgetBuilder? operatorBuilder;
  final SharedPreferencesAsync? preferences;
  final VoidCallback? onReady;
  final Key? crestKey;

  @override
  State<CitizenEntry> createState() => _CitizenEntryState();
}

class _CitizenEntryState extends State<CitizenEntry> {
  static const _welcomeKey = 'maypi.welcome_completed';

  late final _preferences = widget.preferences ?? SharedPreferencesAsync();
  bool? _completed;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _readWelcome();
  }

  Future<void> _readWelcome() async {
    var completed = false;
    try {
      completed = await _preferences.getBool(_welcomeKey) ?? false;
    } catch (_) {
      // A preference read failure should still let the citizen enter Maypi.
    }
    if (!mounted) return;
    setState(() => _completed = completed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onReady?.call();
    });
  }

  Future<void> _finishWelcome() async {
    if (_saving) return;
    setState(() => _saving = true);

    var saved = false;
    try {
      await _preferences.setBool(_welcomeKey, true);
      saved = true;
    } catch (_) {
      // Keep Inicio available even if local preferences cannot be saved.
    }
    if (!mounted) return;
    setState(() => _completed = true);
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo guardar la bienvenida en este teléfono.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => switch (_completed) {
    true => CitizenHomeScreen(operatorBuilder: widget.operatorBuilder),
    false => WelcomeScreen(
      onStart: _finishWelcome,
      completing: _saving,
      crestKey: widget.crestKey,
    ),
    null => const Scaffold(body: Center(child: CircularProgressIndicator())),
  };
}
