import 'package:flutter/material.dart';

import '../widgets/app_message.dart';
import '../controllers/app_controller.dart';
import '../models/app_user.dart';
import '../models/declaration.dart';
import 'declaration_detail_dialog.dart';
import 'user_management_panel.dart';
import 'declaration_form_page.dart';
import 'my_account_page.dart';
import 'classrooms_page.dart';

/// Estructura principal con navegación, resumen y lista de trámites.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  String _section = 'Resumen';
  String _search = '';
  late final TextEditingController _periodController;
  late final TextEditingController _unitController;
  late bool _periodEnabled;

  @override
  void initState() {
    super.initState();
    _periodController = TextEditingController(text: widget.controller.activePeriod);
    _unitController = TextEditingController();
    _periodEnabled = widget.controller.periodActive;
  }

  @override
  void dispose() {
    _periodController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  AppController get controller => widget.controller;
  AppUser get currentUser => controller.user!;

  List<String> get _navigationItems {
    final items = <String>['Resumen', 'Declaraciones'];
    if (currentUser.role == UserRole.supervisor) items.add('Bandeja de revisión');
    if (currentUser.role == UserRole.hr) items.add('Recepción RR. HH.');
    if (currentUser.role == UserRole.admin) items.addAll(['Administración', 'Aulas', 'Auditoría']);
    if (currentUser.role == UserRole.declarant) items.add('Aulas');
    items.add('Mi cuenta');
    return items;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final wide = MediaQuery.of(context).size.width >= 900;
        final items = _navigationItems;
        if (!items.contains(_section)) _section = 'Resumen';
        return Scaffold(
          backgroundColor: const Color(0xFFF4F7F9),
          drawer: wide ? null : Drawer(child: _buildNavigationList(items)),
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white,
            elevation: 0,
            leading: wide ? null : Builder(builder: (context) => IconButton(icon: const Icon(Icons.menu), onPressed: () => Scaffold.of(context).openDrawer())),
            title: Row(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: const Color(0xFFE2F1EF), borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.fact_check_outlined, color: Color(0xFF176B68), size: 21),
              ),
              const SizedBox(width: 10),
              const Text('DeclaraHorario', style: TextStyle(color: Color(0xFF16394B), fontWeight: FontWeight.w800, fontSize: 18)),
            ]),
            actions: [
              if (controller.isDemo)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(color: const Color(0xFFFFF2D6), borderRadius: BorderRadius.circular(20)),
                    child: const Text('DEMOSTRACIÓN', style: TextStyle(color: Color(0xFF805D11), fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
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
                    CircleAvatar(radius: 16, backgroundColor: const Color(0xFFE0EEEB), child: Text(currentUser.name.isEmpty ? 'U' : currentUser.name.substring(0, 1).toUpperCase(), style: const TextStyle(color: Color(0xFF176B68), fontWeight: FontWeight.bold))),
                    if (MediaQuery.of(context).size.width > 520) ...[
                      const SizedBox(width: 9),
                      Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(currentUser.name, style: const TextStyle(fontSize: 12, color: Color(0xFF203E4D), fontWeight: FontWeight.w700)),
                        Text('${currentUser.role.label} · ${currentUser.campusName.isEmpty ? currentUser.unit : currentUser.campusName}', style: const TextStyle(fontSize: 10, color: Color(0xFF76858F))),
                      ]),
                      const SizedBox(width: 5),
                      const Icon(Icons.keyboard_arrow_down, color: Color(0xFF667784), size: 19),
                    ],
                  ]),
                ),
              ),
            ],
          ),
          body: Row(children: [
            if (wide)
              Container(
                width: 226,
                decoration: const BoxDecoration(color: Colors.white, border: Border(right: BorderSide(color: Color(0xFFE4E9ED)))),
                child: _buildNavigationList(items),
              ),
            Expanded(child: _buildMainContent()),
          ]),
        );
      },
    );
  }

  Widget _buildNavigationList(List<String> items) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 11),
            child: Text('MENÚ PRINCIPAL', style: TextStyle(color: Colors.blueGrey.shade400, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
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
                selectedTileColor: const Color(0xFFE9F4F2),
                leading: Icon(icon, size: 20, color: selected ? const Color(0xFF176B68) : const Color(0xFF6D7D87)),
                title: Text(item, style: TextStyle(fontSize: 12.5, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? const Color(0xFF176B68) : const Color(0xFF465D6B))),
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
              decoration: BoxDecoration(color: const Color(0xFFF4F8F9), borderRadius: BorderRadius.circular(12)),
              child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.verified_user_outlined, color: Color(0xFF176B68), size: 19),
                SizedBox(height: 8),
                Text('Seguimiento transparente', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF264B5D))),
                SizedBox(height: 4),
                Text('Cada actuación queda registrada en la auditoría.', style: TextStyle(fontSize: 10, color: Color(0xFF6D7D87), height: 1.4)),
              ]),
            ),
          ),
        ],
      );

  Widget _buildMainContent() {
    final declarations = _filteredDeclarations();
    return ListView(
      padding: EdgeInsets.symmetric(horizontal: MediaQuery.of(context).size.width < 600 ? 16 : 28, vertical: 25),
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_section, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFF17394B), letterSpacing: -0.5)),
            const SizedBox(height: 5),
            Text(_subtitle(), style: const TextStyle(color: Color(0xFF70808A), fontSize: 13, height: 1.5)),
          ])),
          if (currentUser.role == UserRole.declarant && _section != 'Auditoría' && _section != 'Mi cuenta' && _section != 'Aulas')
            FilledButton.icon(
              onPressed: controller.periodActive ? _createDeclaration : null,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Nueva declaración'),
            ),
        ]),
        const SizedBox(height: 22),
        if (_section == 'Resumen') _summaryCards(),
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
        if (_section != 'Auditoría' && _section != 'Administración' && _section != 'Mi cuenta' && _section != 'Aulas') ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                onChanged: (value) => setState(() => _search = value.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: 'Buscar por nombre, unidad, estado o institución...',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE0E7ED))),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE0E7ED))),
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
    );
  }

  Widget _summaryCards() {
    final all = controller.declarations;
    late final List<_MetricData> cards;
    switch (currentUser.role) {
      case UserRole.declarant:
        cards = [
          _MetricData('Mis declaraciones', '${all.length}', Icons.description_outlined, const Color(0xFF176B68)),
          _MetricData('Borradores', '${all.where((item) => item.state == 'BORRADOR').length}', Icons.edit_note_outlined, const Color(0xFF92702C)),
          _MetricData('Devueltas', '${all.where((item) => item.state == 'DEVUELTA').length}', Icons.assignment_return_outlined, const Color(0xFFB35F4A)),
          _MetricData('Pendientes de firma', '${all.where((item) => ['VALIDADA', 'PENDIENTE_FIRMA_DECLARANTE'].contains(item.state)).length}', Icons.draw_outlined, const Color(0xFF4B6D9A)),
          _MetricData('Finalizadas', '${all.where((item) => item.state == 'FINALIZADA').length}', Icons.check_circle_outline, const Color(0xFF4B8262)),
        ];
      case UserRole.supervisor:
        cards = [
          _MetricData('Asignadas a mí', '${all.length}', Icons.description_outlined, const Color(0xFF176B68)),
          _MetricData('Pendientes de revisión', '${all.where((item) => item.state == 'PENDIENTE_FIRMA_SUPERIOR').length}', Icons.rate_review_outlined, const Color(0xFF4B6D9A)),
          _MetricData('Aprobadas por mí', '${all.where((item) => ['FIRMADA_POR_SUPERIOR', 'ENVIADA_A_RRHH'].contains(item.state)).length}', Icons.verified_outlined, const Color(0xFF4B8262)),
        ];
      case UserRole.hr:
        cards = [
          _MetricData('Enviadas a RR. HH.', '${all.where((item) => item.state == 'ENVIADA_A_RRHH').length}', Icons.inbox_outlined, const Color(0xFF4B6D9A)),
          _MetricData('Recibidas', '${all.where((item) => item.state == 'RECIBIDA_RRHH').length}', Icons.move_to_inbox_outlined, const Color(0xFF92702C)),
          _MetricData('Finalizadas', '${all.where((item) => item.state == 'FINALIZADA').length}', Icons.check_circle_outline, const Color(0xFF4B8262)),
        ];
      case UserRole.admin:
        cards = [
          _MetricData('Trámites del sistema', '${all.length}', Icons.description_outlined, const Color(0xFF176B68)),
          _MetricData('Borradores', '${all.where((item) => item.state == 'BORRADOR').length}', Icons.edit_note_outlined, const Color(0xFF92702C)),
          _MetricData('En revisión', '${all.where((item) => item.state == 'PENDIENTE_FIRMA_SUPERIOR').length}', Icons.rate_review_outlined, const Color(0xFF4B6D9A)),
          _MetricData('Devueltas', '${all.where((item) => item.state == 'DEVUELTA').length}', Icons.assignment_return_outlined, const Color(0xFFB35F4A)),
          _MetricData('Finalizadas', '${all.where((item) => item.state == 'FINALIZADA').length}', Icons.check_circle_outline, const Color(0xFF4B8262)),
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
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFFE5EAEE))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 37, height: 37, decoration: BoxDecoration(color: card.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(11)), child: Icon(card.icon, color: card.color, size: 20)),
                const Spacer(),
                const Icon(Icons.more_horiz, color: Color(0xFFA7B1B8)),
              ]),
              const SizedBox(height: 16),
              Text(card.value, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: Color(0xFF17394B))),
              const SizedBox(height: 3),
              Text(card.label, style: const TextStyle(color: Color(0xFF75848E), fontSize: 11.5)),
            ]),
          ),
        )).toList(),
      );
    });
  }

  Widget _periodAdministrationPanel() => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE1E7EB))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.calendar_month_outlined, color: Color(0xFF176B68), size: 22),
            SizedBox(width: 10),
            Text('Período de declaraciones', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF1D4052))),
          ]),
          const SizedBox(height: 8),
          const Text('Las declaraciones nuevas quedan asociadas al período vigente. Cerrar el período impide crear trámites nuevos, pero no elimina ni modifica los existentes.', style: TextStyle(fontSize: 12, color: Color(0xFF6F808B), height: 1.5)),
          const SizedBox(height: 20),
          TextField(
            controller: _periodController,
            decoration: const InputDecoration(labelText: 'Nombre del período activo', hintText: 'Ej. II Ciclo 2026', border: OutlineInputBorder(), prefixIcon: Icon(Icons.event_note_outlined)),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _periodEnabled,
            onChanged: (value) => setState(() => _periodEnabled = value),
            title: const Text('Período abierto para nuevas declaraciones', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            subtitle: const Text('Cuando se cierra, los profesores no pueden crear borradores nuevos.', style: TextStyle(fontSize: 11)),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _savePeriod,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Guardar período'),
            ),
          ),
          const SizedBox(height: 22),
          const Text('Períodos registrados', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF1D4052))),
          const SizedBox(height: 8),
          const SizedBox(height: 24),
          const Text('Catálogo de unidades', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF1D4052))),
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
                  leading: Icon(enabled ? Icons.event_available : Icons.event_busy, color: enabled ? const Color(0xFF176B68) : const Color(0xFF8A969E)),
                  title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                  subtitle: Text(enabled ? 'Abierto para nuevas declaraciones' : 'Cerrado', style: const TextStyle(fontSize: 11)),
                  trailing: TextButton(
                    onPressed: () => setState(() {
                      _periodController.text = name;
                      _periodEnabled = enabled;
                    }),
                    child: const Text('Editar / activar'),
                  ),
                );
              }).toList());
            },
          ),
        ]),
      );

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

  Future<void> _savePeriod() async {
    try {
      await controller.updateActivePeriod(_periodController.text, _periodEnabled);
      if (mounted) setState(() {});
      if (mounted) _showMessage('Configuración del período guardada.');
    } catch (error) {
      if (mounted) _showMessage(_cleanError(error), isError: true);
    }
  }

  Widget _auditSummary() {
    final events = controller.declarations.expand((item) => item.events).toList()
      ..sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFFE1E7EB))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Actividad reciente', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF1D4052))),
        const SizedBox(height: 12),
        if (events.isEmpty) const Text('Todavía no hay eventos registrados.'),
        ...events.take(30).map((event) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const CircleAvatar(backgroundColor: Color(0xFFE6F3F1), child: Icon(Icons.history, color: Color(0xFF176B68), size: 19)),
          title: Text(event.event, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          subtitle: Text('${event.userName} · ${_dateLabel(event.dateTime)} · Versión ${event.version}', style: const TextStyle(fontSize: 11)),
          trailing: Text('${event.previousState.isEmpty ? '—' : event.previousState}\n↓ ${event.newState}', textAlign: TextAlign.end, style: const TextStyle(fontSize: 9, color: Color(0xFF75848E))),
        )),
      ]),
    );
  }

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
          item.state,
          item.identification,
          ...item.appointments.map((entry) => entry.workplace),
        ].join(' ').toLowerCase();
        return text.contains(_search);
      });
    }
    return items.toList();
  }

  Widget _declarationCard(Declaration declaration) {
    final color = _stateColor(declaration.state);
    final title = declaration.appointments.isEmpty
        ? 'Declaración de ${declaration.ownerName}'
        : declaration.appointments.first.workplace;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFFE2E8EC))),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _openDetail(declaration),
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 42, height: 42, decoration: BoxDecoration(color: const Color(0xFFE9F3F2), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.description_outlined, color: Color(0xFF176B68))),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF17394B))),
                const SizedBox(height: 4),
                Text('${declaration.ownerName} · ${declaration.unit}', style: const TextStyle(color: Color(0xFF71818B), fontSize: 11.5)),
              ])),
              _StatePill(state: declaration.state, color: color),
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
                decoration: BoxDecoration(color: const Color(0xFFFFF4EB), borderRadius: BorderRadius.circular(9)),
                child: Text('Observación pendiente: ${declaration.returnObservation}', style: const TextStyle(color: Color(0xFF9D5336), fontSize: 11.5)),
              ),
            ],
            const SizedBox(height: 11),
            Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => _openDetail(declaration), icon: const Icon(Icons.open_in_new, size: 16), label: const Text('Ver trámite'))),
          ]),
        ),
      ),
    );
  }

  Widget _metadata(IconData icon, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: const Color(0xFF87949D)),
        const SizedBox(width: 5),
        Text(text, style: const TextStyle(color: Color(0xFF6F808B), fontSize: 10.5)),
      ]);

  Widget _emptyState() => Container(
        padding: const EdgeInsets.symmetric(vertical: 45, horizontal: 20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: const Color(0xFFE2E8EC))),
        child: Column(children: [
          Container(width: 65, height: 65, decoration: const BoxDecoration(color: Color(0xFFEAF3F2), shape: BoxShape.circle), child: const Icon(Icons.inbox_outlined, size: 31, color: Color(0xFF176B68))),
          const SizedBox(height: 15),
          const Text('No hay declaraciones para mostrar', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF294959))),
          const SizedBox(height: 6),
          const Text('Cuando existan trámites asociados a esta sección, aparecerán aquí.', style: TextStyle(color: Color(0xFF75848E), fontSize: 12), textAlign: TextAlign.center),
        ]),
      );

  String _subtitle() => switch (_section) {
        'Resumen' => 'Vista general del estado de las declaraciones y de las tareas pendientes.',
        'Declaraciones' => currentUser.role == UserRole.declarant ? 'Consulte, complete y dé seguimiento a sus trámites.' : 'Consulte los trámites disponibles para su rol.',
        'Bandeja de revisión' => 'Revise las declaraciones asignadas, apruebe o devuelva con una observación.',
        'Recepción RR. HH.' => 'Registre la recepción administrativa y cierre los trámites aprobados.',
        'Administración' => 'Configure el período y gestione los perfiles habilitados en el sistema.',
        'Auditoría' => 'Historial cronológico de las acciones registradas en los trámites visibles.',
        'Mi cuenta' => 'Consulte sus datos y cambie su contraseña de acceso.',
        'Aulas' => currentUser.role == UserRole.admin ? 'Registre aulas, configure horarios semanales y revise solicitudes de uso.' : 'Consulte las aulas de su sede y solicite horarios semanales de uso.',
        _ => '',
      };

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

  Future<void> _openDetail(Declaration declaration) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeclarationDetailDialog(controller: controller, declaration: declaration),
    );
  }

  void _showMessage(String message, {bool isError = false}) {
    AppMessage.show(context, message, isError: isError);
  }

  String _cleanError(Object error) => error.toString().replaceFirst('Exception: ', '');

  String _dateLabel(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return value.isEmpty ? 'Sin fecha' : value;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Color _stateColor(String state) => switch (state) {
        'BORRADOR' => const Color(0xFF9A782B),
        'VALIDADA' || 'PENDIENTE_FIRMA_DECLARANTE' => const Color(0xFF3E7597),
        'FIRMADA_POR_DECLARANTE' || 'PENDIENTE_FIRMA_SUPERIOR' => const Color(0xFF4F6CA5),
        'DEVUELTA' => const Color(0xFFB55D47),
        'FIRMADA_POR_SUPERIOR' || 'ENVIADA_A_RRHH' || 'RECIBIDA_RRHH' => const Color(0xFF347D77),
        'FINALIZADA' => const Color(0xFF3C815A),
        'ANULADA' => const Color(0xFF747F87),
        _ => const Color(0xFF747F87),
      };
}

class _MetricData {
  const _MetricData(this.label, this.value, this.icon, this.color);
  final String label;
  final String value;
  final IconData icon;
  final Color color;
}

class _StatePill extends StatelessWidget {
  const _StatePill({required this.state, required this.color});
  final String state;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(30)),
        child: Text(state.replaceAll('_', ' '), style: TextStyle(color: color, fontSize: 9.5, fontWeight: FontWeight.w800)),
      );
}
