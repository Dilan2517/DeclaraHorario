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
  /// Recibe el controlador que administra la autenticación.
  /// Mantiene la pantalla conectada con el flujo existente del sistema.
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
  /// Prepara los controladores y las credenciales de demostración.
  /// En el modo Firebase mantiene los campos vacíos.
  @override
  void initState() {
    super.initState();
    if (widget.controller.isDemo) {
      _emailController.text = _emailFor(_role);
      _passwordController.text = 'demo123';
    }
  }

  /// Libera los recursos utilizados por el componente.
  /// Cierra los controladores de texto de la pantalla.
  /// Evita mantener recursos activos al abandonar el inicio de sesión.
  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Construye la interfaz visual del componente.
  /// Adapta la distribución para pantallas grandes y dispositivos móviles.
  /// Mantiene intacto el formulario y el proceso de autenticación.
  @override
  Widget build(BuildContext context) {
    final isDemo = widget.controller.isDemo;

    return Scaffold(
      backgroundColor: AppPalette.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            // En escritorio, la tarjeta utiliza la altura disponible de la ventana.
            // Así se evita que el login requiera desplazamiento vertical innecesario.
            final desktop =
                viewport.maxWidth >= 900 && viewport.maxHeight >= 600;

            if (desktop) {
              final cardHeight =
                  (viewport.maxHeight - 24).clamp(520.0, 690.0).toDouble();
              final horizontalPadding = viewport.maxWidth < 1100 ? 16.0 : 28.0;

              return Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: 12,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1160),
                    child: SizedBox(
                      height: cardHeight,
                      child: Container(
                        width: double.infinity,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: AppPalette.surface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: AppPalette.border),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x160E3854),
                              blurRadius: 36,
                              offset: Offset(0, 16),
                            ),
                          ],
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 11,
                              child: _buildPhotoPanel(
                                compact: false,
                                height: cardHeight,
                              ),
                            ),
                            Expanded(
                              flex: 10,
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: viewport.maxWidth < 1100 ? 24 : 36,
                                  vertical: 18,
                                ),
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 430,
                                    ),
                                    child: _buildLoginForm(isDemo),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }

            // En pantallas pequeñas o ventanas muy bajas se conserva el
            // desplazamiento para que ningún campo o botón quede recortado.
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 16,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Container(
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AppPalette.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppPalette.border),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x160E3854),
                          blurRadius: 28,
                          offset: Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildPhotoPanel(compact: true),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                          child: _buildLoginForm(isDemo),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Construye el panel institucional de la pantalla de acceso.
  /// Utiliza una fotografía pública de la UCR con una capa de contraste.
  /// Si la imagen no carga, conserva un fondo institucional como alternativa.
  Widget _buildPhotoPanel({required bool compact, double? height}) {
    const campusPhoto =
        'https://www.ucr.ac.cr/medios/fotos/2021/foto-1-aniversario-80-facultad-ingenieria619c1cdc65246.jpg';

    return SizedBox(
      height: height ?? (compact ? 220 : 690),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.network(
            campusPhoto,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Container(
              color: AppPalette.primaryDark,
              alignment: Alignment.center,
              child: Icon(
                Icons.account_balance_outlined,
                size: compact ? 76 : 118,
                color: Colors.white.withValues(alpha: 0.18),
              ),
            ),
          ),
          Container(color: const Color(0xB8003F70)),
          Padding(
            padding: EdgeInsets.all(compact ? 24 : 42),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.32),
                        ),
                      ),
                      child: const Icon(
                        Icons.fact_check_outlined,
                        color: Colors.white,
                        size: 27,
                      ),
                    ),
                    const SizedBox(width: 13),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'UNIVERSIDAD DE COSTA RICA',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.15,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Plataforma institucional',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  'DeclaraHorario',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 28 : 39,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 13),
                Text(
                  'Gestión de declaraciones juradas de horario y jornada laboral.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 14 : 17,
                    height: 1.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(height: 30),
                  const _FeatureLine(
                    icon: Icons.calendar_month_outlined,
                    text: 'Validación y consulta de horarios',
                  ),
                  const SizedBox(height: 15),
                  const _FeatureLine(
                    icon: Icons.draw_outlined,
                    text: 'Flujo de revisión y firmas institucionales',
                  ),
                  const SizedBox(height: 15),
                  const _FeatureLine(
                    icon: Icons.history_outlined,
                    text: 'Seguimiento e historial de cada declaración',
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppPalette.accent,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'UCR · Servicio universitario',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  const SizedBox(height: 13),
                  const Text(
                    'Acceso para personal autorizado',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Construye el formulario de autenticación de la persona usuaria.
  /// Conserva la selección de rol únicamente para el modo de demostración.
  /// Valida los campos y solicita el ingreso al controlador existente.
  Widget _buildLoginForm(bool isDemo) => Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppPalette.primarySoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'ACCESO SEGURO',
                style: TextStyle(
                  color: AppPalette.primary,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Bienvenido',
              style: TextStyle(
                fontSize: 29,
                fontWeight: FontWeight.w800,
                color: AppPalette.ink,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isDemo
                  ? 'Ingrese al modo de demostración para explorar las funciones del sistema.'
                  : 'Utilice su cuenta institucional habilitada para continuar.',
              style: const TextStyle(
                color: AppPalette.muted,
                fontSize: 13,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 25),
            if (!isDemo) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: AppPalette.primarySoft,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: const Color(0xFFD5EAF5)),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: AppPalette.primary,
                      size: 19,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'La sede se obtiene del perfil asignado por la administración. No se selecciona desde el inicio de sesión.',
                        style: TextStyle(
                          color: AppPalette.primaryDark,
                          fontSize: 11.5,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],
            if (isDemo) ...[
              const Text(
                'Rol de demostración',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppPalette.ink,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<UserRole>(
                value: _role,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                items: UserRole.values
                    .map(
                      (role) => DropdownMenuItem(
                        value: role,
                        child: Text(role.label),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() {
                  _role = value ?? UserRole.declarant;
                  _emailController.text = _emailFor(_role);
                }),
              ),
              const SizedBox(height: 17),
            ],
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Correo electrónico',
                prefixIcon: Icon(Icons.mail_outline_rounded),
              ),
              validator: validateLoginEmail,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Contraseña',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? 'Mostrar contraseña'
                      : 'Ocultar contraseña',
                  onPressed: () => setState(
                    () => _obscurePassword = !_obscurePassword,
                  ),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) => value == null || value.isEmpty
                  ? 'Digite la contraseña.'
                  : null,
              onFieldSubmitted: (_) => _login(),
            ),
            if (isDemo) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppPalette.border),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.lightbulb_outline_rounded,
                      color: AppPalette.warning,
                      size: 18,
                    ),
                    SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'Modo local: contraseña demo123. Los datos se guardan en este navegador.',
                        style: TextStyle(
                          color: AppPalette.text,
                          fontSize: 11,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (widget.controller.errorMessage != null) ...[
              const SizedBox(height: 15),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppPalette.dangerSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFF0D1CF)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: AppPalette.danger,
                      size: 18,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        widget.controller.errorMessage!,
                        style: const TextStyle(
                          color: AppPalette.danger,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: widget.controller.busy ? null : _login,
                icon: widget.controller.busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.arrow_forward_rounded, size: 19),
                label: Text(
                  widget.controller.busy ? 'Ingresando...' : 'Ingresar al sistema',
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Divider(height: 1),
            const SizedBox(height: 14),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  color: AppPalette.muted,
                  size: 15,
                ),
                SizedBox(width: 7),
                Text(
                  'Acceso exclusivo para personal autorizado',
                  style: TextStyle(
                    color: AppPalette.muted,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ],
        ),
      );

  /// Gestiona la operación de inicio de sesión.
  /// Valida el formulario y envía las credenciales al controlador.
  /// Conserva el mismo punto de entrada de autenticación del sistema.
  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    await widget.controller.signIn(
      _emailController.text,
      _passwordController.text,
      _role,
    );
  }

  /// Obtiene el correo de ejemplo correspondiente al rol seleccionado.
  /// Mantiene las cuentas de demostración utilizadas por el proyecto.
  /// Devuelve la dirección que se muestra en el campo de correo.
  String _emailFor(UserRole role) => switch (role) {
        UserRole.declarant => 'declarante@ucr.ac.cr',
        UserRole.supervisor => 'superior@ucr.ac.cr',
        UserRole.hr => 'rrhh@ucr.ac.cr',
        UserRole.admin => 'admin@ucr.ac.cr',
      };
}

/// Muestra una característica de la aplicación con su icono.
/// Relaciona un símbolo con una descripción breve.
/// Mantiene consistente la presentación del panel institucional.
class _FeatureLine extends StatelessWidget {
  /// Crea una instancia de _FeatureLine.
  /// Recibe el icono y el texto descriptivo de la característica.
  /// Permite reutilizar el mismo formato dentro del panel de acceso.
  const _FeatureLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  /// Construye la interfaz visual del componente.
  /// Organiza el icono y el texto en una fila adaptable.
  /// Devuelve el widget que Flutter presenta en el panel institucional.
  @override
  Widget build(BuildContext context) => Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 17, color: Colors.white),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      );
}
