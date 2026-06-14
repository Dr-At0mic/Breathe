import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'core/di/injection.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/auth_repository.dart';
import 'core/push/push_notification_service.dart';
import 'features/auth/presentation/screens/forgot_password_screen.dart';
import 'features/auth/presentation/screens/login_screen.dart';
import 'features/auth/presentation/screens/register_screen.dart';
import 'features/main/presentation/screens/main_shell.dart';

/// Root navigator — used to force login when refresh token is dead.
final GlobalKey<NavigatorState> breatheNavigatorKey = GlobalKey<NavigatorState>();

Future<void> _loadEnv() async {
  await dotenv.load(fileName: '.env', isOptional: true);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _loadEnv();
  await setupInjection(
    onSessionExpired: () {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        breatheNavigatorKey.currentState?.pushAndRemoveUntil<void>(
          MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
          (_) => false,
        );
      });
    },
  );

  final pushService = sl<PushNotificationService>();
  await pushService.init();
  if (sl<AuthRepository>().isLoggedIn) {
    await pushService.registerIfLoggedIn();
  }

  SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.edgeToEdge,
  );
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );
  runApp(const BreatheApp());
}

class BreatheApp extends StatelessWidget {
  const BreatheApp({super.key});

  @override
  Widget build(BuildContext context) {
    final authRepo = sl<AuthRepository>();
    return MaterialApp(
      navigatorKey: breatheNavigatorKey,
      title: 'Breathe',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: authRepo.isLoggedIn ? const MainShell() : const LoginScreen(),
      routes: {
        '/home': (context) => const MainShell(),
        '/register': (context) => const RegisterScreen(),
        '/forgot-password': (context) => const ForgotPasswordScreen(),
      },
    );
  }
}
