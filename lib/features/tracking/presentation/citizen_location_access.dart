import 'dart:async';

import 'package:flutter/widgets.dart';

import '../services/citizen_address.dart';
import '../services/citizen_location.dart';
import '../services/device_location.dart';

class CitizenLocationAccess extends StatefulWidget {
  const CitizenLocationAccess({
    super.key,
    required this.child,
    this.enabled = true,
    this.readPosition = readCitizenLocation,
    this.resolveAddress = resolveCitizenAddress,
  });

  final Widget child;
  final bool enabled;
  final ReadCitizenPosition readPosition;
  final ResolveCitizenAddress resolveAddress;

  static CitizenLocation? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_LocationScope>()?.notifier;

  @override
  State<CitizenLocationAccess> createState() => _CitizenLocationAccessState();
}

class _CitizenLocationAccessState extends State<CitizenLocationAccess> {
  late final CitizenLocation _location;
  late final AppLifecycleListener _lifecycle;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _location = CitizenLocation(
      read: widget.readPosition,
      resolveAddress: widget.resolveAddress,
    );
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    if (widget.enabled) _scheduleStart();
  }

  @override
  void didUpdateWidget(CitizenLocationAccess oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !oldWidget.enabled) _scheduleStart();
  }

  void _scheduleStart() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          widget.enabled &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _start();
      }
    });
  }

  void _start() {
    if (_started) return;
    _started = true;
    unawaited(_location.locate());
  }

  void _onResume() {
    if (!widget.enabled) return;
    if (_started) {
      unawaited(_location.locate(requestPermission: false));
    } else {
      _start();
    }
  }

  @override
  Widget build(BuildContext context) =>
      _LocationScope(notifier: _location, child: widget.child);

  @override
  void dispose() {
    _lifecycle.dispose();
    _location.dispose();
    super.dispose();
  }
}

class _LocationScope extends InheritedNotifier<CitizenLocation> {
  const _LocationScope({required super.notifier, required super.child});
}
