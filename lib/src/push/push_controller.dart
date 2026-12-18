import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runs in a separate isolate when a message arrives while the app is in the
/// background or terminated. Messages with a `notification` payload are
/// already displayed by the OS, so there is nothing else to do here.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('Background message: ${message.messageId}');
}

/// A notification the app received, shown in the inbox.
class ReceivedMessage {
  const ReceivedMessage({
    required this.receivedAt,
    required this.source,
    this.title,
    this.body,
    this.data = const {},
  });

  factory ReceivedMessage.fromRemote(RemoteMessage m, String source) =>
      ReceivedMessage(
        receivedAt: m.sentTime ?? DateTime.now(),
        source: source,
        title: m.notification?.title,
        body: m.notification?.body,
        data: m.data,
      );

  final DateTime receivedAt;

  /// How it arrived: `foreground`, `opened` or `launch`.
  final String source;
  final String? title;
  final String? body;
  final Map<String, dynamic> data;
}

enum FirebaseStatus { initializing, ready, unavailable }

class PushState {
  const PushState({
    this.firebase = FirebaseStatus.initializing,
    this.permission,
    this.fcmToken,
    this.apnsToken,
    this.error,
    this.messages = const [],
  });

  final FirebaseStatus firebase;
  final AuthorizationStatus? permission;
  final String? fcmToken;

  /// Raw APNs device token (hex). Only available on iOS.
  final String? apnsToken;
  final String? error;
  final List<ReceivedMessage> messages;

  bool get isIOS => defaultTargetPlatform == TargetPlatform.iOS;

  PushState copyWith({
    FirebaseStatus? firebase,
    AuthorizationStatus? permission,
    String? fcmToken,
    String? apnsToken,
    String? error,
    List<ReceivedMessage>? messages,
  }) => PushState(
    firebase: firebase ?? this.firebase,
    permission: permission ?? this.permission,
    fcmToken: fcmToken ?? this.fcmToken,
    apnsToken: apnsToken ?? this.apnsToken,
    error: error ?? this.error,
    messages: messages ?? this.messages,
  );
}

class PushController extends Notifier<PushState> {
  static const _channel = AndroidNotificationChannel(
    'gorush_default',
    'Gorush notifications',
    description: 'Notifications sent through gorush',
    importance: Importance.high,
  );

  final _local = FlutterLocalNotificationsPlugin();
  final _subs = <StreamSubscription<dynamic>>[];

  @override
  PushState build() {
    ref.onDispose(() {
      for (final s in _subs) {
        s.cancel();
      }
    });
    Future.microtask(_init);
    return const PushState();
  }

  Future<void> _init() async {
    try {
      await Firebase.initializeApp();
    } catch (e) {
      state = state.copyWith(
        firebase: FirebaseStatus.unavailable,
        error:
            'Firebase is not configured. Run `flutterfire configure` '
            '(see README). You can still send pushes to tokens you paste in.\n$e',
      );
      return;
    }
    state = state.copyWith(firebase: FirebaseStatus.ready);

    try {
      await _initLocalNotifications();

      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      state = state.copyWith(permission: settings.authorizationStatus);

      // Let iOS show notifications while the app is in the foreground.
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      _subs
        ..add(FirebaseMessaging.onMessage.listen(_onForegroundMessage))
        ..add(
          FirebaseMessaging.onMessageOpenedApp.listen(
            (m) => _addMessage(ReceivedMessage.fromRemote(m, 'opened')),
          ),
        )
        ..add(
          // FCM registration tokens (not FIDs from the newer register() API)
          // are what gorush's `tokens` field expects for both Android and
          // iOS, so keep using the token API.
          // ignore: deprecated_member_use
          messaging.onTokenRefresh.listen(
            (t) => state = state.copyWith(fcmToken: t),
          ),
        );

      final initial = await messaging.getInitialMessage();
      if (initial != null) {
        _addMessage(ReceivedMessage.fromRemote(initial, 'launch'));
      }

      await refreshTokens();
    } catch (e) {
      state = state.copyWith(error: 'Push setup failed: $e');
    }
  }

  Future<void> _initLocalNotifications() async {
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Permissions are requested through FirebaseMessaging instead.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    await _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);
  }

  /// Fetches the FCM token and, on iOS, the APNs token.
  Future<void> refreshTokens() async {
    if (state.firebase != FirebaseStatus.ready) return;
    final messaging = FirebaseMessaging.instance;

    String? apns;
    if (state.isIOS) {
      // The APNs token is delivered asynchronously after registration.
      for (var i = 0; i < 10 && apns == null; i++) {
        apns = await messaging.getAPNSToken();
        if (apns == null) {
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      }
      if (apns == null) {
        state = state.copyWith(
          error:
              'No APNs token. Push needs a real device with the Push '
              'Notifications capability enabled.',
        );
        return;
      }
    }

    // See the note on onTokenRefresh above.
    // ignore: deprecated_member_use
    final fcm = await messaging.getToken();
    state = state.copyWith(fcmToken: fcm, apnsToken: apns);
  }

  void _onForegroundMessage(RemoteMessage message) {
    _addMessage(ReceivedMessage.fromRemote(message, 'foreground'));

    // iOS displays it via the presentation options above; Android does not
    // show FCM notifications while in the foreground, so post one locally.
    final n = message.notification;
    if (n == null || defaultTargetPlatform != TargetPlatform.android) return;
    _local.show(
      id: message.hashCode,
      title: n.title,
      body: n.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }

  void _addMessage(ReceivedMessage m) {
    state = state.copyWith(messages: [m, ...state.messages]);
  }

  void clearMessages() => state = state.copyWith(messages: const []);
}

final pushControllerProvider = NotifierProvider<PushController, PushState>(
  PushController.new,
);
