import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/map/views/citizen_map_screen.dart';
import '../features/operator/presentation/operator_screen.dart';
import '../features/proximity/services/android_proximity_push.dart';
import '../features/proximity/services/proximity_alerts.dart';
import '../features/tracking/services/citizen_tracking.dart';
import '../features/tracking/services/supabase_route_store.dart';
import 'app.dart';
import 'citizen_entry.dart';

class TrackingBootstrap extends StatefulWidget {
  const TrackingBootstrap({super.key, required this.mode});

  final String mode;

  @override
  State<TrackingBootstrap> createState() => _TrackingBootstrapState();
}

class _TrackingBootstrapState extends State<TrackingBootstrap> {
  static const _url = String.fromEnvironment('MAYPI_SUPABASE_URL');
  static const _publishableKey = String.fromEnvironment(
    'MAYPI_SUPABASE_PUBLISHABLE_KEY',
  );

  CitizenTracking? _tracking;
  ProximityAlerts? _proximity;
  late final AppLifecycleListener _lifecycle;
  final _navigator = GlobalKey<NavigatorState>();
  bool _openingAlertMap = false;
  Widget? _entry;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _syncProximity);
    unawaited(_initialize());
  }

  Future<void> _syncProximity() async {
    try {
      await _proximity?.syncRegistration();
    } catch (_) {
      // Alerts report setup errors in their settings without blocking the map.
    }
  }

  void _openAlertMap() {
    if (!mounted || _openingAlertMap) return;
    _openingAlertMap = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final navigator = _navigator.currentState;
        if (!mounted || navigator == null) return;
        await navigator.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const CitizenMapScreen(focusTruck: true),
          ),
        );
      } finally {
        _openingAlertMap = false;
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _initialize() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.mode != 'operator' && widget.mode != 'citizen') {
        throw const FormatException('MAYPI_MODE debe ser citizen u operator.');
      }
      if (widget.mode == 'citizen' && _url.isEmpty && _publishableKey.isEmpty) {
        _entry = const CitizenEntry();
        return;
      }
      final url = Uri.tryParse(_url);
      if (url == null ||
          url.scheme != 'https' ||
          url.host.isEmpty ||
          !_publishableKey.startsWith('sb_publishable_')) {
        throw const FormatException(
          'Configura la URL HTTPS y la clave publicable de Supabase.',
        );
      }
      final app = await Supabase.initialize(
        url: _url,
        publishableKey: _publishableKey,
        authOptions: FlutterAuthClientOptions(
          localStorage: SharedPreferencesLocalStorage(
            persistSessionKey: 'maypi-${url.host}-${widget.mode}',
          ),
          detectSessionInUri: false,
        ),
      );
      final auth = app.client.auth;
      final store = SupabaseRouteStore(app.client);
      if (!mounted) return;
      if (widget.mode == 'operator') {
        _entry = OperatorScreen(auth: auth, store: store);
      } else {
        _entry = CitizenEntry(
          operatorBuilder: (_) => const _OperatorSession(
            url: _url,
            publishableKey: _publishableKey,
          ),
        );
        Future<void>? authenticating;
        Future<void> signInCitizen() => authenticating ??= (() async {
          final session = auth.currentSession;
          if (session == null) {
            await auth.signInAnonymously();
          } else if (session.isExpired) {
            await auth.refreshSession();
          }
        })().whenComplete(() => authenticating = null);
        _tracking = CitizenTracking(store, signInCitizen);
        _proximity = ProximityAlerts(
          SupabaseProximityZoneStore(app.client, signInCitizen),
          AndroidProximityPush(
            onOpenMap: _openAlertMap,
            onInstallationChanged: (installationId) async =>
                await _proximity?.refreshInstallation(installationId),
          ),
        );
        unawaited(_tracking!.connect());
        unawaited(_syncProximity());
      }
    } on FormatException catch (error) {
      _error = error.message;
    } catch (_) {
      _error =
          'No se pudo iniciar Supabase. Comprueba la configuración de desarrollo.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tracking = _tracking;
    final entry = _entry;
    if (entry != null) {
      Widget app = MaypiApp(entry: entry, navigatorKey: _navigator);
      if (_proximity case final proximity?) {
        app = ProximityScope(alerts: proximity, child: app);
      }
      return tracking == null
          ? app
          : TrackingScope(tracking: tracking, child: app);
    }
    return MaypiApp(
      entry: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _busy
                ? const CircularProgressIndicator()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error ?? 'No se pudo iniciar Maypi.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _initialize,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _proximity?.dispose();
    _tracking?.dispose();
    super.dispose();
  }
}

class _OperatorSession extends StatefulWidget {
  const _OperatorSession({required this.url, required this.publishableKey});

  final String url;
  final String publishableKey;

  @override
  State<_OperatorSession> createState() => _OperatorSessionState();
}

class _OperatorSessionState extends State<_OperatorSession> {
  // This route owns an in-memory session, separate from the citizen client.
  late final _client = SupabaseClient(widget.url, widget.publishableKey);
  late final _store = SupabaseRouteStore(_client);

  @override
  Widget build(BuildContext context) =>
      OperatorScreen(auth: _client.auth, store: _store);

  Future<void> _closeSession() async {
    try {
      if (_client.auth.currentSession != null) {
        await _client.auth
            .signOut(scope: SignOutScope.local)
            .timeout(const Duration(seconds: 5));
      }
    } catch (_) {
      // Local teardown also works when Supabase cannot be reached.
    } finally {
      await _client.dispose();
    }
  }

  @override
  void dispose() {
    unawaited(_closeSession());
    super.dispose();
  }
}
