import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:ronda_app/core/config/env.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/domain/repositories/sos_repository.dart';

/// Pure deep-link extractor for incoming FCM SOS alarm payloads.
/// Returns `/sos/<sosId>` when a valid `sos_id` is present, otherwise `null`.
String? resolveSosRouteFromData(Map<String, dynamic> data) {
  final rawId = data['sos_id']?.toString().trim();
  if (rawId == null || rawId.isEmpty) {
    return null;
  }
  return '/sos/$rawId';
}

/// Pure extractor for local notification tap payload strings.
String? resolveSosRouteFromPayload(String? payload) {
  final trimmed = payload?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  if (trimmed.startsWith('/sos/')) {
    return trimmed;
  }
  return '/sos/$trimmed';
}

/// Configures `firebase_messaging` + `flutter_local_notifications` high-importance
/// Android SOS alarm channel (`rondadigital_sos_alarm`) with headless test safety.
class PushNotificationService {
  PushNotificationService({
    FlutterLocalNotificationsPlugin? localNotifications,
  }) : _localNotifications =
           localNotifications ?? FlutterLocalNotificationsPlugin();

  static const String sosSoundResourceName = 'sos_alarm';
  static const String sosChannelName = 'Alarm Darurat SOS';
  static const String sosChannelDescription =
      'Peringatan darurat SOS prioritas tinggi untuk petugas dan admin wilayah.';

  final FlutterLocalNotificationsPlugin _localNotifications;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMessageSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  bool _initialized = false;
  String? _registeredToken;

  bool get isInitialized => _initialized;

  static AndroidNotificationChannel buildSosAndroidChannel() {
    return AndroidNotificationChannel(
      Env.sosNotificationChannelId,
      sosChannelName,
      description: sosChannelDescription,
      importance: Importance.max,
      playSound: true,
      sound: const RawResourceAndroidNotificationSound(sosSoundResourceName),
      enableVibration: true,
      vibrationPattern: Int64List.fromList(const <int>[0, 500, 200, 500, 200, 500]),
    );
  }

  /// Safely initializes local notifications, Android SOS alarm channel, FCM token sync,
  /// and deep-link handlers. Never throws in headless tests or unconfigured Firebase builds.
  Future<bool> initialize({
    required SosRepository sosRepository,
    required ValueChanged<String> onOpenSosRoute,
  }) async {
    if (_initialized) {
      return true;
    }

    await _initLocalNotifications(onOpenSosRoute: onOpenSosRoute);

    final firebaseReady = await _ensureFirebaseInitialized();
    if (!firebaseReady) {
      return false;
    }

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        criticalAlert: true,
      );

      final platform = !kIsWeb && Platform.isIOS
          ? DevicePlatform.ios
          : DevicePlatform.android;

      _tokenRefreshSub = messaging.onRegistered.listen((newToken) {
        final trimmed = newToken.trim();
        if (trimmed.isEmpty) return;
        _registeredToken = trimmed;
        unawaited(_safeRegisterToken(sosRepository, trimmed, platform));
      });
      await messaging.register();

      _foregroundMessageSub = FirebaseMessaging.onMessage.listen((message) {
        unawaited(showForegroundSosAlert(message));
      });

      _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final route = resolveSosRouteFromData(message.data);
        if (route != null) {
          onOpenSosRoute(route);
        }
      });

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        final route = resolveSosRouteFromData(initialMessage.data);
        if (route != null) {
          onOpenSosRoute(route);
        }
      }

      _initialized = true;
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _initLocalNotifications({
    required ValueChanged<String> onOpenSosRoute,
  }) async {
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );

      await _localNotifications.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          final route = resolveSosRouteFromPayload(response.payload);
          if (route != null) {
            onOpenSosRoute(route);
          }
        },
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(buildSosAndroidChannel());
    } on MissingPluginException {
      // Safe no-op in headless widget tests.
    } on PlatformException {
      // Safe no-op when notification platform plugin is unavailable.
    } catch (_) {
      // Non-fatal in test/desktop environments.
    }
  }

  Future<bool> _ensureFirebaseInitialized() async {
    try {
      if (Firebase.apps.isNotEmpty) {
        return true;
      }
      await Firebase.initializeApp();
      return Firebase.apps.isNotEmpty;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _safeRegisterToken(
    SosRepository sosRepository,
    String token,
    DevicePlatform platform,
  ) async {
    try {
      await sosRepository.registerDeviceFcmToken(
        fcmToken: token,
        platform: platform,
      );
    } catch (_) {
      // Keep notification listener alive even if token sync temporarily fails offline.
    }
  }

  Future<void> showForegroundSosAlert(RemoteMessage message) async {
    final sosId = message.data['sos_id']?.toString().trim();
    final title = message.notification?.title ?? 'DARURAT SOS';
    final body =
        message.notification?.body ?? 'Peringatan darurat SOS diterima di wilayah Anda.';

    try {
      await _localNotifications.show(
        id: (sosId ?? title).hashCode & 0x7fffffff,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            Env.sosNotificationChannelId,
            sosChannelName,
            channelDescription: sosChannelDescription,
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.alarm,
            fullScreenIntent: true,
            playSound: true,
            sound: const RawResourceAndroidNotificationSound(
              sosSoundResourceName,
            ),
            enableVibration: true,
            vibrationPattern: Int64List.fromList(
              const <int>[0, 500, 200, 500, 200, 500],
            ),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            interruptionLevel: InterruptionLevel.timeSensitive,
          ),
        ),
        payload: sosId,
      );
    } catch (_) {
      // Safe no-op in headless tests.
    }
  }

  Future<void> unregisterCurrentToken(SosRepository sosRepository) async {
    final token = _registeredToken;
    if (token == null || token.isEmpty) return;
    _registeredToken = null;
    try {
      await sosRepository.removeDeviceFcmToken(token);
    } catch (_) {
      // Best-effort cleanup on sign out.
    }
  }

  Future<void> dispose() async {
    await _tokenRefreshSub?.cancel();
    await _foregroundMessageSub?.cancel();
    await _openedAppSub?.cancel();
    _tokenRefreshSub = null;
    _foregroundMessageSub = null;
    _openedAppSub = null;
    _initialized = false;
  }
}
