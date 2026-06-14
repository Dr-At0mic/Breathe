import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../firebase/firebase_options.dart';
import '../../data/repositories/user_repository.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

/// Registers FCM token with `POST /users/me/push-token` when the user is logged in.
class PushNotificationService {
  PushNotificationService({required UserRepository userRepository})
      : _userRepository = userRepository;

  final UserRepository _userRepository;
  FirebaseMessaging? _messaging;
  bool _initialized = false;

  Future<void> init() async {
    if (kIsWeb || (!_isMobilePlatform)) return;
    if (_initialized) return;

    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      _messaging = FirebaseMessaging.instance;
      await _messaging!.requestPermission();
      _messaging!.onTokenRefresh.listen(_registerToken);
      _initialized = true;
    } catch (e) {
      debugPrint('Push init skipped: $e');
    }
  }

  Future<void> registerIfLoggedIn() async {
    if (_messaging == null) return;
    try {
      final token = await _messaging!.getToken();
      if (token != null && token.isNotEmpty) {
        await _registerToken(token);
      }
    } catch (e) {
      debugPrint('Push token registration skipped: $e');
    }
  }

  Future<void> _registerToken(String token) async {
    final platform = Platform.isIOS ? 'ios' : 'android';
    await _userRepository.registerPushToken(token: token, platform: platform);
  }

  bool get _isMobilePlatform => Platform.isAndroid || Platform.isIOS;
}
