import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../core/app_theme.dart';
import '../core/email_validation.dart';
import '../models/app_user.dart';

/// Presenta la pantalla de inicio de sesión.
/// Permite ingresar credenciales y muestra los errores de autenticación.
/// Dirige a la persona usuaria al panel correspondiente a su rol.
class LoginPage extends StatefulWidget {
  /// Crea una instancia de LoginPage.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const LoginPage({super.key, required this.controller});

  final AppController controller;

  /// Crea el objeto que administra el estado del componente.
  /// Asocia la pantalla con la clase que controla sus cambios.
  /// Devuelve la instancia de estado que utilizará Flutter.
  @override
  State<LoginPage> createState() => _LoginPageState();
}

/// Controla los campos y el envío del inicio de sesión.
/// Gestiona la validación, la espera y los errores de autenticación.
/// Actualiza la pantalla según el resultado del acceso.
class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  UserRole _role = UserRole.declarant;
  bool _obscurePassword = true;

  /// Inicializa el estado del componente al crearse.
  /// Prepara los controladores y las consultas que necesita la pantalla.
  /// Deja el widget listo para cargar y mostrar los datos.
  @override
  void initState() {
    super.initState();
    // Solo rellenar credenciales de ejemplo en modo de demostración.
    // En Firebase, los campos deben comenzar vacíos.
    if (widget.controller.isDemo) {
      _emailController.text = _emailFor(_role);
      _passwordController.text = 'demo123';
    }
  }

  /// Libera los recursos utilizados por el componente.
  /// Cierra controladores y suscripciones que ya no se necesitan.
  /// Evita mantener recursos activos cuando se abandona la pantalla.
  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) {
    final isDemo = widget.controller.isDemo;
    return Scaffold(
      backgroundColor: AppPalette.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1050),
              child: LayoutBuilder(builder: (context, constraints) {
                final compact = constraints.maxWidth < 740;
                return Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: const [
                      BoxShadow(color: Color(0x160A2638), blurRadius: 34, offset: Offset(0, 14)),
                    ],
                  ),
                  child: Flex(
                    direction: compact ? Axis.vertical : Axis.horizontal,
                    children: [
                      Flexible(
                        flex: compact ? 0 : 5,
                        child: Container(
                          width: compact ? double.infinity : null,
                          constraints: compact ? const BoxConstraints(minHeight: 230) : const BoxConstraints(minHeight: 620),
                          padding: const EdgeInsets.all(32),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [AppPalette.ink, AppPalette.primary],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Container(
                                  width: 55,
                                  height: 55,
                                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(16)),
                                  child: const Icon(Icons.fact_check_outlined, color: Colors.white, size: 31),
                                ),
                                const SizedBox(height: 22),
                                const Text('DeclaraHorario', style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.7)),
                                const SizedBox(height: 10),
                                const Text(
                                  'Declaraciones juradas de horario y jornada de trabajo',
                                  style: TextStyle(color: Colors.white, fontSize: 17, height: 1.45, fontWeight: FontWeight.w500),
                                ),
                                const SizedBox(height: 14),
                                const Text('Universidad de Costa Rica · Plataforma multisedes', style: TextStyle(color: Colors.white70, height: 1.4)),
                              ]),
                              if (!compact) const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Divider(color: Colors.white24),
                                SizedBox(height: 10),
                                _FeatureLine(icon: Icons.schedule_outlined, text: 'Validación automática de horarios'),
                                SizedBox(height: 13),
                                _FeatureLine(icon: Icons.draw_outlined, text: 'Flujo de firmas y devoluciones'),
                                SizedBox(height: 13),
                                _FeatureLine(icon: Icons.history_outlined, text: 'Versiones e historial de auditoría'),
                              ]),
                            ],
                          ),
                        ),
                      ),
                      Flexible(
                        flex: compact ? 0 : 5,
                        child: Padding(
                          padding: EdgeInsets.all(compact ? 24 : 42),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text('Bienvenido', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppPalette.ink)),
                                const SizedBox(height: 7),
                                Text(isDemo ? 'Ingrese al modo de demostración para explorar el flujo completo.' : 'Ingrese con su cuenta institucional habilitada.', style: const TextStyle(color: AppPalette.muted, height: 1.5)),
                                const SizedBox(height: 26),
                                if (!isDemo) ...[
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AppPalette.primarySoft,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Icon(Icons.info_outline, color: AppPalette.primary, size: 18),
                                        SizedBox(width: 9),
                                        Expanded(
                                          child: Text(
                                            'La sede se obtiene del perfil asignado por la administración. No se elige desde el inicio de sesión.',
                                            style: TextStyle(color: AppPalette.primary, fontSize: 12, height: 1.45),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 15),
                                ],
                                if (isDemo) ...[
                                  const Text('Rol de demostración', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppPalette.ink)),
                                  const SizedBox(height: 8),
                                  DropdownButtonFormField<UserRole>(
                                    value: _role,
                                    decoration: const InputDecoration(border: OutlineInputBorder(), prefixIcon: Icon(Icons.badge_outlined)),
                                    items: UserRole.values.map((role) => DropdownMenuItem(value: role, child: Text(role.label))).toList(),
                                    onChanged: (value) => setState(() {
                                      _role = value ?? UserRole.declarant;
                                      _emailController.text = _emailFor(_role);
                                    }),
                                  ),
                                  const SizedBox(height: 15),
                                ],
                                TextFormField(
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  decoration: const InputDecoration(labelText: 'Correo electrónico', prefixIcon: Icon(Icons.mail_outline), border: OutlineInputBorder()),
                                  validator: validateLoginEmail,
                                ),
                                const SizedBox(height: 15),
                                TextFormField(
                                  controller: _passwordController,
                                  obscureText: _obscurePassword,
                                  decoration: InputDecoration(
                                    labelText: 'Contraseña',
                                    prefixIcon: const Icon(Icons.lock_outline),
                                    border: const OutlineInputBorder(),
                                    suffixIcon: IconButton(
                                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                      icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                    ),
                                  ),
                                  validator: (value) => value == null || value.isEmpty ? 'Digite la contraseña.' : null,
                                  onFieldSubmitted: (_) => _login(),
                                ),
                                if (isDemo) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(color: AppPalette.primarySoft, borderRadius: BorderRadius.circular(10)),
                                    child: const Text('Modo local: contraseña demo123. Los datos se guardan en este navegador.', style: TextStyle(color: AppPalette.primary, fontSize: 12, height: 1.45)),
                                  ),
                                ],
                                if (widget.controller.errorMessage != null) ...[
                                  const SizedBox(height: 14),
                                  Text(widget.controller.errorMessage!, style: const TextStyle(color: AppPalette.danger)),
                                ],
                                const SizedBox(height: 22),
                                SizedBox(
                                  width: double.infinity,
                                  height: 50,
                                  child: FilledButton.icon(
                                    onPressed: widget.controller.busy ? null : _login,
                                    icon: widget.controller.busy
                                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                        : const Icon(Icons.login),
                                    label: Text(widget.controller.busy ? 'Ingresando...' : 'Entrar al sistema'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }

  /// Gestiona la operación login.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    await widget.controller.signIn(
      _emailController.text,
      _passwordController.text,
      _role,
    );
  }

  /// Gestiona la operación email For.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  String _emailFor(UserRole role) => switch (role) {
        UserRole.declarant => 'declarante@ucr.ac.cr',
        UserRole.supervisor => 'superior@ucr.ac.cr',
        UserRole.hr => 'rrhh@ucr.ac.cr',
        UserRole.admin => 'admin@ucr.ac.cr',
      };
}

/// Muestra una característica de la aplicación con su icono.
/// Relaciona un símbolo con una descripción breve.
/// Mantiene consistente la presentación de la pantalla de acceso.
class _FeatureLine extends StatelessWidget {
  /// Crea una instancia de _FeatureLine.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const _FeatureLine({required this.icon, required this.text});
  final IconData icon;
  final String text;

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 19, color: Colors.white70),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(color: Colors.white70))),
      ]);
}
