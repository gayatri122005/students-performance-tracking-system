import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/app_notification_model.dart';
import 'auth_service.dart';
import 'firestore_service.dart';

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) {}

class NotificationCenterService {
  NotificationCenterService._internal();
  static final NotificationCenterService instance =
      NotificationCenterService._internal();

  final _auth = AuthService();
  final _firestore = FirestoreService();
  final _plugin = FlutterLocalNotificationsPlugin();
  final _processingIds = <String>{};
  final _channel = const AndroidNotificationChannel(
    'academic_alerts',
    'Academic Alerts',
    description: 'Performance, prediction, and study recommendations',
    importance: Importance.high,
  );

  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _notificationSubscription;
  GlobalKey<NavigatorState>? _navigatorKey;
  GlobalKey<ScaffoldMessengerState>? _scaffoldMessengerKey;
  bool _initialized = false;
  bool _permissionsRequested = false;
  bool _systemPermissionGranted = false;

  static const Duration _initialSyncTimeout = Duration(seconds: 6);

  bool get supportsSystemNotifications => !kIsWeb;

  Future<void> initialize({
    required GlobalKey<NavigatorState> navigatorKey,
    required GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey,
  }) async {
    _navigatorKey = navigatorKey;
    _scaffoldMessengerKey = scaffoldMessengerKey;

    if (_initialized) {
      return;
    }

    if (!kIsWeb) {
      const initializationSettingsAndroid = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const initializationSettingsDarwin = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const initializationSettings = InitializationSettings(
        android: initializationSettingsAndroid,
        iOS: initializationSettingsDarwin,
        macOS: initializationSettingsDarwin,
      );

      await _plugin.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: _handleNotificationTap,
        onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
      );

      final androidImplementation = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidImplementation?.createNotificationChannel(_channel);
    }

    await _authSubscription?.cancel();
    _authSubscription = _auth.authStateChanges().listen((user) async {
      if (user == null) {
        await _notificationSubscription?.cancel();
        _notificationSubscription = null;
        _processingIds.clear();
        return;
      }

      await _bindUser(user.uid);
    });

    final currentUser = _auth.currentUser;
    if (currentUser != null) {
      await _bindUser(currentUser.uid);
    }

    _initialized = true;
  }

  Future<bool> requestPermissions() async {
    if (kIsWeb) {
      _permissionsRequested = true;
      _systemPermissionGranted = false;
      return false;
    }

    _permissionsRequested = true;
    var granted = true;
    final androidImplementation = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final iosImplementation = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    final macImplementation = _plugin
        .resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin
        >();

    final androidResult = await androidImplementation
        ?.requestNotificationsPermission();
    final iosResult = await iosImplementation?.requestPermissions(
      alert: true,
      badge: true,
      sound: true,
    );
    final macResult = await macImplementation?.requestPermissions(
      alert: true,
      badge: true,
      sound: true,
    );

    if (androidResult != null) {
      granted = granted && androidResult;
    }
    if (iosResult != null) {
      granted = granted && iosResult;
    }
    if (macResult != null) {
      granted = granted && macResult;
    }

    _systemPermissionGranted = granted;
    return granted;
  }

  Future<void> _bindUser(String uid) async {
    await _notificationSubscription?.cancel();
    _notificationSubscription = null;
    _processingIds.clear();

    try {
      await _firestore
          .syncSmartNotificationsForUser(uid)
          .timeout(_initialSyncTimeout);
    } catch (e) {
      debugPrint('Notification sync failed: $e');
      // Notification sync is best-effort and should not block app usage.
    }

    if (!_permissionsRequested) {
      await requestPermissions();
    }

    _notificationSubscription = _firestore.userNotificationsStream(uid).listen((
      snapshot,
    ) async {
      final notifications = snapshot.docs
          .map((doc) => AppNotification.fromMap(doc.id, doc.data()))
          .toList();
      await _deliverPendingNotifications(uid, notifications);
    });
  }

  Future<void> _deliverPendingNotifications(
    String uid,
    List<AppNotification> notifications,
  ) async {
    final pending = notifications
        .where(
          (notification) =>
              !notification.isRead &&
              !_processingIds.contains(notification.id) &&
              (notification.inAppShownAt == null ||
                  (supportsSystemNotifications &&
                      _systemPermissionGranted &&
                      notification.systemShownAt == null)),
        )
        .take(2)
        .toList();

    for (final notification in pending) {
      _processingIds.add(notification.id);
      try {
        if (notification.inAppShownAt == null) {
          _showInAppSnackbar(notification);
          await _firestore.markNotificationDelivered(
            uid,
            notification.id,
            inApp: true,
          );
        }

        if (supportsSystemNotifications &&
            _systemPermissionGranted &&
            notification.systemShownAt == null) {
          await _showSystemNotification(notification);
          await _firestore.markNotificationDelivered(
            uid,
            notification.id,
            system: true,
          );
        }
      } catch (e) {
        debugPrint('Notification delivery failed: $e');
        // Delivery failures should never crash the app.
      } finally {
        _processingIds.remove(notification.id);
      }
    }
  }

  void _showInAppSnackbar(AppNotification notification) {
    final messenger = _scaffoldMessengerKey?.currentState;
    final navigator = _navigatorKey?.currentState;
    if (messenger == null) {
      return;
    }

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('${notification.title}: ${notification.message}'),
        behavior: SnackBarBehavior.floating,
        action: notification.actionRoute == null
            ? null
            : SnackBarAction(
                label: 'View',
                onPressed: () {
                  if (navigator == null) {
                    return;
                  }
                  navigator.pushNamed(notification.actionRoute!);
                },
              ),
      ),
    );
  }

  Future<void> _showSystemNotification(AppNotification notification) {
    return _plugin.show(
      notification.id.hashCode,
      notification.title,
      notification.message,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
        macOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: notification.actionRoute ?? '/notifications',
    );
  }

  void _handleNotificationTap(NotificationResponse response) {
    final route = response.payload;
    if (route == null || route.trim().isEmpty) {
      return;
    }
    _navigatorKey?.currentState?.pushNamed(route);
  }
}
