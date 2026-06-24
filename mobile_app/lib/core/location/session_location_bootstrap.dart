import 'package:flutter/widgets.dart';

import '../di/injection.dart';
import '../permissions/app_permissions.dart';
import 'client_geo_context.dart';

/// Ensures location permission + GPS refresh (bounded wait) once per session.
///
/// [MainShell] and [HomeScreen] may both call this; the underlying future is shared.
class SessionLocationBootstrap {
  SessionLocationBootstrap._();

  static Future<void>? _sessionFuture;

  /// Request location permission and refresh GPS (bounded). Safe to await from any screen.
  static Future<void> ensureInitialized(BuildContext context) {
    _sessionFuture ??= _run(context);
    return _sessionFuture!;
  }

  static Future<void> _run(BuildContext context) async {
    await AppPermissions.requestLocationForSession(context);
    final geo = sl<ClientGeoContext>();
    await geo.refreshFromDeviceGps();
  }

  /// For tests / hot restart in dev.
  static void debugResetForTest() {
    _sessionFuture = null;
  }
}
