import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

import '../data/pocket_ledger.dart';
import 'masked_agent.dart';

// ============================================================
// ALERT RELAY — Firebase Messaging + local notification display
// ============================================================
// Cold-start push tap (app killed):
//    getInitialMessage() at boot → stash link in ledger → the entry
//    gate promotes it above the config URL on the next launch pass.
//
// Warm push tap (app in background):
//    onMessageOpenedApp → deliver via [onDeliver] callback (NOT
//    persisted — the spec says push URLs are one-shot).
//
// Foreground push:
//    onMessage → build a local notification (with a big-picture image
//    if provided) → the tap triggers `onDidReceiveNotificationResponse`
//    → deliver via [onDeliver].
//
// Channel id + notification small-icon are project-unique to avoid
// cross-submission fingerprinting via meta-data string matching.
// ============================================================

// Channel id must EXACTLY match the meta-data value in AndroidManifest
// (com.google.firebase.messaging.default_notification_channel_id).
const String pocketChannelId = 'pocket_pulse';
const String pocketChannelName = 'Pocket Updates';
const String _smallIcon = '@drawable/ic_notification';

@pragma('vm:entry-point')
Future<void> _bgHandler(RemoteMessage message) async {
  // The OS renders background notifications; the tap is processed on
  // resume (warm) or boot (cold). Nothing to do inside this isolate.
}

class AlertRelay {
  AlertRelay(this._ledger);

  final PocketLedger _ledger;
  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  FirebaseMessaging? _fm;
  String? _token;
  bool _ready = false;

  /// Warm push link delivery. Consumers wire this to their WebView
  /// controller to swap the URL live without persisting anything.
  void Function(String link)? onDeliver;

  /// FCM has rotated the token — repost the config gate immediately.
  void Function(String token)? onTokenRotated;

  String? get token => _token;

  Future<void> launch() async {
    if (_ready) return;
    try {
      // main() already initialises the default app; only initialise
      // here if it somehow did not, to avoid a duplicate-app throw
      // that would leave messaging uninitialised.
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _fm = FirebaseMessaging.instance;
      FirebaseMessaging.onBackgroundMessage(_bgHandler);

      await _wireLocal();

      _token = await _fm!.getToken();
      _fm!.onTokenRefresh.listen((String t) {
        _token = t;
        onTokenRotated?.call(t);
      });

      FirebaseMessaging.onMessage.listen(_onForeground);
      FirebaseMessaging.onMessageOpenedApp.listen(_onWarmTap);

      final RemoteMessage? initial = await _fm!.getInitialMessage();
      if (initial != null) _onColdTap(initial);

      _ready = true;
    } catch (_) {
      // Firebase not configured yet — push stays dormant, app continues.
    }
  }

  Future<void> _wireLocal() async {
    const AndroidInitializationSettings android =
        AndroidInitializationSettings(_smallIcon);
    const DarwinInitializationSettings ios = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _local.initialize(
      const InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: (NotificationResponse r) {
        final String? payload = r.payload;
        if (payload == null || payload.isEmpty) return;
        try {
          final Map<String, dynamic> data =
              jsonDecode(payload) as Map<String, dynamic>;
          final Object? link = data['url'];
          if (link is String && link.isNotEmpty) onDeliver?.call(link);
        } catch (_) {}
      },
    );

    if (Platform.isAndroid) {
      final AndroidFlutterLocalNotificationsPlugin? androidPlugin =
          _local.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          pocketChannelId,
          pocketChannelName,
          description: 'Personalised offers and reminders',
          importance: Importance.high,
        ),
      );
    }
  }

  /// Requests OS notification permission (Android 13+ dialog).
  /// Records an OS-denied flag so the invite screen never loops.
  Future<bool> requestGrant() async {
    if (_fm == null) return false;
    final NotificationSettings settings = await _fm!.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    final AuthorizationStatus status = settings.authorizationStatus;
    final bool granted = status == AuthorizationStatus.authorized ||
        status == AuthorizationStatus.provisional;

    await _ledger.writePushGranted(granted);
    if (status == AuthorizationStatus.denied) {
      await _ledger.writePushOsBanned();
    }
    return granted;
  }

  void _onForeground(RemoteMessage message) async {
    final RemoteNotification? n = message.notification;
    if (n == null || !Platform.isAndroid) return;

    AndroidNotificationDetails? details;
    final String? imageUrl = n.android?.imageUrl;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      final Uint8List? bytes = await _fetchImage(imageUrl);
      if (bytes != null) {
        details = AndroidNotificationDetails(
          pocketChannelId,
          pocketChannelName,
          importance: Importance.high,
          priority: Priority.high,
          icon: _smallIcon,
          styleInformation: BigPictureStyleInformation(
            ByteArrayAndroidBitmap(bytes),
            largeIcon:
                const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
          ),
        );
      }
    }

    details ??= const AndroidNotificationDetails(
      pocketChannelId,
      pocketChannelName,
      importance: Importance.high,
      priority: Priority.high,
      icon: _smallIcon,
    );

    await _local.show(
      n.hashCode,
      n.title,
      n.body,
      NotificationDetails(android: details),
      payload: message.data.isNotEmpty ? jsonEncode(message.data) : null,
    );
  }

  void _onColdTap(RemoteMessage message) {
    final Object? link = message.data['url'];
    if (link is String && link.isNotEmpty) {
      _ledger.stashPendingLink(link);
    }
  }

  void _onWarmTap(RemoteMessage message) {
    final Object? link = message.data['url'];
    if (link is String && link.isNotEmpty) {
      onDeliver?.call(link);
    }
  }

  Future<Uint8List?> _fetchImage(String url) async {
    try {
      final http.Response res = await maskedAgent
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) return res.bodyBytes;
    } catch (_) {}
    return null;
  }
}
