import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/app_user.dart';
import '../widgets/app_message.dart';

/// Muestra los datos propios y permite cambiar únicamente la contraseña.
class MyAccountPage extends StatefulWidget {
  const MyAccountPage({super.key, required this.user, required this.isDemo});

  final AppUser user;
  final bool isDemo;

  @override
  State<MyAccountPage> createState() => _MyAccountPageState();
}

class _MyAccountPageState extends State<MyAccountPage> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _saving = false;
  bool _showCurrent = false;
  bool _showNew = false;
  bool _showConfirm = false;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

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
              Icon(Icons.account_circle_outlined, color: Color(0xFF176B68), size: 24),
              SizedBox(width: 10),
              Expanded(child: Text('Datos de la cuenta', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF1D4052)))),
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
                Icon(Icons.password_outlined, color: Color(0xFF176B68), size: 22),
                SizedBox(width: 9),
                Expanded(child: Text('Cambiar contraseña', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF1D4052)))),
              ]),
              const SizedBox(height: 6),
              Text(widget.isDemo
                  ? 'El modo demostración utiliza cuentas simuladas. El cambio de contraseña está disponible al iniciar sesión con Firebase.'
                  : 'Ingresá tu contraseña actual y elegí una nueva. No se enviarán solicitudes por correo.',
                style: const TextStyle(fontSize: 12, color: Color(0xFF71818B), height: 1.5)),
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

  Widget _panel({required Widget child}) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE1E7EB))),
        child: child,
      );

  Widget _infoRow(IconData icon, String label, String value) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: const Color(0xFF176B68)),
        const SizedBox(width: 10),
        SizedBox(width: 125, child: Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF71818B)))),
        Expanded(child: Text(value.isEmpty ? 'No indicado' : value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF294959)))),
      ]);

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

  String _authError(FirebaseAuthException error) => switch (error.code) {
        'wrong-password' || 'invalid-credential' => 'La contraseña actual es incorrecta.',
        'requires-recent-login' => 'Volvé a iniciar sesión y repetí la operación.',
        'weak-password' => 'La contraseña es muy débil; utilizá al menos 8 caracteres.',
        'network-request-failed' => 'No se pudo conectar. Revisá tu conexión a Internet.',
        'operation-not-allowed' => 'El cambio de contraseña no está habilitado en Firebase Authentication.',
        _ => error.message ?? 'No se pudo actualizar la contraseña.',
      };

  void _showMessage(String message, {bool error = false}) {
    if (mounted) AppMessage.show(context, message, isError: error);
  }
}
