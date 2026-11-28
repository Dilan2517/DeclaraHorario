/// Centraliza los valores generales de configuración de la aplicación.
/// Define el modo de ejecución y los valores predeterminados del sistema.
/// Permite reutilizar la misma configuración en las distintas capas.
class AppConfig {
  static const bool useFirebase = bool.fromEnvironment(
    'USE_FIREBASE',
    defaultValue: true,
  );

  static const String appName = 'DeclaraHorario';

  static const String demoPeriod = 'II Ciclo 2026';
}
