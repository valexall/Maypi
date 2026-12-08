import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../tracking/services/device_location.dart';
import '../../tracking/services/operator_tracking.dart';
import '../../tracking/services/supabase_route_store.dart';

class OperatorScreen extends StatefulWidget {
  const OperatorScreen({super.key, required this.auth, required this.store});

  final GoTrueClient auth;
  final SupabaseRouteStore store;

  @override
  State<OperatorScreen> createState() => _OperatorScreenState();
}

class _OperatorScreenState extends State<OperatorScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  OperatorTracking? _tracking;
  String? _error;
  bool _checking = false;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    final user = widget.auth.currentUser;
    if (user != null) unawaited(_authenticate(existing: user));
  }

  Future<void> _authenticate({User? existing}) async {
    if (_checking) return;
    if (existing == null && _form.currentState?.validate() != true) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      if (existing != null && widget.auth.currentSession?.isExpired == true) {
        await widget.auth.refreshSession();
      }
      final user =
          existing ??
          (await widget.auth.signInWithPassword(
            email: _email.text.trim(),
            password: _password.text,
          )).user;
      if (!mounted) return;
      if (user == null || !await widget.store.isOperator()) {
        if (!mounted) return;
        _error = 'Esta cuenta no está habilitada para emitir recorridos.';
        try {
          await widget.auth
              .signOut(scope: SignOutScope.local)
              .timeout(const Duration(seconds: 5));
        } catch (_) {
          // The route controls remain unavailable after a failed sign-out.
        }
        return;
      }
      if (!mounted) return;
      _password.clear();
      final tracking = OperatorTracking(widget.store, user.id);
      _tracking = tracking;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && identical(_tracking, tracking)) {
          unawaited(tracking.prepareOnEntry());
        }
      });
    } on AuthException {
      _error = 'No se pudo ingresar. Revisa la cuenta y la conexión.';
    } catch (_) {
      _error = 'No se pudo verificar el acceso de operador.';
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _signOut() async {
    if (_signingOut || _tracking?.phase != OperatorPhase.idle) return;
    setState(() => _signingOut = true);
    try {
      await widget.auth
          .signOut(scope: SignOutScope.local)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo confirmar el cierre de sesión.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        if (widget.auth.currentSession == null) {
          _tracking?.dispose();
          _tracking = null;
        }
        setState(() => _signingOut = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tracking = _tracking;
    if (tracking == null) return _screen(context, _login());
    return ListenableBuilder(
      listenable: tracking,
      builder: (context, _) {
        final blockedMessage = switch (tracking.phase) {
          OperatorPhase.idle when _signingOut =>
            'Espera a que termine el cierre de sesión.',
          OperatorPhase.idle => null,
          OperatorPhase.closing =>
            'Espera a que se confirme el cierre del recorrido.',
          _ => 'Finaliza el recorrido antes de salir.',
        };
        return _screen(
          context,
          _OperatorControls(
            tracking: tracking,
            onSignOut: _signOut,
            signingOut: _signingOut,
            blockedMessage: blockedMessage,
          ),
          blockedMessage: blockedMessage,
        );
      },
    );
  }

  Widget _screen(BuildContext context, Widget body, {String? blockedMessage}) {
    final fromHome = ModalRoute.of(context)?.impliesAppBarDismissal == true;
    return PopScope<void>(
      canPop: blockedMessage == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && blockedMessage != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(blockedMessage)));
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Maypi · Modo conductor'),
          leading: fromHome
              ? IconButton(
                  tooltip: 'Volver a Inicio',
                  icon: const ExcludeSemantics(child: BackButtonIcon()),
                  onPressed: () => Navigator.of(context).maybePop(),
                )
              : null,
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: body,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _login() => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Ingresa con tu cuenta de conductor.'),
        const SizedBox(height: 16),
        TextFormField(
          controller: _email,
          enabled: !_checking,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(labelText: 'Correo electrónico'),
          validator: (value) => value == null || !value.contains('@')
              ? 'Ingresa un correo válido.'
              : null,
        ),
        TextFormField(
          controller: _password,
          enabled: !_checking,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          decoration: const InputDecoration(labelText: 'Contraseña'),
          validator: (value) =>
              value?.isNotEmpty == true ? null : 'Ingresa la contraseña.',
          onFieldSubmitted: (_) => _authenticate(),
        ),
        const SizedBox(height: 20),
        if (_error != null) Text(_error!),
        FilledButton(
          onPressed: _checking ? null : () => _authenticate(),
          child: Text(_checking ? 'Verificando…' : 'Ingresar'),
        ),
      ],
    ),
  );

  @override
  void dispose() {
    _tracking?.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }
}

class _OperatorControls extends StatelessWidget {
  const _OperatorControls({
    required this.tracking,
    required this.onSignOut,
    required this.signingOut,
    required this.blockedMessage,
  });

  final OperatorTracking tracking;
  final VoidCallback onSignOut;
  final bool signingOut;
  final String? blockedMessage;

  @override
  Widget build(BuildContext context) {
    final heading = switch (tracking.phase) {
      OperatorPhase.idle when tracking.remoteRoute != null =>
        'Hay un recorrido activo',
      OperatorPhase.idle when !tracking.routeLoaded => 'Consultando recorrido…',
      OperatorPhase.idle => 'Sin recorrido activo',
      OperatorPhase.locating => 'Esperando la primera posición GPS',
      OperatorPhase.sending => 'Recorrido en curso',
      OperatorPhase.closing => 'Cierre pendiente',
    };
    final locationIssue = tracking.locationIssue;
    final lastSent = tracking.lastSent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(
          Icons.local_shipping_outlined,
          size: 54,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Text(
          heading,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        Text(
          tracking.connected
              ? 'Conectado a Supabase'
              : 'Sin conexión con Supabase',
        ),
        if (lastSent != null)
          Text(
            'Última posición enviada a las ${TimeOfDay.fromDateTime(lastSent.toLocal()).format(context)}.',
          ),
        if (tracking.pendingPoints > 0)
          Text('Puntos pendientes: ${tracking.pendingPoints}'),
        if (tracking.droppedPoints > 0)
          Text(
            'Puntos descartados por falta de espacio: ${tracking.droppedPoints}',
          ),
        if (tracking.error != null) Text(tracking.error!),
        if (blockedMessage != null) Text(blockedMessage!),
        const SizedBox(height: 18),
        if (tracking.phase == OperatorPhase.idle)
          FilledButton(
            onPressed: tracking.canStart && !signingOut ? tracking.start : null,
            child: const Text('Iniciar recorrido'),
          ),
        if (tracking.phase == OperatorPhase.locating ||
            tracking.phase == OperatorPhase.sending)
          FilledButton(
            onPressed: tracking.finish,
            child: const Text('Finalizar recorrido'),
          ),
        if (tracking.canClosePrevious)
          OutlinedButton(
            onPressed: signingOut ? null : tracking.finish,
            child: const Text('Cerrar recorrido anterior'),
          ),
        if (tracking.canRetry)
          OutlinedButton(
            onPressed: tracking.retry,
            child: const Text('Reintentar sincronización'),
          ),
        if (locationIssue != null &&
            locationIssue.action != LocationAction.retry)
          OutlinedButton(
            onPressed: () => openLocationSettings(locationIssue.action),
            child: const Text('Abrir Ajustes'),
          ),
        if (tracking.phase == OperatorPhase.idle)
          TextButton(
            onPressed: signingOut ? null : onSignOut,
            child: const Text('Cerrar sesión'),
          ),
      ],
    );
  }
}
