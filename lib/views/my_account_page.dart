import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/app_user.dart';
import '../widgets/app_message.dart';

/// Presenta la información de la cuenta autenticada.
/// Muestra datos del perfil y las opciones permitidas para la sesión.
/// Permite consultar la identidad utilizada en la aplicación.
class MyAccountPage extends StatefulWidget {
  /// Crea una instancia de MyAccountPage.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const MyAccountPage({super.key, required this.user, required this.isDemo});

  final AppUser user;
  final bool isDemo;

  /// Crea el objeto que administra el estado del componente.
  /// Asocia la pantalla con la clase que controla sus cambios.
  /// Devuelve la instancia de estado que utilizará Flutter.
  @override
  State<MyAccountPage> createState() => _MyAccountPageState();
}

/// Controla la vista de datos y las acciones de la cuenta.
/// Gestiona la consulta de información y los mensajes de resultado.
/// Mantiene la pantalla sincronizada con el usuario actual.
class _MyAccountPageState extends State<MyAccountPage> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _saving = false;
  bool _showCurrent = false;
  bool _showNew = false;
  bool _showConfirm = false;

  /// Libera los recursos utilizados por el componente.
  /// Cierra controladores y suscripciones que ya no se necesitan.
  /// Evita mantener recursos activos cuando se abandona la pantalla.
  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) {
    final campus = widget.user.campusName.isEmpty
        ? (widget.user.role == UserRole.admin ? 'Todas las sedes' : widget.user.unit)
        : widget.user.campusName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.account_circle_outlined, color: AppPalette.primary, size: 24),
              SizedBox(width: 10),
              Expanded(child: Text('Datos de la cuenta', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppPalette.ink))),
            ]),
            const SizedBox(height: 16),
            _infoRow(Icons.person_outline, 'Nombre', widget.user.name),
            const SizedBox(height: 10),
            _infoRow(Icons.badge_outlined, 'Rol', widget.user.role.label),
            const SizedBox(height: 10),
            _infoRow(Icons.business_outlined, 'Sede o unidad', campus),
            const SizedBox(height: 10),
            _infoRow(Icons.mail_outline, 'Correo de acceso', FirebaseAuth.instance.currentUser?.email ?? widget.user.email),
          ]),
        ),
        const SizedBox(height: 16),
        _panel(
          child: Form(
            key: _formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [
                Icon(Icons.password_outlined, color: AppPalette.primary, size: 22),
                SizedBox(width: 9),
                Expanded(child: Text('Cambiar contraseña', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppPalette.ink))),
              ]),
              const SizedBox(height: 6),
              Text(widget.isDemo
                  ? 'El modo demostración utiliza cuentas simuladas. El cambio de contraseña está disponible al iniciar sesión con Firebase.'
                  : 'Ingresá tu contraseña actual y elegí una nueva. No se enviarán solicitudes por correo.',
                style: const TextStyle(fontSize: 12, color: AppPalette.muted, height: 1.5)),
              if (!widget.isDemo) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _currentPasswordController,
                  obscureText: !_showCurrent,
                  decoration: InputDecoration(labelText: 'Contraseña actual', border: const OutlineInputBorder(), prefixIcon: const Icon(Icons.lock_outline), suffixIcon: IconButton(tooltip: _showCurrent ? 'Ocultar contraseña' : 'Mostrar contraseña', onPressed: () => setState(() => _showCurrent = !_showCurrent), icon: Icon(_showCurrent ? Icons.visibility_off_outlined : Icons.visibility_outlined))),
                  validator: (value) => (value ?? '').isEmpty ? 'Digite la contraseña actual.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _newPasswordController,
                  obscureText: !_showNew,
                  decoration: InputDecoration(labelText: 'Nueva contraseña', helperText: 'Usá al menos 8 caracteres.', border: const OutlineInputBorder(), prefixIcon: const Icon(Icons.password_outlined), suffixIcon: IconButton(tooltip: _showNew ? 'Ocultar contraseña' : 'Mostrar contraseña', onPressed: () => setState(() => _showNew = !_showNew), icon: Icon(_showNew ? Icons.visibility_off_outlined : Icons.visibility_outlined))),
                  validator: (value) {
                    if ((value ?? '').length < 8) return 'La contraseña debe tener al menos 8 caracteres.';
                    if (value == _currentPasswordController.text) return 'Usá una contraseña diferente a la actual.';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: !_showConfirm,
                  decoration: InputDecoration(labelText: 'Confirmar nueva contraseña', border: const OutlineInputBorder(), prefixIcon: const Icon(Icons.lock_reset_outlined), suffixIcon: IconButton(tooltip: _showConfirm ? 'Ocultar contraseña' : 'Mostrar contraseña', onPressed: () => setState(() => _showConfirm = !_showConfirm), icon: Icon(_showConfirm ? Icons.visibility_off_outlined : Icons.visibility_outlined))),
                  validator: (value) => value != _newPasswordController.text ? 'Las contraseñas no coinciden.' : null,
                ),
                const SizedBox(height: 14),
                Align(alignment: Alignment.centerRight, child: FilledButton.icon(
                  onPressed: _saving ? null : _changePassword,
                  icon: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined, size: 18),
                  label: Text(_saving ? 'Actualizando...' : 'Guardar nueva contraseña'),
                )),
              ],
            ]),
          ),
        ),
      ],
    );
  }

  /// Construye un panel visual para agrupar información relacionada.
  /// Aplica el estilo común de bordes, espaciado y fondo.
  /// Devuelve la sección que organiza los elementos de la pantalla.
  Widget _panel({required Widget child}) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppPalette.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppPalette.border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x080E3854),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: child,
      );

  /// Muestra un dato de la cuenta en formato de etiqueta y valor.
  /// Organiza el nombre del dato y su contenido.
  /// Devuelve una fila legible para consultar el perfil.
  Widget _infoRow(IconData icon, String label, String value) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: AppPalette.primary),
        const SizedBox(width: 10),
        SizedBox(width: 125, child: Text(label, style: const TextStyle(fontSize: 12, color: AppPalette.muted))),
        Expanded(child: Text(value.isEmpty ? 'No indicado' : value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppPalette.ink))),
      ]);

  /// Gestiona la operación change Password.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _changePassword() async {
    if (!_formKey.currentState!.validate()) return;
    final account = FirebaseAuth.instance.currentUser;
    if (account == null || account.email == null || account.email!.isEmpty) {
      _showMessage('La sesión no tiene un correo de acceso válido.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final credential = EmailAuthProvider.credential(email: account.email!, password: _currentPasswordController.text);
      await account.reauthenticateWithCredential(credential);
      await account.updatePassword(_newPasswordController.text);
      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
      _showMessage('La contraseña se actualizó correctamente.');
    } on FirebaseAuthException catch (error) {
      _showMessage(_authError(error), error: true);
    } catch (error) {
      _showMessage(error.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Gestiona la operación auth Error.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  String _authError(FirebaseAuthException error) => switch (error.code) {
        'wrong-password' || 'invalid-credential' => 'La contraseña actual es incorrecta.',
        'requires-recent-login' => 'Volvé a iniciar sesión y repetí la operación.',
        'weak-password' => 'La contraseña es muy débil; utilizá al menos 8 caracteres.',
        'network-request-failed' => 'No se pudo conectar. Revisá tu conexión a Internet.',
        'operation-not-allowed' => 'El cambio de contraseña no está habilitado en Firebase Authentication.',
        _ => error.message ?? 'No se pudo actualizar la contraseña.',
      };

  /// Muestra un mensaje temporal sobre el resultado de una acción.
  /// Distingue los avisos informativos de los errores.
  /// Permite comunicar lo ocurrido sin modificar el contenido del trámite.
  void _showMessage(String message, {bool error = false}) {
    if (mounted) AppMessage.show(context, message, isError: error);
  }
}
