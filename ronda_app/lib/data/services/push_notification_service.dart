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

/// Top-level background isolate entry point for Firebase Cloud Messaging.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
    return;
  }
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Safe no-op when Firebase native configuration is unavailable.
  }
}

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
/// on the Android SOS alarm channel ([Env.sosNotificationChannelId]) with headless test safety.
class PushNotificationService {
  PushNotificationService({
    FlutterLocalNotificationsPlugin? localNotifications,
    this.onShowLocalNotification,
    this.firebaseInitializer,
    this.fcmTokenFetcher,
    this.fcmTokenRefreshStream,
    this.alarmChannelInvoker,
  }) : _localNotifications =
           localNotifications ?? FlutterLocalNotificationsPlugin();

  static const String sosSoundResourceName = 'sos_alarm';
  static const String sosChannelName = 'Alarm Darurat SOS';
  static const String sosChannelDescription =
      'Peringatan darurat SOS prioritas tinggi untuk petugas dan admin wilayah.';
  static const int maxDedupeEntries = 256;
  static const MethodChannel sosAlarmMethodChannel = MethodChannel(
    'id.rondadigital.ronda_app/sos_alarm',
  );

  final FlutterLocalNotificationsPlugin _localNotifications;
  final LocalSosNotificationSpy? onShowLocalNotification;
  final Future<bool> Function()? firebaseInitializer;
  final Future<String?> Function()? fcmTokenFetcher;
  final Stream<String>? fcmTokenRefreshStream;
  final Future<void> Function(String method)? alarmChannelInvoker;
  final LinkedHashSet<String> _deliveredDedupeKeys = LinkedHashSet<String>();

  ValueChanged<String>? _onOpenSosRoute;
  SosRepository? _lastSosRepository;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMessageSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  Future<bool>? _fcmInitFuture;
  bool _initialized = false;
  bool _fcmInitialized = false;
  bool _checkedLaunchDetails = false;
  String? _deviceFcmToken;

  bool get isInitialized => _initialized;

  bool get isFcmInitialized => _fcmInitialized;

  String? get cachedDeviceFcmToken => _deviceFcmToken;

  DevicePlatform get _currentPlatform =>
      !kIsWeb && Platform.isIOS ? DevicePlatform.ios : DevicePlatform.android;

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
      audioAttributesUsage: AudioAttributesUsage.alarm,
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
      audioAttributesUsage: AudioAttributesUsage.alarm,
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

  Future<void> playNativeSosSiren() =>
      _invokeNativeSirenMethod('playSosAlarm');

  Future<void> stopNativeSosSiren() =>
      _invokeNativeSirenMethod('stopSosAlarm');

  Future<void> _invokeNativeSirenMethod(String method) async {
    try {
      if (alarmChannelInvoker != null) {
        await alarmChannelInvoker!(method);
        return;
      }
      if (kIsWeb ||
          Platform.environment.containsKey('FLUTTER_TEST') ||
          !Platform.isAndroid) {
        return;
      }
      await sosAlarmMethodChannel.invokeMethod<void>(method);
    } on MissingPluginException {
      // Safe no-op when native siren channel is unavailable.
    } on PlatformException {
      // Safe no-op on audio focus or vibrator platform errors.
    } catch (_) {
      // Keep SOS notification pipeline intact if native siren fails.
    }
  }

  void handleNotificationTapPayload(String? payload) {
    unawaited(stopNativeSosSiren());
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
    _lastSosRepository = sosRepository;

    if (!_initialized) {
      _initialized = await _initLocalNotifications();
    }

    if (_fcmInitialized) {
      return _initialized;
    }

    final inFlight = _fcmInitFuture;
    if (inFlight != null) {
      return await inFlight;
    }

    final future = _initFcm(sosRepository);
    _fcmInitFuture = future;
    try {
      return await future;
    } finally {
      if (identical(_fcmInitFuture, future)) {
        _fcmInitFuture = null;
      }
    }
  }

  Future<bool> _initFcm(SosRepository sosRepository) async {
    final firebaseReady = await _ensureFirebaseInitialized();
    if (!firebaseReady) {
      return _initialized;
    }

    try {
      final messaging = Firebase.apps.isNotEmpty
          ? FirebaseMessaging.instance
          : null;
      if (messaging != null) {
        await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          criticalAlert: true,
        );
      }

      final platform = _currentPlatform;

      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = _resolveTokenRefreshStream(messaging).listen((
        newToken,
      ) {
        final trimmed = newToken.trim();
        if (trimmed.isEmpty) return;
        _deviceFcmToken = trimmed;
        unawaited(
          _safeRegisterToken(
            _lastSosRepository ?? sosRepository,
            trimmed,
            platform,
          ),
        );
      });

      final initialToken = (await _resolveFcmToken(messaging))?.trim();
      if (initialToken != null && initialToken.isNotEmpty) {
        _deviceFcmToken = initialToken;
        await _safeRegisterToken(
          _lastSosRepository ?? sosRepository,
          initialToken,
          platform,
        );
      }

      if (messaging != null) {
        await _foregroundMessageSub?.cancel();
        _foregroundMessageSub = FirebaseMessaging.onMessage.listen((message) {
          unawaited(showForegroundSosAlert(message));
        });

        await _openedAppSub?.cancel();
        _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
          unawaited(stopNativeSosSiren());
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

  Stream<String> _resolveTokenRefreshStream(FirebaseMessaging? messaging) {
    if (fcmTokenRefreshStream != null) {
      return fcmTokenRefreshStream!;
    }
    if (messaging == null) {
      return const Stream<String>.empty();
    }
    // FCM HTTP v1 message.token requires registration tokens rather than 22-char FIDs.
    // ignore: deprecated_member_use
    return messaging.onTokenRefresh;
  }

  Future<String?> _resolveFcmToken([FirebaseMessaging? messaging]) async {
    if (fcmTokenFetcher != null) {
      return await fcmTokenFetcher!();
    }
    final activeMessaging =
        messaging ??
        (Firebase.apps.isNotEmpty ? FirebaseMessaging.instance : null);
    if (activeMessaging == null) {
      return null;
    }
    // FCM HTTP v1 message.token requires getToken rather than FID-only register.
    // ignore: deprecated_member_use
    return await activeMessaging.getToken();
  }

  /// Syncs the cached device FCM registration token for the currently signed-in user.
  Future<void> syncTokenForCurrentUser(SosRepository sosRepository) async {
    _lastSosRepository = sosRepository;
    if (_fcmInitFuture != null) {
      await _fcmInitFuture;
    } else if (!_fcmInitialized && _onOpenSosRoute != null) {
      await initialize(
        sosRepository: sosRepository,
        onOpenSosRoute: _onOpenSosRoute!,
      );
    }
    if (!_fcmInitialized) {
      return;
    }

    var token = _deviceFcmToken?.trim();
    if (token == null || token.isEmpty) {
      try {
        token = (await _resolveFcmToken())?.trim();
        if (token != null && token.isNotEmpty) {
          _deviceFcmToken = token;
        }
      } catch (_) {
        return;
      }
    }
    if (token == null || token.isEmpty) {
      return;
    }
    await _safeRegisterToken(sosRepository, token, _currentPlatform);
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
      if (Env.sosNotificationChannelId != 'rondadigital_sos_alarm') {
        try {
          await androidPlugin?.deleteNotificationChannel(
            channelId: 'rondadigital_sos_alarm',
          );
        } catch (_) {
          // Safe no-op if legacy v1 channel is absent.
        }
      }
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
    if (fcmTokenFetcher != null || fcmTokenRefreshStream != null) {
      return true;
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
    bool playSiren = false,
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
      playSiren: playSiren,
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

    final shouldPlaySiren = statusValue == 'open' || isEscalation;
    final shouldStopSiren =
        !shouldPlaySiren &&
        (statusValue == 'resolved' || statusValue == 'cancelled_false_alarm');

    await _dispatchLocalNotification(
      sosId: sosId ?? '',
      dedupeKey: dedupeKey,
      title: title,
      body: body,
      playSiren: shouldPlaySiren,
      stopSiren: shouldStopSiren,
    );
  }

  Future<bool> _dispatchLocalNotification({
    required String sosId,
    required String dedupeKey,
    required String title,
    required String body,
    bool playSiren = false,
    bool stopSiren = false,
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

    if (playSiren) {
      unawaited(playNativeSosSiren());
    } else if (stopSiren) {
      unawaited(stopNativeSosSiren());
    }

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
    _lastSosRepository = sosRepository;
    var token = _deviceFcmToken?.trim();
    if ((token == null || token.isEmpty) && _fcmInitialized) {
      try {
        token = (await _resolveFcmToken())?.trim();
        if (token != null && token.isNotEmpty) {
          _deviceFcmToken = token;
        }
      } catch (_) {
        // Best-effort token lookup before sign out.
      }
    }
    if (token == null || token.isEmpty) {
      return;
    }
    try {
      await sosRepository.removeDeviceFcmToken(token);
    } catch (_) {
      // Best-effort cleanup on sign out; keep _deviceFcmToken cached for next login.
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
    _lastSosRepository = null;
    _fcmInitFuture = null;
    _deviceFcmToken = null;
    _initialized = false;
    _fcmInitialized = false;
    _checkedLaunchDetails = false;
    _deliveredDedupeKeys.clear();
  }
}
