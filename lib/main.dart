import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'controllers/app_controller.dart';
import 'core/app_config.dart';
import 'services/auth_service.dart';
import 'services/declaration_repository.dart';
import 'views/app_shell.dart';
import 'views/login_page.dart';
import 'firebase_options.dart';

/// Inicializa los servicios y arranca la interfaz de DeclaraHorario.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.useFirebase) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  final controller = AppController(
    authService: AppConfig.useFirebase ? FirebaseAuthService() : DemoAuthService(),
    repository: DeclarationRepository(useFirebase: AppConfig.useFirebase),
  );
  runApp(DeclaraHorarioApp(controller: controller));
}

/// Define el tema general y cambia entre inicio de sesión y panel principal.
class DeclaraHorarioApp extends StatelessWidget {
  const DeclaraHorarioApp({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          title: AppConfig.appName,
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF176B68),
              primary: const Color(0xFF176B68),
              secondary: const Color(0xFF2D8790),
              surface: Colors.white,
            ),
            scaffoldBackgroundColor: const Color(0xFFF4F7F9),
            appBarTheme: const AppBarTheme(
              centerTitle: false,
              titleSpacing: 20,
            ),
            inputDecorationTheme: const InputDecorationTheme(
              filled: true,
              fillColor: Colors.white,
              contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            ),
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          home: controller.user == null
              ? LoginPage(controller: controller)
              : AppShell(controller: controller),
        ),
      );
}
