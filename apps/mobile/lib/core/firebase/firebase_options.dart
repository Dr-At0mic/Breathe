import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Firebase options for `com.breathe.user` / project `breathe-72699`.
/// Android values match `android/app/google-services.json`.
/// iOS `appId` must be updated after registering the iOS app in Firebase Console.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Firebase is not configured for web.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'Firebase is not supported on $defaultTargetPlatform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyD6PRGD5lXjzjwH07QtfVWilEpW1_w_M-I',
    appId: '1:490961169445:android:35661b9c2cca0d91c463cc',
    messagingSenderId: '490961169445',
    projectId: 'breathe-72699',
    storageBucket: 'breathe-72699.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyD6PRGD5lXjzjwH07QtfVWilEpW1_w_M-I',
    appId: '1:490961169445:ios:0000000000000000000000',
    messagingSenderId: '490961169445',
    projectId: 'breathe-72699',
    storageBucket: 'breathe-72699.firebasestorage.app',
    iosBundleId: 'com.breathe.user',
  );
}
