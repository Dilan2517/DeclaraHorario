/// Normaliza el correo utilizado para iniciar sesión.
/// Elimina espacios innecesarios y aplica el formato esperado.
/// Devuelve una dirección uniforme para las validaciones.
String normalizeLoginEmail(String? value) {
  return (value ?? '').trim().toLowerCase();
}

/// Comprueba si el correo cumple las reglas de mayúsculas definidas.
/// Revisa el texto recibido antes de procesar el acceso.
/// Devuelve si el formato puede aceptarse.
bool isLoginEmailCaseAllowed(String? value) {
  final email = (value ?? '').trim();
  return email.isNotEmpty && email == email.toLowerCase();
}

/// Valida la información relacionada con validate Login Email.
/// Aplica las reglas compartidas para este tipo de dato o configuración.
/// Devuelve el valor que reutilizan los componentes de la aplicación.
String? validateLoginEmail(String? value) {
  final email = (value ?? '').trim();
  final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  if (!emailPattern.hasMatch(email)) {
    return 'Correo electrónico inválido.';
  }
  return null;
}
