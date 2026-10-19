/// Configuración general de la aplicación.
class AppConfig {
  /// Permite activar Firebase al ejecutar con --dart-define=USE_FIREBASE=true.
  static const bool useFirebase = bool.fromEnvironment(
    'USE_FIREBASE',
    defaultValue: false,
  );

  /// Identifica el nombre mostrado en la interfaz.
  static const String appName = 'DeclaraHorario';

  /// Identifica el período usado en el modo demostración.
  static const String demoPeriod = 'II Ciclo 2026';
}
