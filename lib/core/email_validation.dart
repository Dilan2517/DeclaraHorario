/// Normaliza el correo para usarlo de forma consistente durante el acceso.
/// Se eliminan espacios externos y se convierten las letras a minúsculas.
String normalizeLoginEmail(String? value) {
  return (value ?? '').trim().toLowerCase();
}

/// Comprueba si el correo se escribió en la forma canónica en minúsculas.
/// Se usa como una regla de acceso de DeclaraHorario, no como validación de formato.
bool isLoginEmailCaseAllowed(String? value) {
  final email = (value ?? '').trim();
  return email.isNotEmpty && email == email.toLowerCase();
}

/// Comprueba que el correo tenga una estructura básica válida.
/// No exige que el usuario lo escriba en mayúsculas o minúsculas.
String? validateLoginEmail(String? value) {
  final email = (value ?? '').trim();
  final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  if (!emailPattern.hasMatch(email)) {
    return 'Correo electrónico inválido.';
  }
  return null;
}
