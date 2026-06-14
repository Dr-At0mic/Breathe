import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';

/// Location and media (gallery) prompts — gallery is requested only when needed
/// (`[ensurePhotosForGallery]`), not at app shell startup.
class AppPermissions {
  AppPermissions._();

  /// Location only — used before GPS / HOME air-quality bootstrap.
  /// Photos are *not* requested here (avoid blocking HOME on gallery permission).
  static Future<void> requestLocationForSession(BuildContext? context) async {
    await Permission.locationWhenInUse.request();
  }

  static Permission _photosPermission() {
    return Permission.photos;
  }

  /// Call before ImagePicker gallery use (Android 13+ / iOS).
  static Future<bool> ensurePhotosForGallery() async {
    final p = _photosPermission();
    var s = await p.status;
    if (s.isGranted) return true;
    s = await p.request();
    if (s.isGranted) return true;
    if (p == Permission.photos && !await Permission.storage.isGranted) {
      final st = await Permission.storage.request();
      return st.isGranted;
    }
    return false;
  }

  static Future<bool> ensureLocationForGps() async {
    var s = await Permission.locationWhenInUse.status;
    if (s.isGranted) return true;
    s = await Permission.locationWhenInUse.request();
    return s.isGranted;
  }
}
