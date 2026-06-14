import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../location/client_geo_context.dart';
import '../network/api_client.dart';
import '../network/token_refresh_service.dart';
import '../refresh/active_tab_refresh_bus.dart';
import '../storage/token_storage.dart';
import '../../data/repositories/air_quality_repository.dart';
import '../../data/repositories/archive_repository.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/content_repository.dart';
import '../../data/repositories/location_repository.dart';
import '../../data/repositories/notifications_repository.dart';
import '../../data/repositories/trips_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../ml/on_device_ml_service.dart';
import '../../core/push/push_notification_service.dart';

final GetIt sl = GetIt.instance;

/// Initialize dependency injection. Call from main() after ensureInitialized.
Future<void> setupInjection({
  required void Function() onSessionExpired,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final tokenStorage = TokenStorage(prefs: prefs);
  await tokenStorage.init();
  final clientGeoContext = ClientGeoContext();
  final tokenRefresh = TokenRefreshService(tokenStorage: tokenStorage);
  final apiClient = ApiClient(
    tokenStorage: tokenStorage,
    clientGeoContext: clientGeoContext,
    tokenRefresh: tokenRefresh,
    onSessionExpired: onSessionExpired,
  );

  sl.registerSingleton<TokenStorage>(tokenStorage);
  sl.registerSingleton<ClientGeoContext>(clientGeoContext);
  sl.registerSingleton<TokenRefreshService>(tokenRefresh);
  sl.registerSingleton<ActiveTabRefreshBus>(ActiveTabRefreshBus());
  sl.registerSingleton<ApiClient>(apiClient);
  sl.registerSingleton<OnDeviceMlService>(OnDeviceMlService());
  sl.registerSingleton<AuthRepository>(
    AuthRepository(apiClient: apiClient, tokenStorage: tokenStorage),
  );
  sl.registerSingleton<AirQualityRepository>(
    AirQualityRepository(
      apiClient: apiClient,
      onDeviceMl: sl<OnDeviceMlService>(),
    ),
  );
  sl.registerSingleton<LocationRepository>(
    LocationRepository(apiClient: apiClient),
  );
  sl.registerSingleton<UserRepository>(
    UserRepository(apiClient: apiClient),
  );
  sl.registerSingleton<PushNotificationService>(
    PushNotificationService(userRepository: sl<UserRepository>()),
  );
  sl.registerSingleton<TripsRepository>(
    TripsRepository(apiClient: apiClient),
  );
  sl.registerSingleton<ArchiveRepository>(
    ArchiveRepository(apiClient: apiClient),
  );
  sl.registerSingleton<NotificationsRepository>(
    NotificationsRepository(apiClient: apiClient),
  );
  sl.registerSingleton<ContentRepository>(
    ContentRepository(apiClient: apiClient),
  );
}
