import 'package:flutter/foundation.dart';

/// Logs avatar URL resolution for device debugging (`adb logcat | findstr BreatheAvatar`).
void logAvatarDebug(String message) {
  debugPrint('[BreatheAvatar] $message');
}
