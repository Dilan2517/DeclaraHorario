import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/declaration_repository.dart';
import '../models/app_user.dart';
import '../widgets/app_message.dart';
import 'campus_management_panel.dart';
import 'user_management_panel.dart';
import 'classrooms_page.dart';
import 'course_management_panel.dart';

/// Presenta las herramientas de administración académica.
/// Separa el registro de ciclos, su mantenimiento y el catálogo de unidades.
/// Mantiene cada operación en un formulario independiente.
class AdminManagementPanel extends StatefulWidget {
  /// Crea el panel de administración académica.
  /// Recibe el repositorio que administra los datos institucionales.
  /// Permite gestionar ciclos y unidades desde una misma sección.
  const AdminManagementPanel({
    super.key,
    required this.repository,
    required this.currentUser,
    required this.isDemo,
    required this.currentUid,
  });

  final DeclarationRepository repository;
  final AppUser currentUser;
  final bool isDemo;
  final String currentUid;

  @override
  State<AdminManagementPanel> createState() => _AdminManagementPanelState();
}

/// Controla formularios y consultas de ciclos y unidades.
/// Abre cuadros independientes para editar y confirmar eliminaciones.
/// Actualiza las listas después de cada operación satisfactoria.
class _AdminManagementPanelState extends State<AdminManagementPanel> {
  final _periodNameController = TextEditingController();
  final _periodStartController = TextEditingController();
  final _periodEndController = TextEditingController();
  final _unitController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _periodsFuture;
  late Future<List<String>> _unitsFuture;
  bool _periodEnabled = true;
  bool _saving = false;
  int _section = 0;
  static const List<String> _sectionNames = [
    'Ciclos académicos',
    'Unidades académicas',
    'Sedes',
    'Usuarios',
    'Aulas',
    'Cursos',
  ];
  static const List<IconData> _sectionIcons = [
    Icons.calendar_month_outlined,
    Icons.account_balance_outlined,
    Icons.apartment_outlined,
    Icons.people_alt_outlined,
    Icons.meeting_room_outlined,
    Icons.menu_book_outlined,
  ];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _periodNameController.dispose();
    _periodStartController.dispose();
    _periodEndController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  /// Recarga los catálogos de ciclos y unidades académicas.
  /// Conserva la selección actual de la sección administrativa.
  /// Permite mostrar los cambios sin abandonar la pantalla.
  void _reload() {
    _periodsFuture = widget.repository.listPeriods();
    _unitsFuture = widget.repository.listUnits();
    if (mounted) setState(() {});
  }

  /// Guarda un ciclo nuevo desde el formulario de registro.
  /// Comprueba los campos antes de enviarlos al repositorio.
  /// Limpia el formulario solo cuando el guardado termina correctamente.
  Future<void> _createPeriod() async {
    if (_periodNameController.text.trim().isEmpty ||
        _periodStartController.text.trim().isEmpty ||
        _periodEndController.text.trim().isEmpty) {
      _message('Complete el nombre y las fechas del ciclo.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.repository.savePeriod(
        name: _periodNameController.text,
        startDate: _periodStartController.text,
        endDate: _periodEndController.text,
        acceptingDeclarations: _periodEnabled,
        makeDefault: _periodEnabled,
      );
      _periodNameController.clear();
      _periodStartController.clear();
      _periodEndController.clear();
      _reload();
      _message('Ciclo académico registrado.');
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Abre un formulario independiente para modificar un ciclo.
  /// Carga los valores registrados y valida las nuevas fechas.
  /// Guarda los cambios sin reutilizar el formulario de creación.
  Future<void> _editPeriod(Map<String, dynamic> period) async {
    final id = (period['id'] ?? period['periodId'] ?? '').toString();
    final nameController = TextEditingController(text: (period['name'] ?? '').toString());
    final startController = TextEditingController(text: (period['startDate'] ?? '').toString());
    final endController = TextEditingController(text: (period['endDate'] ?? '').toString());
    var enabled = period['active'] == true || period['acceptingDeclarations'] == true;
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Modificar ciclo académico'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Nombre del ciclo')),
                const SizedBox(height: 12),
                _dateField(context, startController, 'Fecha de inicio'),
                const SizedBox(height: 12),
                _dateField(context, endController, 'Fecha de finalización'),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: enabled,
                  onChanged: (value) => setDialogState(() => enabled = value),
                  title: const Text('Disponible para nuevas declaraciones'),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Guardar cambios'),
            ),
          ],
        ),
      ),
    );
    if (result == true && mounted) {
      setState(() => _saving = true);
      try {
        await widget.repository.savePeriod(
          id: id,
          name: nameController.text,
          startDate: startController.text,
          endDate: endController.text,
          acceptingDeclarations: enabled,
          makeDefault: false,
        );
        _reload();
        _message('Ciclo actualizado.');
      } catch (error) {
        _message(_cleanError(error), error: true);
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
    nameController.dispose();
    startController.dispose();
    endController.dispose();
  }

  /// Solicita confirmación antes de eliminar un ciclo académico.
  /// Advierte que los trámites asociados pasarán al estado Ciclo cerrado.
  /// Conserva los documentos históricos y retira el ciclo del catálogo.
  Future<void> _deletePeriod(Map<String, dynamic> period) async {
    final id = (period['id'] ?? period['periodId'] ?? '').toString();
    final name = (period['name'] ?? 'este ciclo').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar ciclo académico'),
        content: const Text('Al eliminar este ciclo, dejará de aparecer como opción para nuevas declaraciones. Todas las declaraciones asociadas, pendientes o finalizadas, pasarán al estado «Ciclo cerrado». Se conservarán sus horarios, nombramientos, firmas, versiones, reservas y auditoría. Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppPalette.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Eliminar y cerrar ciclo'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _saving = true);
    try {
      await widget.repository.deletePeriod(id);
      _reload();
      _message('Ciclo eliminado del catálogo. Las declaraciones asociadas quedaron como Ciclo cerrado.');
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Registra una unidad académica o administrativa.
  /// Comprueba duplicados y delega la persistencia al repositorio.
  /// Actualiza el catálogo cuando se guarda correctamente.
  Future<void> _createUnit() async {
    setState(() => _saving = true);
    try {
      await widget.repository.addUnit(_unitController.text);
      _unitController.clear();
      _reload();
      _message('Unidad agregada al catálogo.');
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Elimina una unidad académica sin perfiles ni declaraciones asociados.
  /// Solicita confirmación y conserva la integridad de los registros históricos.
  /// Actualiza el catálogo después de completar la operación.
  Future<void> _deleteUnit(String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar unidad académica'),
        content: Text('¿Desea eliminar "$name"? No podrá eliminarse si hay usuarios o declaraciones vinculados.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppPalette.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.deleteUnit(name);
      _reload();
      _message('Unidad eliminada.');
    } catch (error) {
      _message(_cleanError(error), error: true);
    }
  }

  /// Construye la sección de administración académica.
  /// Presenta los accesos separados para ciclos y unidades.
  /// Actualiza los formularios según la pestaña seleccionada.
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          const SizedBox(height: 18),
          _buildSectionTabs(),
          const SizedBox(height: 14),
          _buildSelectedSection(),
          if (_saving) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(minHeight: 3),
          ],
        ],
      );

  /// Construye las pestañas de los módulos administrativos.
  /// Resalta la opción activa con azul institucional y texto blanco.
  /// Mantiene accesibles los cinco catálogos desde una sola pantalla.
  Widget _buildSectionTabs() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: const Color(0xFFEAF3FA),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: const Color(0xFFB8D4E8)),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: List.generate(_sectionNames.length, (index) {
              final selected = _section == index;
              return Padding(
                padding: const EdgeInsets.only(right: 7),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(11),
                    onTap: () => setState(() => _section = index),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                      decoration: BoxDecoration(
                        color: selected ? AppPalette.primary : Colors.white,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: selected ? AppPalette.primary : const Color(0xFFB8D4E8),
                        ),
                        boxShadow: selected
                            ? const [BoxShadow(color: Color(0x26005DA4), blurRadius: 10, offset: Offset(0, 3))]
                            : const [],
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(_sectionIcons[index], size: 18, color: selected ? Colors.white : AppPalette.primary),
                        const SizedBox(width: 8),
                        Text(
                          _sectionNames[index],
                          style: TextStyle(
                            color: selected ? Colors.white : AppPalette.ink,
                            fontSize: 12,
                            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      );

  /// Construye el módulo seleccionado sin mezclar sus formularios.
  /// Reutiliza las pantallas de usuarios, sedes y aulas ya existentes.
  /// Mantiene sus controladores y repositorio actuales.
  Widget _buildSelectedSection() {
    switch (_section) {
      case 0:
        return _periodsSection();
      case 1:
        return _unitsSection();
      case 2:
        return CampusManagementPanel(repository: widget.repository);
      case 3:
        return UserManagementPanel(
          repository: widget.repository,
          isDemo: widget.isDemo,
          currentUid: widget.currentUid,
        );
      case 4:
        return ClassroomsPage(
          repository: widget.repository,
          currentUser: widget.currentUser,
        );
      case 5:
        return CourseManagementPanel(repository: widget.repository);
      default:
        return _periodsSection();
    }
  }

  /// Construye el encabezado institucional de administración.
  /// Resume el propósito de la sección actual.
  /// Mantiene la identidad visual azul de DeclaraHorario.
  Widget _header() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF005DA4), Color(0xFF007CB8)]),
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [BoxShadow(color: Color(0x24005DA4), blurRadius: 18, offset: Offset(0, 7))],
        ),
        child: const Row(children: [
          Icon(Icons.settings_suggest_outlined, color: Colors.white, size: 32),
          SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Administración académica', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            SizedBox(height: 4),
            Text('Gestione ciclos, unidades, sedes, usuarios, aulas y cursos en un solo espacio.', style: TextStyle(color: Color(0xFFD8F3FC), fontSize: 12)),
          ])),
        ]),
      );

  /// Presenta el registro y mantenimiento de ciclos.
  /// Mantiene separados el formulario de creación y la lista.
  /// Permite editar o eliminar desde acciones independientes.
  Widget _periodsSection() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    _card(
      title: 'Registrar ciclo académico',
      subtitle: 'Cree un nuevo período. La edición se realiza desde la lista de ciclos registrados.',
      icon: Icons.add_circle_outline,
      child: Column(children: [
        TextField(controller: _periodNameController, decoration: const InputDecoration(labelText: 'Nombre del período', hintText: 'Ej. I Ciclo 2027')),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _dateField(context, _periodStartController, 'Fecha de inicio')),
          const SizedBox(width: 10),
          Expanded(child: _dateField(context, _periodEndController, 'Fecha de finalización')),
        ]),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _periodEnabled,
          onChanged: (value) => setState(() => _periodEnabled = value),
          title: const Text('Disponible para nuevas declaraciones'),
          subtitle: const Text('Los ciclos cerrados siguen disponibles para consulta histórica.'),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _saving ? null : _createPeriod,
            icon: const Icon(Icons.save_outlined),
            label: const Text('Registrar ciclo'),
          ),
        ),
      ]),
    ),
    const SizedBox(height: 14),
    _card(
      title: 'Ciclos registrados',
      subtitle: 'Modifique los datos desde su ventana de edición o elimine ciclos sin trámites asociados.',
      icon: Icons.event_note_outlined,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _periodsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Text('No se pudieron cargar los ciclos: ${_cleanError(snapshot.error!)}');
          final periods = snapshot.data ?? [];
          if (periods.isEmpty) return const Text('Todavía no hay ciclos registrados.');
          return Column(children: periods.map((period) {
            final name = (period['name'] ?? 'Sin nombre').toString();
            final active = period['active'] == true || period['acceptingDeclarations'] == true;
            return Container(
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: BoxDecoration(color: AppPalette.surfaceAlt, borderRadius: BorderRadius.circular(13), border: Border.all(color: AppPalette.border)),
              child: Row(children: [
                CircleAvatar(backgroundColor: active ? AppPalette.primarySoft : AppPalette.neutralSoft, child: Icon(active ? Icons.event_available : Icons.event_busy, color: active ? AppPalette.primary : AppPalette.neutral)),
                const SizedBox(width: 11),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w800, color: AppPalette.ink)),
                  Text('${period['startDate'] ?? 'Sin fecha'} al ${period['endDate'] ?? 'Sin fecha'} · ${active ? 'Disponible' : 'Cerrado'}', style: const TextStyle(fontSize: 11, color: AppPalette.muted)),
                ])),
                IconButton(tooltip: 'Editar ciclo', onPressed: _saving ? null : () => _editPeriod(period), icon: const Icon(Icons.edit_rounded, color: AppPalette.primary)),
                IconButton(tooltip: 'Eliminar ciclo', onPressed: _saving ? null : () => _deletePeriod(period), icon: const Icon(Icons.delete_outline_rounded, color: AppPalette.danger)),
              ]),
            );
          }).toList());
        },
      ),
    ),
  ]);

  /// Presenta el catálogo independiente de unidades.
  /// Permite agregar y retirar unidades sin modificar ciclos.
  /// Conserva las referencias utilizadas por usuarios y declaraciones.
  Widget _unitsSection() => _card(
    title: 'Unidades académicas y administrativas',
    subtitle: 'Mantenga las unidades utilizadas en los perfiles y las declaraciones.',
    icon: Icons.account_balance_outlined,
    child: Column(children: [
      Row(children: [
        Expanded(child: TextField(controller: _unitController, decoration: const InputDecoration(labelText: 'Nombre de la unidad', hintText: 'Ej. Informática'))),
        const SizedBox(width: 10),
        FilledButton.icon(onPressed: _saving ? null : _createUnit, icon: const Icon(Icons.add), label: const Text('Agregar')),
      ]),
      const SizedBox(height: 15),
      FutureBuilder<List<String>>(
        future: _unitsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
          if (snapshot.hasError) return Text('No se pudieron cargar las unidades: ${_cleanError(snapshot.error!)}');
          final units = snapshot.data ?? [];
          if (units.isEmpty) return const Text('No hay unidades registradas.');
          return Column(children: units.map((unit) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const CircleAvatar(backgroundColor: AppPalette.primarySoft, child: Icon(Icons.account_balance_outlined, color: AppPalette.primary)),
            title: Text(unit, style: const TextStyle(fontWeight: FontWeight.w700)),
            trailing: IconButton(tooltip: 'Eliminar unidad', onPressed: _saving ? null : () => _deleteUnit(unit), icon: const Icon(Icons.delete_outline, color: AppPalette.danger)),
          )).toList());
        },
      ),
    ]),
  );

  /// Construye una tarjeta reutilizable para los módulos administrativos.
  /// Organiza título, descripción e interacción del apartado.
  /// Mantiene bordes y contraste consistentes en la interfaz.
  Widget _card({required String title, required String subtitle, required IconData icon, required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17), border: Border.all(color: AppPalette.border), boxShadow: const [BoxShadow(color: Color(0x10003B66), blurRadius: 15, offset: Offset(0, 5))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(icon, color: AppPalette.primary), const SizedBox(width: 10), Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppPalette.ink)))]),
          const SizedBox(height: 5),
          Text(subtitle, style: const TextStyle(fontSize: 11.5, color: AppPalette.muted, height: 1.4)),
          const SizedBox(height: 17),
          child,
        ]),
      );

  /// Muestra un campo de fecha con selector de calendario.
  /// Escribe la fecha seleccionada en el controlador recibido.
  /// Mantiene el formato AAAA-MM-DD utilizado por los ciclos.
  Widget _dateField(BuildContext context, TextEditingController controller, String label) => TextField(
        controller: controller,
        readOnly: true,
        onTap: () async {
          final current = DateTime.tryParse(controller.text) ?? DateTime.now();
          final selected = await showDatePicker(context: context, initialDate: current, firstDate: DateTime(2020), lastDate: DateTime(2045), helpText: label);
          if (selected != null) controller.text = '${selected.year.toString().padLeft(4, '0')}-${selected.month.toString().padLeft(2, '0')}-${selected.day.toString().padLeft(2, '0')}';
        },
        decoration: InputDecoration(labelText: label, hintText: 'AAAA-MM-DD', prefixIcon: const Icon(Icons.calendar_month_outlined)),
      );

  /// Muestra un mensaje temporal sobre el resultado de una operación.
  /// Distingue los avisos informativos de los errores.
  /// Comunica el resultado sin modificar otros datos de la pantalla.
  void _message(String message, {bool error = false}) => AppMessage.show(context, message, isError: error);

  /// Limpia el prefijo técnico de las excepciones mostradas al usuario.
  /// Conserva la explicación que proporciona el repositorio.
  /// Devuelve un mensaje comprensible para la interfaz.
  String _cleanError(Object error) => error.toString().replaceFirst('Exception: ', '');
}
