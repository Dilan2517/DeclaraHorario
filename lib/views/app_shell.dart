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
import 'user_management_panel.dart';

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
  late final TextEditingController _periodController;
  late final TextEditingController _unitController;
  late final TextEditingController _periodStartController;
  late final TextEditingController _periodEndController;
  late bool _periodEnabled;
  String _editingPeriodId = '';

  /// Inicializa el estado del componente al crearse.
  /// Prepara los controladores y las consultas que necesita la pantalla.
  /// Deja el widget listo para cargar y mostrar los datos.
  @override
  void initState() {
    super.initState();
    _periodController = TextEditingController(text: widget.controller.activePeriod);
    _unitController = TextEditingController();
    _periodStartController = TextEditingController();
    _periodEndController = TextEditingController();
    _periodEnabled = widget.controller.periodActive;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCurrentPeriod());
  }


  /// Gestiona la operación load Current Period.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _loadCurrentPeriod() async {
    try {
      final period = await controller.repository.getActivePeriod();
      if (!mounted || _editingPeriodId.isNotEmpty) return;
      setState(() {
        _editingPeriodId = (period['id'] ?? period['periodId'] ?? '').toString();
        _periodController.text = (period['name'] ?? controller.activePeriod).toString();
        _periodStartController.text = (period['startDate'] ?? '').toString();
        _periodEndController.text = (period['endDate'] ?? '').toString();
        _periodEnabled = period['active'] == true || period['acceptingDeclarations'] == true;
      });
    } catch (_) {
      // Los campos quedan disponibles para registrar un período nuevo.
    }
  }

  /// Libera los recursos utilizados por el componente.
  /// Cierra controladores y suscripciones que ya no se necesitan.
  /// Evita mantener recursos activos cuando se abandona la pantalla.
  @override
  void dispose() {
    _periodController.dispose();
    _unitController.dispose();
    _periodStartController.dispose();
    _periodEndController.dispose();
    super.dispose();
  }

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
    if (currentUser.role == UserRole.declarant) items.add('Aulas');
    if (currentUser.role == UserRole.supervisor) items.add('Bandeja de revisión');
    if (currentUser.role == UserRole.hr) items.add('Recepción RR. HH.');
    if (currentUser.role == UserRole.admin) items.addAll(['Administración', 'Aulas', 'Auditoría']);
    if (currentUser.role == UserRole.supervisor || currentUser.role == UserRole.hr) items.add('Aulas');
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
          drawer: wide ? null : Drawer(child: _buildNavigationList(items)),
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            shape: const Border(bottom: BorderSide(color: AppPalette.border)),
            leading: wide ? null : Builder(builder: (context) => IconButton(icon: const Icon(Icons.menu), onPressed: () => Scaffold.of(context).openDrawer())),
            title: Row(children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: AppPalette.primarySoft, borderRadius: BorderRadius.circular(11)),
                child: const Icon(Icons.fact_check_outlined, color: AppPalette.primary, size: 22),
              ),
              const SizedBox(width: 10),
              const Text('DeclaraHorario', style: TextStyle(color: AppPalette.ink, fontWeight: FontWeight.w700, fontSize: 18)),
            ]),
            actions: [
              if (controller.isDemo)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(color: AppPalette.warningSoft, borderRadius: BorderRadius.circular(20)),
                    child: const Text('DEMOSTRACIÓN', style: TextStyle(color: AppPalette.warning, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                  ),
                ),
              const SizedBox(width: 10),
              PopupMenuButton<String>(
                tooltip: 'Cuenta',
                onSelected: (value) async {
                  if (value == 'logout') await controller.signOut();
                  if (value == 'refresh') await controller.refresh();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'refresh', child: ListTile(leading: Icon(Icons.refresh), title: Text('Actualizar'))),
                  PopupMenuItem(value: 'logout', child: ListTile(leading: Icon(Icons.logout), title: Text('Cerrar sesión'))),
                ],
                child: Padding(
                  padding: const EdgeInsets.only(left: 8, right: 18),
                  child: Row(children: [
                    CircleAvatar(radius: 16, backgroundColor: AppPalette.primarySoft, child: Text(currentUser.name.isEmpty ? 'U' : currentUser.name.substring(0, 1).toUpperCase(), style: const TextStyle(color: AppPalette.primary, fontWeight: FontWeight.bold))),
                    if (MediaQuery.of(context).size.width > 520) ...[
                      const SizedBox(width: 9),
                      Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(currentUser.name, style: const TextStyle(fontSize: 12, color: AppPalette.ink, fontWeight: FontWeight.w700)),
                        Text('${currentUser.role.label} · ${currentUser.campusName.isEmpty ? currentUser.unit : currentUser.campusName}', style: const TextStyle(fontSize: 10, color: AppPalette.muted)),
                      ]),
                      const SizedBox(width: 5),
                      const Icon(Icons.keyboard_arrow_down, color: AppPalette.muted, size: 19),
                    ],
                  ]),
                ),
              ),
            ],
          ),
          body: Row(children: [
            if (wide)
              Container(
                width: 238,
                decoration: const BoxDecoration(color: AppPalette.surface, border: Border(right: BorderSide(color: AppPalette.border))),
                child: _buildNavigationList(items),
              ),
            Expanded(child: _buildMainContent()),
          ]),
        );
      },
    );
  }

  /// Gestiona la operación build Navigation List.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _buildNavigationList(List<String> items) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 11),
            child: Text('MENÚ PRINCIPAL', style: TextStyle(color: AppPalette.muted, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
          ),
          ...items.map((item) {
            final selected = item == _section;
            final icon = switch (item) {
              'Resumen' => Icons.grid_view_rounded,
              'Declaraciones' => Icons.description_outlined,
              'Bandeja de revisión' => Icons.rate_review_outlined,
              'Recepción RR. HH.' => Icons.inbox_outlined,
              'Administración' => Icons.settings_outlined,
              'Auditoría' => Icons.manage_search_outlined,
              'Mi cuenta' => Icons.account_circle_outlined,
              'Aulas' => Icons.meeting_room_outlined,
              _ => Icons.circle_outlined,
            };
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: ListTile(
                dense: true,
                selected: selected,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                selectedTileColor: AppPalette.primarySoft,
                leading: Icon(icon, size: 20, color: selected ? AppPalette.primary : AppPalette.muted),
                title: Text(item, style: TextStyle(fontSize: 13, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? AppPalette.primary : AppPalette.text)),
                onTap: () {
                  setState(() => _section = item);
                  if (Navigator.of(context).canPop() && MediaQuery.of(context).size.width < 900) Navigator.of(context).pop();
                },
              ),
            );
          }),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(color: AppPalette.surfaceAlt, borderRadius: BorderRadius.circular(12)),
              child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.verified_user_outlined, color: AppPalette.primary, size: 19),
                SizedBox(height: 8),
                Text('Seguimiento transparente', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppPalette.ink)),
                SizedBox(height: 4),
                Text('Cada actuación queda registrada en la auditoría.', style: TextStyle(fontSize: 10, color: AppPalette.muted, height: 1.4)),
              ]),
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
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_section, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppPalette.ink, letterSpacing: -0.5)),
            const SizedBox(height: 5),
            Text(_subtitle(), style: const TextStyle(color: AppPalette.muted, fontSize: 13, height: 1.5)),
          ])),
          if (currentUser.role == UserRole.declarant && _section != 'Auditoría' && _section != 'Mi cuenta' && _section != 'Aulas')
            FilledButton.icon(
              onPressed: controller.periodActive ? _createDeclaration : null,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Nueva declaración'),
            ),
        ]),
        const SizedBox(height: 22),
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
        if (_section == 'Administración')
          LayoutBuilder(builder: (context, constraints) {
            final usersPanel = UserManagementPanel(
              repository: controller.repository,
              isDemo: controller.isDemo,
              currentUid: currentUser.uid,
            );
            if (constraints.maxWidth >= 1000) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: _periodAdministrationPanel()),
                  const SizedBox(width: 14),
                  Expanded(flex: 7, child: usersPanel),
                ],
              );
            }
            return Column(
              children: [
                _periodAdministrationPanel(),
                const SizedBox(height: 14),
                usersPanel,
              ],
            );
          }),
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
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: AppPalette.border)),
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

  /// Muestra las herramientas para administrar períodos académicos.
  /// Permite registrar nombre, vigencia y apertura de cada ciclo.
  /// Presenta los períodos que puede gestionar el administrador.
  Widget _periodAdministrationPanel() => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppPalette.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.calendar_month_outlined, color: AppPalette.primary, size: 22),
            SizedBox(width: 10),
            Text('Período de declaraciones', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppPalette.ink)),
          ]),
          const SizedBox(height: 8),
          const Text('Registre cada ciclo con sus fechas. Los períodos cerrados siguen disponibles para consultar horarios anteriores, pero no permiten crear nuevas declaraciones.', style: TextStyle(fontSize: 12, color: AppPalette.muted, height: 1.5)),
          const SizedBox(height: 20),
          TextField(
            controller: _periodController,
            decoration: const InputDecoration(labelText: 'Nombre del período académico', hintText: 'Ej. I Ciclo 2026', border: OutlineInputBorder(), prefixIcon: Icon(Icons.event_note_outlined)),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, constraints) {
            final startField = _periodDateField(_periodStartController, 'Fecha de inicio');
            final endField = _periodDateField(_periodEndController, 'Fecha de finalización');
            if (constraints.maxWidth < 480) {
              return Column(children: [startField, const SizedBox(height: 10), endField]);
            }
            return Row(children: [Expanded(child: startField), const SizedBox(width: 10), Expanded(child: endField)]);
          }),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _periodEnabled,
            onChanged: (value) => setState(() => _periodEnabled = value),
            title: const Text('Disponible para nuevas declaraciones', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            subtitle: const Text('Cuando se cierra, los profesores no pueden crear borradores nuevos.', style: TextStyle(fontSize: 11)),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (_editingPeriodId.isNotEmpty) ...[
                OutlinedButton.icon(
                  onPressed: () => setState(() {
                    _editingPeriodId = '';
                    _periodController.clear();
                    _periodStartController.clear();
                    _periodEndController.clear();
                    _periodEnabled = false;
                  }),
                  icon: const Icon(Icons.add),
                  label: const Text('Nuevo período'),
                ),
                const SizedBox(width: 8),
              ],
              FilledButton.icon(
                onPressed: _savePeriod,
                icon: const Icon(Icons.save_outlined),
                label: Text(_editingPeriodId.isEmpty ? 'Registrar período' : 'Guardar cambios'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const Text('Catálogo de unidades', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppPalette.ink)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: _unitController, decoration: const InputDecoration(labelText: 'Nueva unidad académica o administrativa', border: OutlineInputBorder(), prefixIcon: Icon(Icons.account_balance_outlined)))),
            const SizedBox(width: 10),
            FilledButton.icon(onPressed: _saveUnit, icon: const Icon(Icons.add), label: const Text('Agregar')),
          ]),
          const SizedBox(height: 8),
          FutureBuilder<List<String>>(
            future: controller.repository.listUnits(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
              if (snapshot.hasError) return const Text('No se pudo cargar el catálogo de unidades.');
              final units = snapshot.data ?? const <String>[];
              return Wrap(spacing: 8, runSpacing: 8, children: units.map((unit) => Chip(label: Text(unit))).toList());
            },
          ),
          const SizedBox(height: 24),
          const Text('Períodos registrados', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppPalette.ink)),
          const SizedBox(height: 8),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: controller.repository.listPeriods(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
              if (snapshot.hasError) return const Text('No se pudieron cargar los períodos.');
              final periods = snapshot.data ?? const <Map<String, dynamic>>[];
              if (periods.isEmpty) return const Text('No hay períodos registrados todavía.');
              return Column(children: periods.map((period) {
                final name = (period['name'] ?? '').toString();
                final enabled = period['active'] == true;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(enabled ? Icons.event_available : Icons.event_busy, color: enabled ? AppPalette.primary : AppPalette.muted),
                  title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                  subtitle: Text(
                    '${(period['startDate'] ?? 'Sin fecha').toString()} al ${(period['endDate'] ?? 'Sin fecha').toString()} · ${enabled ? 'Disponible para declaraciones' : 'Solo consulta histórica'}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: TextButton(
                    onPressed: () => setState(() {
                      _editingPeriodId = (period['id'] ?? period['periodId'] ?? '').toString();
                      _periodController.text = name;
                      _periodStartController.text = (period['startDate'] ?? '').toString();
                      _periodEndController.text = (period['endDate'] ?? '').toString();
                      _periodEnabled = enabled;
                    }),
                    child: const Text('Editar'),
                  ),
                );
              }).toList());
            },
          ),
        ]),
      );

  /// Gestiona la operación period Date Field.
  /// Prepara o transforma los valores que necesita la presentación.
  /// Devuelve el texto, color o dato visual utilizado por la interfaz.
  Widget _periodDateField(TextEditingController controller, String label) => TextField(
        controller: controller,
        readOnly: true,
        onTap: () => _pickPeriodDate(controller, label),
        decoration: InputDecoration(
          labelText: label,
          hintText: 'AAAA-MM-DD',
          border: const OutlineInputBorder(),
          prefixIcon: const Icon(Icons.calendar_month_outlined),
        ),
      );

  /// Gestiona la operación pick Period Date.
  /// Prepara o transforma los valores que necesita la presentación.
  /// Devuelve el texto, color o dato visual utilizado por la interfaz.
  Future<void> _pickPeriodDate(TextEditingController controller, String label) async {
    final current = DateTime.tryParse(controller.text) ?? DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2045),
      helpText: label,
    );
    if (selected == null || !mounted) return;
    setState(() {
      controller.text = '${selected.year.toString().padLeft(4, '0')}-${selected.month.toString().padLeft(2, '0')}-${selected.day.toString().padLeft(2, '0')}';
    });
  }

  /// Guarda una unidad académica o administrativa nueva.
  /// Comprueba que el nombre indicado sea válido.
  /// Actualiza las opciones disponibles en los perfiles y formularios.
  Future<void> _saveUnit() async {
    try {
      await controller.repository.addUnit(_unitController.text);
      _unitController.clear();
      if (mounted) setState(() {});
      if (mounted) _showMessage('Unidad agregada al catálogo.');
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error), isError: true);
    }
  }

  /// Valida y guarda el período configurado por administración.
  /// Comprueba nombre y fechas antes de ejecutar la operación.
  /// Actualiza la lista de períodos después de guardar.
  Future<void> _savePeriod() async {
    try {
      await controller.updatePeriod(
        id: _editingPeriodId,
        name: _periodController.text,
        startDate: _periodStartController.text,
        endDate: _periodEndController.text,
        acceptingDeclarations: _periodEnabled,
      );
      if (!mounted) return;
      setState(() {
        _editingPeriodId = '';
        _periodController.clear();
        _periodStartController.clear();
        _periodEndController.clear();
        _periodEnabled = false;
      });
      _showMessage('Período académico guardado.');
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error), isError: true);
    }
  }

  /// Gestiona la operación audit Summary.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _auditSummary() {
    final events = controller.declarations.expand((item) => item.events).toList()
      ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: AppPalette.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Actividad reciente', style: TextStyle(fontWeight: FontWeight.w800, color: AppPalette.ink)),
        const SizedBox(height: 12),
        if (events.isEmpty) const Text('Todavía no hay eventos registrados.'),
        ...events.take(30).map((event) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const CircleAvatar(backgroundColor: AppPalette.primarySoft, child: Icon(Icons.history, color: AppPalette.primary, size: 19)),
          title: Text(event.event, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          subtitle: Text('${event.userName} · ${_dateLabel(event.dateTime)} · Versión ${event.version}', style: const TextStyle(fontSize: 11)),
          trailing: SizedBox(
            width: 180,
            child: DeclarationStatusTransition(
              previousState: event.previousState,
              newState: event.newState,
              compact: true,
              vertical: true,
            ),
          ),
        )),
      ]),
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
          ...item.appointments.map((entry) => entry.workplace),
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
        : declaration.appointments.first.workplace;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: AppPalette.border)),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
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
                Text('${declaration.ownerName} · ${declaration.unit}', style: const TextStyle(color: AppPalette.muted, fontSize: 11.5)),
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
            if (declaration.returnObservation.isNotEmpty && declaration.state == 'DEVUELTA') ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: AppPalette.warningSoft, borderRadius: BorderRadius.circular(9)),
                child: Text('Observación pendiente: ${declaration.returnObservation}', style: const TextStyle(color: AppPalette.warning, fontSize: 11.5)),
              ),
            ],
            const SizedBox(height: 11),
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
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: AppPalette.border)),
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
        'Bandeja de revisión' => 'Revise las declaraciones asignadas, apruebe o devuelva con una observación.',
        'Recepción RR. HH.' => 'Registre la recepción administrativa y cierre los trámites aprobados.',
        'Administración' => 'Configure el período y gestione los perfiles habilitados en el sistema.',
        'Auditoría' => 'Historial cronológico de las acciones registradas en los trámites visibles.',
        'Mi cuenta' => 'Consulte sus datos y cambie su contraseña de acceso.',
        'Aulas' => currentUser.role == UserRole.admin ? 'Administre el catálogo y consulte la agenda semanal de cada aula.' : 'Consulte la agenda semanal y la disponibilidad de las aulas de su sede.',
        _ => '',
      };

  /// Gestiona la operación create Declaration.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _createDeclaration() async {
    final draft = await Navigator.of(context).push<Declaration>(MaterialPageRoute(builder: (_) => DeclarationFormPage(initialUser: currentUser, repository: controller.repository)));
    if (draft == null || !mounted) return;
    try {
      await controller.createDeclaration(draft);
      if (mounted) _showMessage('Declaración creada.');
      setState(() => _section = 'Declaraciones');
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
      builder: (_) => DeclarationDetailDialog(controller: controller, declaration: declaration),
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

