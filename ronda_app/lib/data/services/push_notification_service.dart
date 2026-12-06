import 'dart:async';
import 'dart:collection';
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

/// Snapshot of a dispatched local SOS alarm notification for deterministic tests.
typedef LocalSosNotificationRecord = ({
  int id,
  String sosId,
  String dedupeKey,
  String title,
  String body,
  String payload,
  AndroidNotificationDetails androidDetails,
});

typedef LocalSosNotificationSpy = void Function(
  LocalSosNotificationRecord notification,
);

/// Configures `flutter_local_notifications` (always) and optional `firebase_messaging`
/// on the Android SOS alarm channel (`rondadigital_sos_alarm`) with headless test safety.
class PushNotificationService {
  PushNotificationService({
    FlutterLocalNotificationsPlugin? localNotifications,
    this.onShowLocalNotification,
    this.firebaseInitializer,
  }) : _localNotifications =
           localNotifications ?? FlutterLocalNotificationsPlugin();

  static const String sosSoundResourceName = 'sos_alarm';
  static const String sosChannelName = 'Alarm Darurat SOS';
  static const String sosChannelDescription =
      'Peringatan darurat SOS prioritas tinggi untuk petugas dan admin wilayah.';
  static const int maxDedupeEntries = 256;

  final FlutterLocalNotificationsPlugin _localNotifications;
  final LocalSosNotificationSpy? onShowLocalNotification;
  final Future<bool> Function()? firebaseInitializer;
  final LinkedHashSet<String> _deliveredDedupeKeys = LinkedHashSet<String>();

  ValueChanged<String>? _onOpenSosRoute;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMessageSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  bool _initialized = false;
  bool _fcmInitialized = false;
  bool _checkedLaunchDetails = false;
  String? _registeredToken;

  bool get isInitialized => _initialized;

  static String buildSosDedupeKey({
    required String sosId,
    required String statusValue,
    required bool isEscalated,
    bool isBroadcastTransition = false,
  }) {
    if (isBroadcastTransition) {
      return '$sosId:broadcast_200m';
    }
    return '$sosId:$statusValue:${isEscalated ? 'esc1' : 'esc0'}';
  }

  static AndroidNotificationChannel buildSosAndroidChannel() {
    return AndroidNotificationChannel(
      Env.sosNotificationChannelId,
      sosChannelName,
      description: sosChannelDescription,
      importance: Importance.max,
      playSound: true,
      sound: const RawResourceAndroidNotificationSound(sosSoundResourceName),
      enableVibration: true,
      vibrationPattern: Int64List.fromList(
        const <int>[0, 500, 200, 500, 200, 500],
      ),
    );
  }

  /// Builds Android 11 to Android 15 heads-up safe alarm details without fullScreenIntent.
  static AndroidNotificationDetails buildSosAndroidNotificationDetails() {
    return AndroidNotificationDetails(
      Env.sosNotificationChannelId,
      sosChannelName,
      channelDescription: sosChannelDescription,
      importance: Importance.max,
      priority: Priority.max,
      visibility: NotificationVisibility.public,
      category: AndroidNotificationCategory.alarm,
      fullScreenIntent: false,
      playSound: true,
      sound: const RawResourceAndroidNotificationSound(sosSoundResourceName),
      enableVibration: true,
      vibrationPattern: Int64List.fromList(
        const <int>[0, 500, 200, 500, 200, 500],
      ),
    );
  }

  bool hasDeliveredDedupeKey(String key) => _deliveredDedupeKeys.contains(key);

  void updateOnOpenSosRoute(ValueChanged<String> callback) {
    _onOpenSosRoute = callback;
  }

  void handleNotificationTapPayload(String? payload) {
    final route = resolveSosRouteFromPayload(payload);
    if (route != null) {
      _onOpenSosRoute?.call(route);
    }
  }

  bool _recordDedupeKey(String key) {
    if (_deliveredDedupeKeys.contains(key)) {
      return false;
    }
    if (_deliveredDedupeKeys.length >= maxDedupeEntries) {
      _deliveredDedupeKeys.remove(_deliveredDedupeKeys.first);
    }
    _deliveredDedupeKeys.add(key);
    return true;
  }

  /// Initializes local notifications, Android SOS channel, runtime permissions, and
  /// cold-start tap routing even when Firebase is unavailable. FCM remains optional.
  Future<bool> initialize({
    required SosRepository sosRepository,
    required ValueChanged<String> onOpenSosRoute,
  }) async {
    _onOpenSosRoute = onOpenSosRoute;

    if (!_initialized) {
      _initialized = await _initLocalNotifications();
    }

    if (_fcmInitialized) {
      return _initialized;
    }

    final firebaseReady = await _ensureFirebaseInitialized();
    if (!firebaseReady) {
      return _initialized;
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
          _onOpenSosRoute?.call(route);
        }
      });

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        final route = resolveSosRouteFromData(initialMessage.data);
        if (route != null) {
          _onOpenSosRoute?.call(route);
        }
      }

      _fcmInitialized = true;
      _initialized = true;
      return true;
    } on MissingPluginException {
      return _initialized;
    } on PlatformException {
      return _initialized;
    } catch (_) {
      return _initialized;
    }
  }

  Future<bool> _initLocalNotifications() async {
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );

      final initResult = await _localNotifications.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          handleNotificationTapPayload(response.payload);
        },
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(buildSosAndroidChannel());

      try {
        await androidPlugin?.requestNotificationsPermission();
      } catch (_) {
        // Keep local channel ready even if runtime permission prompt fails.
      }

      try {
        final iosPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
          critical: true,
        );
      } catch (_) {
        // Non-fatal on non-iOS or test platforms.
      }

      if (!_checkedLaunchDetails) {
        _checkedLaunchDetails = true;
        try {
          final launchDetails = await _localNotifications
              .getNotificationAppLaunchDetails();
          if (launchDetails != null && launchDetails.didNotificationLaunchApp) {
            handleNotificationTapPayload(
              launchDetails.notificationResponse?.payload,
            );
          }
        } catch (_) {
          // Safe no-op when launch details are unavailable.
        }
      }

      return initResult ?? true;
    } on MissingPluginException {
      return onShowLocalNotification != null;
    } on PlatformException {
      return onShowLocalNotification != null;
    } catch (_) {
      // Bare headless tests without a registered platform plugin return false unless spy is injected.
      return onShowLocalNotification != null;
    }
  }

  Future<bool> _ensureFirebaseInitialized() async {
    if (firebaseInitializer != null) {
      try {
        return await firebaseInitializer!();
      } catch (_) {
        return false;
      }
    }
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return false;
    }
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

  /// Displays a deduplicated high-priority local SOS alarm notification.
  Future<bool> showLocalSosNotification({
    required String sosId,
    required String dedupeKey,
    required String title,
    required String body,
  }) async {
    final trimmedSosId = sosId.trim();
    final trimmedDedupeKey = dedupeKey.trim();
    if (trimmedSosId.isEmpty || trimmedDedupeKey.isEmpty) {
      return false;
    }
    return _dispatchLocalNotification(
      sosId: trimmedSosId,
      dedupeKey: trimmedDedupeKey,
      title: title,
      body: body,
    );
  }

  Future<void> showForegroundSosAlert(RemoteMessage message) async {
    final rawSosId = message.data['sos_id']?.toString().trim();
    final sosId = (rawSosId != null && rawSosId.isNotEmpty) ? rawSosId : null;
    final rawStatus = message.data['status']?.toString().trim();
    final statusValue =
        (rawStatus != null && rawStatus.isNotEmpty) ? rawStatus : 'open';
    final isEscalation =
        message.data['is_escalation']?.toString().trim() == 'true';
    final title = message.notification?.title ?? 'DARURAT SOS';
    final body =
        message.notification?.body ??
        'Peringatan darurat SOS diterima di wilayah Anda.';
    final dedupeKey = sosId != null
        ? buildSosDedupeKey(
            sosId: sosId,
            statusValue: statusValue,
            isEscalated: isEscalation,
          )
        : 'fcm:${message.messageId ?? '$title|$body'}';

    await _dispatchLocalNotification(
      sosId: sosId ?? '',
      dedupeKey: dedupeKey,
      title: title,
      body: body,
    );
  }

  Future<bool> _dispatchLocalNotification({
    required String sosId,
    required String dedupeKey,
    required String title,
    required String body,
  }) async {
    if (!_recordDedupeKey(dedupeKey)) {
      return false;
    }

    final androidDetails = buildSosAndroidNotificationDetails();
    final notificationId = dedupeKey.hashCode & 0x7fffffff;
    final payload = sosId;

    onShowLocalNotification?.call((
      id: notificationId,
      sosId: sosId,
      dedupeKey: dedupeKey,
      title: title,
      body: body,
      payload: payload,
      androidDetails: androidDetails,
    ));

    try {
      await _localNotifications.show(
        id: notificationId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: androidDetails,
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            interruptionLevel: InterruptionLevel.timeSensitive,
          ),
        ),
        payload: payload.isEmpty ? null : payload,
      );
    } catch (_) {
      // Safe no-op in headless tests without platform notification channels.
    }
    return true;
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
    _onOpenSosRoute = null;
    _initialized = false;
    _fcmInitialized = false;
    _checkedLaunchDetails = false;
    _deliveredDedupeKeys.clear();
  }
}
