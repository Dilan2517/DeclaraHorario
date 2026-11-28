import 'package:flutter/material.dart';

import '../controllers/app_controller.dart';
import '../core/app_theme.dart';
import '../core/status_labels.dart';
import '../models/app_user.dart';
import '../models/declaration.dart';
import '../widgets/app_message.dart';
import 'classrooms_page.dart';
import 'personal_schedule_panel.dart';
import 'declaration_detail_dialog.dart';
import 'declaration_form_page.dart';
import 'my_account_page.dart';
import 'admin_management_panel.dart';
import 'teaching_assignments_page.dart';
import 'assigned_declaration_page.dart';

/// Define la estructura principal de navegación de DeclaraHorario.
/// Conecta el menú, el resumen, las declaraciones y las funciones por rol.
/// Presenta el contenido correspondiente a la sesión activa.
class AppShell extends StatefulWidget {
  /// Crea una instancia de AppShell.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const AppShell({super.key, required this.controller});

  final AppController controller;

  /// Crea el objeto que administra el estado del componente.
  /// Asocia la pantalla con la clase que controla sus cambios.
  /// Devuelve la instancia de estado que utilizará Flutter.
  @override
  State<AppShell> createState() => _AppShellState();
}

/// Controla el estado de navegación y administración del panel principal.
/// Gestiona búsqueda, período, unidades y acciones disponibles.
/// Actualiza la pantalla según los cambios del controlador.
class _AppShellState extends State<AppShell> {
  String _section = 'Resumen';
  String _search = '';
  /// Obtiene el valor calculado de controller.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  AppController get controller => widget.controller;
  /// Obtiene el valor calculado de currentUser.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  AppUser get currentUser => controller.user!;

  /// Obtiene el valor calculado de _navigationItems.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  List<String> get _navigationItems {
    final items = <String>['Resumen', 'Declaraciones'];
    if (currentUser.role == UserRole.supervisor) items.addAll(['Nueva declaración', 'Bandeja de revisión', 'Solicitudes de aula']);
    if (currentUser.role == UserRole.declarant) items.add('Solicitar aula');
    if (currentUser.role == UserRole.hr) items.add('Recepción RR. HH.');
    if (currentUser.role == UserRole.admin) items.addAll(['Administración', 'Auditoría']);
    items.add('Aulas');
    items.add('Mi cuenta');
    return items;
  }

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final wide = MediaQuery.of(context).size.width >= 900;
        final items = _navigationItems;
        if (!items.contains(_section)) _section = 'Resumen';

        return Scaffold(
          backgroundColor: AppPalette.background,
          drawer: wide ? null : Drawer(backgroundColor: AppPalette.primaryDark, child: _buildNavigationList(items)),
          appBar: AppBar(
            backgroundColor: AppPalette.primary,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            toolbarHeight: 76,
            leading: wide
                ? null
                : Builder(
                    builder: (context) => IconButton(
                      tooltip: 'Abrir menú',
                      icon: const Icon(Icons.menu_rounded),
                      onPressed: () => Scaffold.of(context).openDrawer(),
                    ),
                  ),
            title: wide
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'DECLARAHORARIO · UCR',
                        style: TextStyle(
                          color: Color(0xFFD8F3FC),
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _section,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Color(0x2AFFFFFF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.fact_check_outlined,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 9),
                      const Text(
                        'DeclaraHorario',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                    ],
                  ),
            actions: [
              if (controller.isDemo)
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.warningSoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'DEMOSTRACIÓN',
                      style: TextStyle(
                        color: AppPalette.primaryDark,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 12),
              PopupMenuButton<String>(
                tooltip: 'Cuenta y sesión',
                onSelected: (value) async {
                  if (value == 'logout') await controller.signOut();
                  if (value == 'refresh') await controller.refresh();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'refresh',
                    child: ListTile(
                      leading: Icon(Icons.refresh_rounded),
                      title: Text('Actualizar'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'logout',
                    child: ListTile(
                      leading: Icon(Icons.logout_rounded),
                      title: Text('Cerrar sesión'),
                    ),
                  ),
                ],
                child: Container(
                  margin: const EdgeInsets.only(left: 6, right: 16, top: 10, bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0x1FFFFFFF),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: const Color(0x55FFFFFF)),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: Colors.white,
                        child: Text(
                          currentUser.name.isEmpty
                              ? 'U'
                              : currentUser.name.substring(0, 1).toUpperCase(),
                          style: const TextStyle(
                            color: AppPalette.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (MediaQuery.of(context).size.width > 760) ...[
                        const SizedBox(width: 9),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              currentUser.name,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${currentUser.role.label} · ${currentUser.campusName.isEmpty ? currentUser.unit : currentUser.campusName}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: Color(0xFFD8F3FC),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 7),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: Colors.white,
                          size: 19,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          body: Row(
            children: [
              if (wide)
                Container(
                  width: 254,
                  decoration: const BoxDecoration(
                    color: AppPalette.primaryDark,
                    border: Border(
                      right: BorderSide(color: Color(0xFF1D638D)),
                    ),
                  ),
                  child: _buildNavigationList(items),
                ),
              Expanded(child: _buildMainContent()),
            ],
          ),
        );
      },
    );
  }

  /// Construye la navegación principal según el rol de la sesión.
  /// Resalta la sección activa y mantiene accesos con desplazamiento vertical.
  /// Permite cambiar de sección sin alterar los permisos existentes.
  Widget _buildNavigationList(List<String> items) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 23, 20, 20),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppPalette.secondary,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.fact_check_outlined,
                    color: Colors.white,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 11),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'DeclaraHorario',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Universidad de Costa Rica',
                        style: TextStyle(
                          color: const Color(0xFFBBD0E0),
                          fontSize: 9.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(21, 0, 18, 10),
            child: Text(
              'ESPACIO DE TRABAJO',
              style: TextStyle(
                color: const Color(0xFF9FB8CB),
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: items.map((item) {
                final selected = item == _section;
                final icon = switch (item) {
                  'Resumen' => Icons.grid_view_rounded,
                  'Declaraciones' => Icons.description_outlined,
                  'Nueva declaración' => Icons.post_add_outlined,
                  'Solicitar aula' => Icons.meeting_room_outlined,
                  'Solicitudes de aula' => Icons.meeting_room_outlined,
                  'Bandeja de revisión' => Icons.rate_review_outlined,
                  'Recepción RR. HH.' => Icons.inbox_outlined,
                  'Administración' => Icons.settings_outlined,
                  'Usuarios' => Icons.people_alt_outlined,
                  'Sedes' => Icons.account_balance_outlined,
                  'Auditoría' => Icons.manage_search_outlined,
                  'Mi cuenta' => Icons.account_circle_outlined,
                  'Aulas' => Icons.meeting_room_outlined,
                  _ => Icons.circle_outlined,
                };

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Material(
                    color: selected
                        ? const Color(0xFF006EAD)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        setState(() => _section = item);
                        if (MediaQuery.of(context).size.width < 900 &&
                            Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: 3,
                              height: 25,
                              decoration: BoxDecoration(
                                color: selected
                                    ? Colors.white
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                            const SizedBox(width: 9),
                            Icon(
                              icon,
                              size: 19,
                              color: selected
                                  ? Colors.white
                                  : const Color(0xFFBBD0E0),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: selected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: selected
                                      ? Colors.white
                                      : const Color(0xFFD5E2EC),
                                ),
                              ),
                            ),
                            if (selected)
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(15),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF204563),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF416681)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    color: AppPalette.accent,
                    size: 19,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Seguimiento transparente',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Cada actuación queda registrada en la auditoría.',
                          style: TextStyle(
                            fontSize: 10,
                            color: const Color(0xFFBBD0E0),
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );

  /// Gestiona la operación build Main Content.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _buildMainContent() {
    final declarations = _filteredDeclarations();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1540),
        child: ListView(
      padding: EdgeInsets.symmetric(
        horizontal: MediaQuery.of(context).size.width < 600 ? 16 : 30,
        vertical: MediaQuery.of(context).size.width < 600 ? 18 : 28,
      ),
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final canCreate = false && currentUser.role == UserRole.declarant &&
                _section != 'Auditoría' &&
                _section != 'Mi cuenta' &&
                _section != 'Aulas';
            final heading = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'UNIVERSIDAD DE COSTA RICA  /  DECLARAHORARIO',
                  style: TextStyle(
                    color: AppPalette.primary,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  _section,
                  style: const TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.ink,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _subtitle(),
                  style: const TextStyle(
                    color: AppPalette.muted,
                    fontSize: 12.5,
                    height: 1.5,
                  ),
                ),
              ],
            );
            final action = FilledButton.icon(
              onPressed: controller.periodActive ? _createDeclaration : null,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Nueva declaración'),
            );

            final headerContent = constraints.maxWidth < 620
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      heading,
                      if (canCreate) ...[
                        const SizedBox(height: 15),
                        action,
                      ],
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: heading),
                      if (canCreate) action,
                    ],
                  );
            return Container(
              padding: EdgeInsets.all(constraints.maxWidth < 620 ? 17 : 23),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFDCECF8), Color(0xFFEEF6FB)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(19),
                border: Border.all(color: const Color(0xFF9FC4DD), width: 1.2),
                boxShadow: const [
                  BoxShadow(color: Color(0x180D4772), blurRadius: 20, offset: Offset(0, 7)),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 76,
                    decoration: BoxDecoration(
                      color: AppPalette.secondary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: headerContent),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 24),
        if (_section == 'Resumen') ...[
          if (currentUser.role == UserRole.declarant)
            _summaryCards(),
          if (currentUser.role == UserRole.declarant) ...[
            const SizedBox(height: 18),
            PersonalSchedulePanel(
              repository: controller.repository,
              declarations: controller.declarations,
              currentUser: currentUser,
            ),
          ],
          if (currentUser.role != UserRole.declarant) _summaryCards(),
        ],
        if (_section == 'Auditoría') _auditSummary(),
        if (_section == 'Mi cuenta')
          MyAccountPage(user: currentUser, isDemo: controller.isDemo),
        if (_section == 'Aulas')
          ClassroomsPage(repository: controller.repository, currentUser: currentUser),
        if (_section == 'Nueva declaración' && currentUser.role == UserRole.supervisor)
          AssignedDeclarationPage(repository: controller.repository, currentUser: currentUser, controller: controller),
        if ((_section == 'Solicitar aula' && currentUser.role == UserRole.declarant) ||
            (_section == 'Solicitudes de aula' && currentUser.role == UserRole.supervisor))
          TeachingAssignmentsPage(repository: controller.repository, currentUser: currentUser, controller: controller),
        if (_section == 'Administración')
          AdminManagementPanel(
            repository: controller.repository,
            currentUser: currentUser,
            isDemo: controller.isDemo,
            currentUid: currentUser.uid,
          ),
        if (_section == 'Declaraciones' || _section == 'Bandeja de revisión' || _section == 'Recepción RR. HH.') ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                onChanged: (value) => setState(() => _search = value.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: 'Buscar por nombre, unidad, estado o institución...',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: AppPalette.surface,
                  isDense: false,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppPalette.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppPalette.border)),
                ),
              ),
            ),
            const SizedBox(width: 12),
            IconButton.filledTonal(tooltip: 'Actualizar', onPressed: controller.refresh, icon: const Icon(Icons.refresh)),
          ]),
          const SizedBox(height: 14),
          if (declarations.isEmpty)
            _emptyState()
          else
            ...declarations.map(_declarationCard),
        ],
      ],
        ),
      ),
    );
  }

  /// Gestiona la operación summary Cards.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _summaryCards() {
    final all = controller.declarations;
    late final List<_MetricData> cards;
    switch (currentUser.role) {
      case UserRole.declarant:
        cards = [
          _MetricData('Mis declaraciones', '${all.length}', Icons.description_outlined, AppPalette.primary),
          _MetricData('Borradores', '${all.where((item) => item.state == 'BORRADOR').length}', Icons.edit_note_outlined, AppPalette.warning),
          _MetricData('Devueltas', '${all.where((item) => item.state == 'DEVUELTA').length}', Icons.assignment_return_outlined, AppPalette.danger),
          _MetricData('Pendientes de firma', '${all.where((item) => ['VALIDADA', 'PENDIENTE_FIRMA_DECLARANTE'].contains(item.state)).length}', Icons.draw_outlined, AppPalette.info),
          _MetricData('Finalizadas', '${all.where((item) => item.state == 'FINALIZADA').length}', Icons.check_circle_outline, AppPalette.success),
        ];
      case UserRole.supervisor:
        cards = [
          _MetricData('Asignadas a mí', '${all.length}', Icons.description_outlined, AppPalette.primary),
          _MetricData('Pendientes de revisión', '${all.where((item) => item.state == 'PENDIENTE_FIRMA_SUPERIOR').length}', Icons.rate_review_outlined, AppPalette.info),
          _MetricData('Aprobadas por mí', '${all.where((item) => ['FIRMADA_POR_SUPERIOR', 'ENVIADA_A_RRHH'].contains(item.state)).length}', Icons.verified_outlined, AppPalette.success),
        ];
      case UserRole.hr:
        cards = [
          _MetricData('Enviadas a RR. HH.', '${all.where((item) => item.state == 'ENVIADA_A_RRHH').length}', Icons.inbox_outlined, AppPalette.info),
          _MetricData('Recibidas', '${all.where((item) => item.state == 'RECIBIDA_RRHH').length}', Icons.move_to_inbox_outlined, AppPalette.warning),
          _MetricData('Finalizadas', '${all.where((item) => item.state == 'FINALIZADA').length}', Icons.check_circle_outline, AppPalette.success),
        ];
      case UserRole.admin:
        cards = [
          _MetricData('Trámites del sistema', '${all.length}', Icons.description_outlined, AppPalette.primary),
          _MetricData('Borradores', '${all.where((item) => item.state == 'BORRADOR').length}', Icons.edit_note_outlined, AppPalette.warning),
          _MetricData('En revisión', '${all.where((item) => item.state == 'PENDIENTE_FIRMA_SUPERIOR').length}', Icons.rate_review_outlined, AppPalette.info),
          _MetricData('Devueltas', '${all.where((item) => item.state == 'DEVUELTA').length}', Icons.assignment_return_outlined, AppPalette.danger),
          _MetricData('Finalizadas', '${all.where((item) => item.state == 'FINALIZADA').length}', Icons.check_circle_outline, AppPalette.success),
        ];
    }
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth > 1100 ? (cards.length < 5 ? cards.length : 5) : constraints.maxWidth > 650 ? (cards.length < 3 ? cards.length : 3) : (cards.length < 2 ? cards.length : 2);
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: cards.map((card) => SizedBox(
          width: (constraints.maxWidth - (columns - 1) * 12) / columns,
          child: Container(
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              color: AppPalette.surface,
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: AppPalette.border),
              boxShadow: const [
                BoxShadow(color: Color(0x090E3854), blurRadius: 18, offset: Offset(0, 5)),
              ],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 37, height: 37, decoration: BoxDecoration(color: card.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(11)), child: Icon(card.icon, color: card.color, size: 20)),
                const Spacer(),
                const Icon(Icons.more_horiz, color: AppPalette.muted),
              ]),
              const SizedBox(height: 16),
              Text(card.value, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: AppPalette.ink)),
              const SizedBox(height: 3),
              Text(card.label, style: const TextStyle(color: AppPalette.muted, fontSize: 11.5)),
            ]),
          ),
        )).toList(),
      );
    });
  }

  /// Gestiona la operación audit Summary.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _auditSummary() {
    final events = controller.declarations.expand((item) => item.events).toList()
      ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppPalette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppPalette.border),
        boxShadow: const [
          BoxShadow(color: Color(0x100D3150), blurRadius: 22, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppPalette.primarySoft,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.history_rounded, color: AppPalette.primary),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Actividad reciente', style: TextStyle(fontWeight: FontWeight.w800, color: AppPalette.ink, fontSize: 16)),
                    SizedBox(height: 3),
                    Text('Registro cronológico de las acciones de los trámites.', style: TextStyle(color: AppPalette.muted, fontSize: 11.5)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: AppPalette.primarySoft, borderRadius: BorderRadius.circular(18)),
                child: Text('${events.length} eventos', style: const TextStyle(color: AppPalette.primaryDark, fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (events.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: Text('Todavía no hay eventos registrados.', style: TextStyle(color: AppPalette.muted))),
            ),
          ...events.take(30).map((event) => Container(
            margin: const EdgeInsets.only(bottom: 9),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: AppPalette.surfaceAlt,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppPalette.border),
            ),
            child: LayoutBuilder(builder: (context, constraints) {
              final transition = DeclarationStatusTransition(
                previousState: event.previousState,
                newState: event.newState,
                compact: true,
              );
              final details = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: AppPalette.primarySoft, borderRadius: BorderRadius.circular(11)),
                    child: const Icon(Icons.assignment_turned_in_outlined, color: AppPalette.primary, size: 18),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(event.event, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppPalette.ink)),
                        const SizedBox(height: 4),
                        Text('${event.userName} · ${_dateLabel(event.dateTime)} · Versión ${event.version}', style: const TextStyle(fontSize: 10.5, color: AppPalette.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ],
              );
              if (constraints.maxWidth < 720) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [details, if (event.previousState.isNotEmpty || event.newState.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Padding(padding: const EdgeInsets.only(left: 45), child: transition),
                  ]],
                );
              }
              return Row(children: [
                Expanded(child: details),
                const SizedBox(width: 14),
                Flexible(flex: 0, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300), child: transition)),
              ]);
            }),
          )),
        ],
      ),
    );
  }

  /// Filtra las declaraciones según búsqueda y condiciones actuales.
  /// Considera los textos, estados y permisos del usuario.
  /// Devuelve los trámites que deben aparecer en la lista.
  List<Declaration> _filteredDeclarations() {
    Iterable<Declaration> items = controller.declarations;
    if (_section == 'Bandeja de revisión') {
      items = items.where((item) => item.state == 'PENDIENTE_FIRMA_SUPERIOR');
    } else if (_section == 'Recepción RR. HH.') {
      items = items.where((item) => ['ENVIADA_A_RRHH', 'RECIBIDA_RRHH', 'FINALIZADA'].contains(item.state));
    }
    if (_search.isNotEmpty) {
      items = items.where((item) {
        final text = [
          item.ownerName,
          item.unit,
          StatusLabels.forState(item.state),
          item.state,
          item.identification,
          ...item.appointments.expand((entry) => [entry.workplace, entry.position, entry.courseCode, entry.courseName]),
        ].join(' ').toLowerCase();
        return text.contains(_search);
      });
    }
    return items.toList();
  }

  /// Construye la tarjeta de resumen de una declaración.
  /// Muestra datos básicos, estado y acciones autorizadas.
  /// Permite abrir el detalle del trámite seleccionado.
  Widget _declarationCard(Declaration declaration) {
    final title = declaration.appointments.isEmpty
        ? 'Declaración de ${declaration.ownerName}'
        : (declaration.appointments.first.courseCode.isNotEmpty
            ? '${declaration.appointments.first.courseCode} · ${declaration.appointments.first.courseName}'
            : declaration.appointments.first.workplace);
    final observationLabel = declaration.state == 'RECHAZADA_POR_DECLARANTE' ? 'Motivo del rechazo' : 'Observación pendiente';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppPalette.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppPalette.border),
        boxShadow: const [
          BoxShadow(color: Color(0x080E3854), blurRadius: 16, offset: Offset(0, 4)),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: () => _openDetail(declaration),
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 42, height: 42, decoration: BoxDecoration(color: AppPalette.primarySoft, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.description_outlined, color: AppPalette.primary)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppPalette.ink)),
                const SizedBox(height: 4),
                Text('${declaration.ownerName} · ${declaration.appointments.isEmpty ? declaration.unit : declaration.appointments.first.workplace}', style: const TextStyle(color: AppPalette.muted, fontSize: 11.5)),
              ])),
              DeclarationStatusChip(state: declaration.state, compact: true),
            ]),
            const SizedBox(height: 15),
            Wrap(spacing: 18, runSpacing: 8, children: [
              _metadata(Icons.tag, 'Versión ${declaration.version}'),
              _metadata(Icons.calendar_today_outlined, _dateLabel(declaration.updatedAt)),
              _metadata(Icons.person_outline, declaration.currentResponsible),
              _metadata(Icons.business_outlined, '${declaration.appointments.length} nombramiento(s)'),
            ]),
            if (declaration.returnObservation.isNotEmpty && ['DEVUELTA', 'RECHAZADA_POR_DECLARANTE'].contains(declaration.state)) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: AppPalette.warningSoft, borderRadius: BorderRadius.circular(9)),
                child: Text('$observationLabel: ${declaration.returnObservation}', style: const TextStyle(color: AppPalette.warning, fontSize: 11.5)),
              ),
            ],
            const SizedBox(height: 11),
            if (currentUser.role == UserRole.declarant && declaration.state == 'PENDIENTE_ACEPTACION')
              Align(alignment: Alignment.centerRight, child: Wrap(spacing: 8, children: [
                TextButton(onPressed: () => _rejectAssignedDeclaration(declaration), child: const Text('Rechazar')),
                FilledButton.icon(onPressed: () => _acceptAssignedDeclaration(declaration), icon: const Icon(Icons.check, size: 16), label: const Text('Aceptar declaración')),
              ]))
            else
              Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => _openDetail(declaration), icon: const Icon(Icons.open_in_new, size: 16), label: const Text('Ver trámite'))),
          ]),
        ),
      ),
    );
  }

  /// Construye los datos complementarios que acompañan una declaración.
  /// Presenta información como versión, fecha, rol o nombramientos.
  /// Devuelve el conjunto visual que acompaña la tarjeta.
  Widget _metadata(IconData icon, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: AppPalette.muted),
        const SizedBox(width: 5),
        Text(text, style: const TextStyle(color: AppPalette.muted, fontSize: 10.5)),
      ]);

  /// Muestra una explicación cuando no hay datos para presentar.
  /// Adapta el mensaje al contenido que falta o al filtro aplicado.
  /// Ayuda a entender por qué la sección está vacía.
  Widget _emptyState() => Container(
        padding: const EdgeInsets.symmetric(vertical: 45, horizontal: 20),
        decoration: BoxDecoration(
          color: AppPalette.surface,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: AppPalette.border),
        ),
        child: Column(children: [
          Container(width: 65, height: 65, decoration: const BoxDecoration(color: AppPalette.primarySoft, shape: BoxShape.circle), child: const Icon(Icons.inbox_outlined, size: 31, color: AppPalette.primary)),
          const SizedBox(height: 15),
          const Text('No hay declaraciones para mostrar', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppPalette.ink)),
          const SizedBox(height: 6),
          const Text('Cuando existan trámites asociados a esta sección, aparecerán aquí.', style: TextStyle(color: AppPalette.muted, fontSize: 12), textAlign: TextAlign.center),
        ]),
      );

  /// Construye el texto secundario de una sección.
  /// Combina los datos necesarios para explicar el contenido mostrado.
  /// Devuelve una descripción breve para la interfaz.
  String _subtitle() => switch (_section) {
        'Resumen' => currentUser.role == UserRole.declarant ? 'Consulte su horario semanal y cambie de período académico.' : 'Vista general del estado de los trámites y las tareas pendientes.',
        'Declaraciones' => currentUser.role == UserRole.declarant ? 'Consulte, complete y dé seguimiento a sus trámites.' : 'Consulte los trámites disponibles para su rol.',
        'Nueva declaración' => 'Cree declaraciones con cursos, aulas y horarios para los profesores de su sede.',
        'Solicitar aula' => 'Solicite un aula para tutorías, reuniones, exámenes u otras actividades.',
        'Solicitudes de aula' => 'Revise las solicitudes especiales de aulas de su sede.',
        'Bandeja de revisión' => 'Revise las declaraciones asignadas, apruebe o devuelva con una observación.',
        'Recepción RR. HH.' => 'Registre la recepción administrativa y cierre los trámites aprobados.',
        'Administración' => 'Gestione ciclos, unidades, sedes, usuarios, aulas y cursos desde un solo espacio.',
        'Auditoría' => 'Historial cronológico de las acciones registradas en los trámites visibles.',
        'Mi cuenta' => 'Consulte sus datos y cambie su contraseña de acceso.',
        'Aulas' => currentUser.role == UserRole.admin ? 'Administre el catálogo y consulte la agenda semanal de cada aula.' : 'Consulte la agenda semanal y la disponibilidad de las aulas de su sede.',
        _ => '',
      };

  /// Abre el formulario para crear una declaración en una ventana superpuesta.
  /// Conserva la página de declaraciones detrás del formulario.
  /// Cierra la ventana únicamente al cancelar o completar el guardado.
  Future<void> _createDeclaration() async {
    final screenSize = MediaQuery.of(context).size;
    final dialogWidth = (screenSize.width - (screenSize.width < 650 ? 16 : 48))
        .clamp(280.0, 1040.0);
    final dialogHeight = (screenSize.height - 32).clamp(320.0, 920.0);

    final declaration = await showDialog<Declaration>(
      context: context,
      barrierDismissible: false,
      useSafeArea: true,
      builder: (_) => Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: screenSize.width < 650 ? 8 : 24,
          vertical: 12,
        ),
        backgroundColor: AppPalette.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        child: SizedBox(
          width: dialogWidth.toDouble(),
          height: dialogHeight.toDouble(),
          child: DeclarationFormPage(
            initialUser: currentUser,
            repository: controller.repository,
            onSave: controller.createDeclaration,
          ),
        ),
      ),
    );

    if (declaration == null || !mounted) return;
    _showMessage('Declaración creada.');
  }

  Future<void> _acceptAssignedDeclaration(Declaration declaration) async {
    try {
      await controller.acceptAssignedDeclaration(declaration);
      if (mounted) _showMessage('Declaración aceptada. Ahora puede revisar y completar el borrador.');
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error), isError: true);
    }
  }

  Future<void> _rejectAssignedDeclaration(Declaration declaration) async {
    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rechazar declaración asignada'),
        content: TextField(controller: reasonController, maxLines: 3, decoration: const InputDecoration(labelText: 'Motivo del rechazo')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, reasonController.text.trim()), child: const Text('Rechazar')),
        ],
      ),
    );
    reasonController.dispose();
    if (reason == null) return;
    try {
      await controller.rejectAssignedDeclaration(declaration, reason);
      if (mounted) _showMessage('Se registró el rechazo y el motivo.');
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error), isError: true);
    }
  }

  /// Abre el detalle de la declaración seleccionada.
  /// Entrega el trámite y las acciones correspondientes a su estado.
  /// Permite consultar seguimiento, firmas y versiones.
  Future<void> _openDetail(Declaration declaration) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeclarationDetailDialog(
        controller: controller,
        declaration: declaration,
      ),
    );
  }

  /// Muestra un mensaje temporal sobre el resultado de una acción.
  /// Distingue los avisos informativos de los errores.
  /// Permite comunicar lo ocurrido sin modificar el contenido del trámite.
  void _showMessage(String message, {bool isError = false}) {
    AppMessage.show(context, message, isError: isError);
  }

  /// Prepara un error técnico para mostrarlo de forma comprensible.
  /// Elimina prefijos o detalles redundantes del mensaje recibido.
  /// Devuelve el texto usado por los avisos de la interfaz.
  String _cleanError(Object error) => error.toString().replaceFirst('Exception: ', '');

  /// Formatea una fecha para mostrarla en la interfaz.
  /// Interpreta el valor almacenado y aplica el formato esperado.
  /// Devuelve la etiqueta visible del período o del trámite.
  String _dateLabel(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return value.isEmpty ? 'Sin fecha' : value;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

}

/// Agrupa los datos mostrados en una tarjeta de resumen.
/// Contiene el título, el valor y la apariencia de la métrica.
/// Facilita construir indicadores con un estilo uniforme.
class _MetricData {
  /// Crea una instancia de _MetricData.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const _MetricData(this.label, this.value, this.icon, this.color);
  final String label;
  final String value;
  final IconData icon;
  final Color color;
}

