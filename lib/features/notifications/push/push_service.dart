import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../core/backend/backend.dart';
import '../../../core/config/app_config.dart';
import '../data/notifications_repository.dart';

/// Push-уведомления через Firebase Cloud Messaging.
/// Включаются, если при сборке переданы FIREBASE_* (см. docs/SETUP.md).
/// Без Firebase уведомления всё равно приходят внутри приложения (realtime).
class PushService {
  PushService._();

  static final PushService instance = PushService._();

  bool _ready = false;
  String? _token;
  StreamSubscription<String>? _refreshSub;

  bool get available => _ready;

  String get statusText {
    if (kIsWeb) {
      return 'В веб-версии уведомления приходят внутри приложения.';
    }
    if (!AppConfig.firebaseConfigured) {
      return 'Push не настроены в сборке. Уведомления приходят внутри приложения.';
    }
    if (!_ready) return 'Firebase не запустился. Уведомления приходят внутри приложения.';
    return _token == null ? 'Разрешите уведомления для приложения' : 'Push-уведомления включены';
  }

  Future<void> initFirebase() async {
    if (kIsWeb || !AppConfig.firebaseConfigured || _ready) return;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: AppConfig.firebaseApiKey,
          appId: AppConfig.firebaseAppId,
          messagingSenderId: AppConfig.firebaseSenderId,
          projectId: AppConfig.firebaseProjectId,
        ),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Firebase init failed: $e');
    }
  }

  /// Запросить разрешение и сохранить токен устройства на сервере.
  Future<void> registerForUser() async {
    if (!_ready || !Backend.isInitialized || Backend.userId == null) return;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      final token = await messaging.getToken();
      if (token != null) {
        _token = token;
        await const NotificationsRepository().registerToken(token);
      }
      _refreshSub ??= messaging.onTokenRefresh.listen((t) async {
        _token = t;
        try {
          await const NotificationsRepository().registerToken(t);
        } catch (_) {}
      });
    } catch (e) {
      debugPrint('Push registration failed: $e');
    }
  }

  Future<void> unregister() async {
    final token = _token;
    if (token == null) return;
    try {
      await const NotificationsRepository().unregisterToken(token);
    } catch (_) {}
    _token = null;
  }
}
