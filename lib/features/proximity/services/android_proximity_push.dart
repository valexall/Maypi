import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'proximity_alerts.dart';

class AndroidProximityPush implements ProximityPush {
  AndroidProximityPush({
    required this.onOpenMap,
    required this.onInstallationChanged,
  });

  static const _channelId = 'maypi_proximity';
  static const _channelName = 'Avisos de proximidad';
  static const _icon = 'ic_maypi_notification';

  final VoidCallback onOpenMap;
  final Future<void> Function(String) onInstallationChanged;
  final _local = FlutterLocalNotificationsPlugin();
  final _seen = <String, DateTime>{};
  StreamSubscription<RemoteMessage>? _foreground;
  StreamSubscription<RemoteMessage>? _tap;
  StreamSubscription<String>? _registered;
  Completer<String>? _registration;
  FirebaseMessaging? _messaging;
  Future<bool>? _initialization;
  bool _disposed = false;

  AndroidFlutterLocalNotificationsPlugin? get _android => _local
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> initialize() => _initialization ??= _initialize();

  Future<bool> _initialize() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      await Firebase.initializeApp();
      if (_disposed) return false;
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(_icon),
        ),
        onDidReceiveNotificationResponse: (response) {
          if (response.payload == _channelId && !_disposed) onOpenMap();
        },
      );
      await _android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: 'Avisos cuando el camión recolector entra en tu zona.',
          importance: Importance.high,
          enableVibration: true,
        ),
      );
      if (_disposed) return false;
      final messaging = FirebaseMessaging.instance;
      _messaging = messaging;
      _foreground = FirebaseMessaging.onMessage.listen(_showForeground);
      _tap = FirebaseMessaging.onMessageOpenedApp.listen(_openPush);
      _registered = messaging.onRegistered.listen(
        (installationId) {
          final pending = _registration;
          if (pending == null) {
            unawaited(_syncInstallation(installationId));
          } else if (!pending.isCompleted) {
            pending.complete(installationId);
          }
        },
        onError: (Object error, StackTrace stack) {
          final pending = _registration;
          if (pending != null && !pending.isCompleted) {
            pending.completeError(error, stack);
          }
        },
      );

      final initial = await messaging.getInitialMessage();
      if (initial != null) _openPush(initial);
      final launch = await _local.getNotificationAppLaunchDetails();
      if (!_disposed &&
          launch?.didNotificationLaunchApp == true &&
          launch?.notificationResponse?.payload == _channelId) {
        onOpenMap();
      }
      return !_disposed;
    } catch (_) {
      dispose();
      return false;
    }
  }

  void _openPush(RemoteMessage message) {
    if (!_disposed && message.data['kind'] == _channelId) onOpenMap();
  }

  Future<void> _syncInstallation(String installationId) async {
    try {
      await onInstallationChanged(installationId);
    } catch (_) {
      // Registration is reconciled again on resume.
    }
  }

  Future<void> _showForeground(RemoteMessage message) async {
    if (_disposed || message.data['kind'] != _channelId) return;
    final id = message.data['alert_id'];
    final expires = message.data['expires_at'];
    final notice = message.notification;
    if (id is! String || expires is! String || notice == null) return;
    final notificationId = int.tryParse(id.split('-').first, radix: 16);
    final end = DateTime.tryParse(expires);
    final now = DateTime.now();
    if (notificationId == null || end == null || !end.isAfter(now)) return;
    _seen.removeWhere((_, expiry) => !expiry.isAfter(now));
    if (_seen.containsKey(id)) return;
    _seen[id] = end;
    try {
      await _local.show(
        id: notificationId & 0x7fffffff,
        title: notice.title,
        body: notice.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            icon: _icon,
            importance: Importance.high,
            priority: Priority.high,
            timeoutAfter: end.difference(now).inMilliseconds,
          ),
        ),
        payload: _channelId,
      );
    } catch (_) {
      _seen.remove(id);
    }
  }

  @override
  Future<bool> isAllowed() async {
    final android = _android;
    if (android == null || await android.areNotificationsEnabled() != true) {
      return false;
    }
    final channels = await android.getNotificationChannels();
    return channels?.any(
          (channel) =>
              channel.id == _channelId && channel.importance == Importance.none,
        ) !=
        true;
  }

  @override
  Future<bool> requestPermission() async {
    await _messaging?.requestPermission();
    return isAllowed();
  }

  @override
  Future<String?> registerInstallation() async {
    final messaging = _messaging;
    if (messaging == null || _disposed) return null;

    const timeout = Duration(seconds: 12);
    final pending = Completer<String>();
    _registration = pending;
    final installation = pending.future.timeout(timeout);
    try {
      await Future.wait<void>([
        installation.then<void>((_) {}),
        messaging.register().timeout(timeout),
      ], eagerError: true);
      return await installation;
    } finally {
      _registration = null;
    }
  }

  @override
  Future<void> setAutoInit(bool enabled) async {
    try {
      await _messaging?.setAutoInitEnabled(enabled);
      if (!enabled) await _messaging?.unregister();
    } catch (_) {
      // Registration is reconciled again on resume.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_foreground?.cancel());
    unawaited(_tap?.cancel());
    unawaited(_registered?.cancel());
  }
}
