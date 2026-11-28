import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'controllers/app_controller.dart';
import 'core/app_config.dart';
import 'core/app_theme.dart';
import 'firebase_options.dart';
import 'services/auth_service.dart';
import 'services/declaration_repository.dart';
import 'views/app_shell.dart';
import 'views/login_page.dart';

/// Gestiona la operación main.
/// Prepara los datos necesarios para completar la operación.
/// Devuelve el resultado en el formato que requiere el resto del sistema.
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

/// Define el widget raíz de la aplicación.
/// Configura el tema global y el controlador principal.
/// Inicia la interfaz que contiene las funciones de DeclaraHorario.
class DeclaraHorarioApp extends StatelessWidget {
  /// Crea una instancia de DeclaraHorarioApp.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const DeclaraHorarioApp({super.key, required this.controller});

  final AppController controller;

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          title: AppConfig.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          home: controller.user == null
              ? LoginPage(controller: controller)
              : AppShell(controller: controller),
        ),
      );
}
