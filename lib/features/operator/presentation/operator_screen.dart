import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../tracking/services/device_location.dart';
import '../../tracking/services/operator_tracking.dart';
import '../../tracking/services/route_store.dart';
import '../../tracking/services/supabase_route_store.dart';
import 'operator_route_map.dart';

const _softGreen = Color(0xFFE8F2E7);
const _secondaryText = Color(0xFF4D6F60);

ButtonStyle _primaryButton(BuildContext context) => FilledButton.styleFrom(
  backgroundColor: AppColors.brandGreen,
  disabledBackgroundColor: const Color(0xFFA5BFB2),
  disabledForegroundColor: Colors.white,
  minimumSize: const Size(0, 54),
  shape: const StadiumBorder(),
  textStyle: Theme.of(
    context,
  ).textTheme.labelLarge?.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
);

class OperatorScreen extends StatefulWidget {
  const OperatorScreen({
    super.key,
    required this.auth,
    required this.store,
    this.previewEnabled = true,
    this.createTracking = OperatorTracking.new,
  });

  final GoTrueClient auth;
  final SupabaseRouteStore store;
  final bool previewEnabled;
  final OperatorTracking Function(RoutePublisher store, String uid)
  createTracking;

  @override
  State<OperatorScreen> createState() => _OperatorScreenState();
}

class _OperatorScreenState extends State<OperatorScreen> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  late final AppLifecycleListener _lifecycle;
  OperatorTracking? _tracking;
  String? _error;
  bool _previewOpened = false;
  bool _checking = false;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: _showPreview,
      onHide: _hidePreview,
      onPause: _hidePreview,
    );
    final user = widget.auth.currentUser;
    if (user != null) unawaited(_authenticate(existing: user));
  }

  @override
  void didUpdateWidget(OperatorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.previewEnabled && widget.previewEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          _showPreview();
        }
      });
    }
  }

  void _showPreview() {
    final tracking = _tracking;
    if (!widget.previewEnabled || tracking == null || _signingOut) return;
    tracking.setPreviewVisible(true, requestPermission: !_previewOpened);
    _previewOpened = true;
  }

  void _hidePreview() => _tracking?.setPreviewVisible(false);

  Future<void> _authenticate({User? existing}) async {
    if (_checking) return;
    if (existing == null && _form.currentState?.validate() != true) return;
    final username = _username.text.trim();
    final auth = widget.auth;
    final store = widget.store;
    if (existing == null) FocusScope.of(context).unfocus();
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      if (existing != null && auth.currentSession?.isExpired == true) {
        await auth.refreshSession();
      }
      final user =
          existing ??
          (await auth.signInWithPassword(
            email: username,
            password: _password.text,
          )).user;
      if (!mounted) return;
      if (user == null || !await store.isOperator()) {
        if (!mounted) return;
        _error = 'Esta cuenta no está habilitada para emitir recorridos.';
        try {
          await auth
              .signOut(scope: SignOutScope.local)
              .timeout(const Duration(seconds: 5));
        } catch (_) {
          // The route controls remain unavailable after a failed sign-out.
        }
        return;
      }
      if (!mounted) return;
      _password.clear();
      final tracking = widget.createTracking(store, user.id);
      _tracking = tracking;
      _previewOpened = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            identical(_tracking, tracking) &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          _showPreview();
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
    final auth = widget.auth;
    if (_signingOut || _tracking?.phase != OperatorPhase.idle) return;
    setState(() => _signingOut = true);
    try {
      await auth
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
        if (auth.currentSession == null) {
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
          _OperatorDashboard(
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
          centerTitle: true,
          toolbarHeight: 76,
          leadingWidth: 68,
          titleTextStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: const Color(0xFF1C3228),
            fontWeight: FontWeight.w700,
          ),
          title: const Text('Maypi · Modo conductor'),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(),
          ),
          leading: fromHome
              ? Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Volver a Inicio',
                    style: IconButton.styleFrom(
                      backgroundColor: _softGreen,
                      foregroundColor: AppColors.brandGreen,
                      shape: const CircleBorder(),
                    ),
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                )
              : null,
        ),
        body: body,
      ),
    );
  }

  Widget _login() => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: _OperatorCard(
            padding: const EdgeInsets.all(25),
            child: AutofillGroup(
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: _TruckTile(size: 51)),
                    const SizedBox(height: 13),
                    Text(
                      'Acceso del conductor',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 23),
                    _LoginField(
                      label: 'Correo electrónico',
                      hint: 'Ingresa tu correo',
                      controller: _username,
                      enabled: !_checking,
                      validator: (value) {
                        final username = value?.trim() ?? '';
                        return username.contains('@')
                            ? null
                            : 'Ingresa un correo válido.';
                      },
                    ),
                    const SizedBox(height: 15),
                    _LoginField(
                      label: 'Contraseña',
                      hint: 'Ingresa tu contraseña',
                      controller: _password,
                      enabled: !_checking,
                      obscureText: true,
                      validator: (value) => value?.isNotEmpty == true
                          ? null
                          : 'Ingresa la contraseña.',
                      onSubmitted: (_) => _authenticate(),
                    ),
                    if (_error case final error?) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          error,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      style: _primaryButton(context),
                      onPressed: _checking ? null : () => _authenticate(),
                      child: Text(
                        _checking ? 'Verificando…' : 'Ingresar al recorrido',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  void dispose() {
    _lifecycle.dispose();
    _tracking?.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }
}

class _LoginField extends StatelessWidget {
  const _LoginField({
    required this.label,
    required this.hint,
    required this.controller,
    required this.enabled,
    required this.validator,
    this.obscureText = false,
    this.onSubmitted,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final bool enabled;
  final FormFieldValidator<String> validator;
  final bool obscureText;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    const border = OutlineInputBorder(
      borderSide: BorderSide(color: AppColors.border),
      borderRadius: BorderRadius.all(Radius.circular(17)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 7),
        Semantics(
          label: label,
          child: TextFormField(
            controller: controller,
            enabled: enabled,
            obscureText: obscureText,
            keyboardType: obscureText ? null : TextInputType.emailAddress,
            textInputAction: obscureText
                ? TextInputAction.done
                : TextInputAction.next,
            autofillHints: [
              obscureText ? AutofillHints.password : AutofillHints.username,
            ],
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(color: _secondaryText),
              filled: true,
              fillColor: AppColors.surface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 15,
                vertical: 11,
              ),
              border: border,
              enabledBorder: border,
              focusedBorder: border.copyWith(
                borderSide: const BorderSide(color: AppColors.brandGreen),
              ),
            ),
            validator: validator,
            onFieldSubmitted: onSubmitted,
          ),
        ),
      ],
    );
  }
}

class _OperatorDashboard extends StatelessWidget {
  const _OperatorDashboard({
    required this.onSignOut,
    required this.tracking,
    this.signingOut = false,
    this.blockedMessage,
  });

  final OperatorTracking tracking;
  final VoidCallback onSignOut;
  final bool signingOut;
  final String? blockedMessage;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Stack(
      fit: StackFit.expand,
      children: [
        OperatorRouteMap(
          position: tracking.localPosition?.position,
          route: tracking.publishedRoute,
        ),
        SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(12, 8, 12, 18),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 480,
                maxHeight: constraints.maxHeight * 0.88,
              ),
              child: SingleChildScrollView(
                child: _OperatorCard(
                  padding: const EdgeInsets.all(21),
                  child: _OperatorControls(
                    tracking: tracking,
                    onSignOut: onSignOut,
                    signingOut: signingOut,
                    blockedMessage: blockedMessage,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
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
    final tracking = this.tracking;
    final phase = tracking.phase;
    final heading = switch (phase) {
      OperatorPhase.idle when tracking.routeReadFailed =>
        'Recorrido no disponible',
      OperatorPhase.idle when tracking.remoteRoute != null =>
        'Hay un recorrido activo',
      OperatorPhase.idle when !tracking.routeLoaded => 'Consultando recorrido…',
      OperatorPhase.idle => 'Sin recorrido activo',
      OperatorPhase.locating => 'Esperando la primera posición GPS',
      OperatorPhase.sending => 'Recorrido en curso',
      OperatorPhase.closing => 'Cierre pendiente',
    };
    final locationIssue = tracking.previewIssue ?? tracking.locationIssue;
    final lastSent = tracking.lastSent;
    final error = tracking.error;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const _TruckTile(size: 47),
            const SizedBox(width: 13),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      heading,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (error != null)
                      Text(
                        error,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: _secondaryText,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        Align(
          alignment: Alignment.centerLeft,
          child: DecoratedBox(
            decoration: const ShapeDecoration(
              color: _softGreen,
              shape: StadiumBorder(),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.circle,
                    color: AppColors.brandGreen,
                    size: 6,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      tracking.connected
                          ? 'Conectado a Supabase'
                          : 'Sin conexión con Supabase',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppColors.brandGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (lastSent != null)
          Text(
            'Última posición enviada a las ${TimeOfDay.fromDateTime(lastSent.toLocal()).format(context)}.',
          ),
        if (phase == OperatorPhase.idle && tracking.localPosition == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                tracking.previewIssue?.message ?? 'Buscando tu posición GPS…',
              ),
            ),
          ),
        if (tracking.pendingPoints > 0)
          Text('Puntos pendientes: ${tracking.pendingPoints}'),
        if (tracking.droppedPoints > 0)
          Text(
            'Puntos descartados por falta de espacio: ${tracking.droppedPoints}',
          ),
        if (blockedMessage != null) Text(blockedMessage!),
        const SizedBox(height: 16),
        if (phase == OperatorPhase.idle)
          FilledButton(
            style: _primaryButton(context),
            onPressed: tracking.canStart && !signingOut ? tracking.start : null,
            child: const Text('Iniciar recorrido'),
          ),
        if (phase == OperatorPhase.locating || phase == OperatorPhase.sending)
          FilledButton(
            style: _primaryButton(context),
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
        if (phase == OperatorPhase.idle && locationIssue != null)
          OutlinedButton(
            onPressed: signingOut
                ? null
                : locationIssue.action == LocationAction.retry
                ? tracking.refreshPreview
                : () => openLocationSettings(locationIssue.action),
            child: Text(
              locationIssue.action == LocationAction.retry
                  ? 'Reintentar ubicación'
                  : 'Abrir Ajustes',
            ),
          ),
        if (phase == OperatorPhase.idle) ...[
          const SizedBox(height: 7),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: AppColors.brandGreen,
              minimumSize: const Size.fromHeight(51),
              shape: const StadiumBorder(),
              textStyle: theme.textTheme.labelLarge?.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: signingOut ? null : onSignOut,
            child: const Text('Cerrar sesión'),
          ),
        ],
      ],
    );
  }
}

class _TruckTile extends StatelessWidget {
  const _TruckTile({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: AppColors.sage,
      borderRadius: BorderRadius.circular(17),
    ),
    child: const Icon(
      Icons.local_shipping_outlined,
      color: AppColors.brandGreen,
      size: 24,
    ),
  );
}

class _OperatorCard extends StatelessWidget {
  const _OperatorCard({required this.padding, required this.child});

  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(25),
      side: const BorderSide(color: AppColors.border),
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14216348),
            blurRadius: 28,
            offset: Offset(0, 10),
          ),
        ],
        color: Colors.white,
      ),
      child: Padding(padding: padding, child: child),
    ),
  );
}
