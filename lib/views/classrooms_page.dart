import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/app_user.dart';
import '../services/declaration_repository.dart';
import '../widgets/app_message.dart';

/// Muestra el catálogo de aulas disponible para el usuario.
/// Permite consultar horarios y ofrece edición solo a los roles autorizados.
/// Utiliza el repositorio para cargar y actualizar la información.
class ClassroomsPage extends StatefulWidget {
  /// Crea una instancia de ClassroomsPage.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const ClassroomsPage({
    super.key,
    required this.repository,
    required this.currentUser,
  });

  final DeclarationRepository repository;
  final AppUser currentUser;

  /// Crea el objeto que administra el estado del componente.
  /// Asocia la pantalla con la clase que controla sus cambios.
  /// Devuelve la instancia de estado que utilizará Flutter.
  @override
  State<ClassroomsPage> createState() => _ClassroomsPageState();
}

/// Controla la carga y las acciones del catálogo de aulas.
/// Gestiona actualización, disponibilidad y edición administrativa.
/// Mantiene la pantalla sincronizada con los datos del repositorio.
class _ClassroomsPageState extends State<ClassroomsPage> {
  late Future<List<Map<String, dynamic>>> _classroomsFuture;
  bool _busy = false;

  /// Obtiene el valor calculado de _isAdmin.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  bool get _isAdmin => widget.currentUser.role == UserRole.admin;

  /// Inicializa el estado del componente al crearse.
  /// Prepara los controladores y las consultas que necesita la pantalla.
  /// Deja el widget listo para cargar y mostrar los datos.
  @override
  void initState() {
    super.initState();
    _reload();
    if (_isAdmin) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _prepareAvailabilityIndex());
    }
  }

  /// Vuelve a consultar los datos para actualizar la pantalla.
  /// Solicita al repositorio la información más reciente.
  /// Permite mostrar los cambios después de una operación.
  void _reload() {
    _classroomsFuture = widget.repository.listClassrooms(
      campusId: _isAdmin ? null : widget.currentUser.campusId,
      activeOnly: false,
    );
  }


  /// Gestiona la operación prepare Availability Index.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _prepareAvailabilityIndex() async {
    try {
      // La migración se ejecuta una sola vez por versión; los demás usuarios
      // nunca reconstruyen el índice ni necesitan leer solicitudes ajenas.
      await widget.repository.listClassroomRequests(widget.currentUser);
    } catch (error) {
      if (mounted) {
        _message(
          'No se pudo sincronizar la agenda: ${_cleanError(error)}',
          error: true,
        );
      }
    }
  }

  /// Gestiona la operación refresh.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _refresh() async {
    setState(_reload);
    try {
      await _classroomsFuture;
    } catch (_) {
      // FutureBuilder mostrará el error en la pantalla.
    }
  }

  /// Muestra un mensaje relacionado con la operación de aulas.
  /// Presenta el texto con el estilo correspondiente al resultado.
  /// Mantiene a la persona usuaria informada sobre el estado de la acción.
  void _message(String text, {bool error = false}) {
    if (mounted) AppMessage.show(context, text, isError: error);
  }

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _introPanel(),
        const SizedBox(height: 18),
        _sectionPanel(
          title: _isAdmin ? 'Catálogo de aulas' : 'Aulas de mi sede',
          icon: Icons.meeting_room_outlined,
          action: _isAdmin
              ? FilledButton.icon(
                  onPressed: _busy ? null : () => _editClassroom(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Agregar aula'),
                )
              : IconButton(
                  tooltip: 'Actualizar aulas',
                  onPressed: _busy ? null : _refresh,
                  icon: const Icon(Icons.refresh),
                ),
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _classroomsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (snapshot.hasError) {
                return _messageText(
                  'No se pudieron cargar las aulas: ${_cleanError(snapshot.error!)}',
                  isError: true,
                );
              }
              final rooms = snapshot.data ?? const <Map<String, dynamic>>[];
              if (rooms.isEmpty) {
                return _messageText(_isAdmin
                    ? 'Todavía no hay aulas registradas. Agregue la primera para comenzar.'
                    : 'Todavía no hay aulas registradas para su sede.');
              }
              return Column(
                children: rooms.map(_roomCard).toList(),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Gestiona la operación intro Panel.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _introPanel() => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: [AppPalette.ink, AppPalette.primary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.meeting_room_outlined, color: Colors.white, size: 32),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Aulas y horarios semanales',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 5),
                  Text(
                    'Seleccione un aula para abrir su agenda semanal. Las solicitudes pendientes bloquean temporalmente el espacio; la reserva queda aprobada cuando la declaración se finaliza en RR. HH.',
                    style: TextStyle(
                      color: Colors.white70,
                      height: 1.45,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  /// Gestiona la operación section Panel.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _sectionPanel({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? action,
  }) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppPalette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: AppPalette.primary, size: 22),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppPalette.ink,
                    ),
                  ),
                ),
                if (action != null) action,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      );

  /// Gestiona la operación room Card.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _roomCard(Map<String, dynamic> room) {
    final active = room['active'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppPalette.surfaceAlt,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppPalette.border),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: _busy ? null : () => _openSchedule(room),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: AppPalette.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.meeting_room_outlined,
                    color: AppPalette.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (room['name'] ?? 'Aula').toString(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppPalette.ink,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${room['campusName'] ?? ''} · ${room['building'] ?? 'Ubicación no indicada'} · Capacidad: ${room['capacity'] ?? 0}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppPalette.muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        active ? 'Activa · Máximo de 72 h disponibles por semana' : 'Aula inactiva',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: active
                              ? AppPalette.success
                              : AppPalette.danger,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Lunes a sábado, 07:00–20:00 · Descanso 12:00–13:00',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppPalette.muted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Seleccionar para ver horario semanal',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppPalette.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_isAdmin)
                  IconButton(
                    tooltip: 'Modificar aula',
                    onPressed: _busy ? null : () => _editClassroom(room),
                    icon: const Icon(
                      Icons.edit_outlined,
                      color: AppPalette.primary,
                    ),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.only(top: 8, left: 5),
                    child: Icon(Icons.chevron_right, color: AppPalette.primary),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Gestiona la operación open Schedule.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _openSchedule(Map<String, dynamic> room) async {
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ClassroomScheduleDialog(
        repository: widget.repository,
        currentUser: widget.currentUser,
        classroom: room,
        onRemoveStart: () {
          if (mounted) setState(() => _busy = true);
        },
        onRemoveEnd: () {
          if (mounted) setState(() => _busy = false);
        },
      ),
    );
    if (mounted) await _refresh();
  }

  /// Gestiona la operación edit Classroom.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _editClassroom([Map<String, dynamic>? room]) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ClassroomEditor(initialRoom: room),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.saveClassroom(
        id: (room?['id'] ?? '').toString(),
        name: result['name'] as String,
        campusId: result['campusId'] as String,
        building: result['building'] as String,
        capacity: result['capacity'] as int,
        weeklyHours: const <Map<String, String>>[],
        active: result['active'] as bool,
      );
      _message(room == null ? 'Aula registrada.' : 'Aula actualizada.');
      await _refresh();
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Construye un aviso visual con el mensaje recibido.
  /// Aplica el estilo correspondiente a información o error.
  /// Devuelve el componente que se muestra en la pantalla.
  Widget _messageText(String value, {bool isError = false}) => Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          value,
          style: TextStyle(
            color: isError ? AppPalette.danger : AppPalette.muted,
            fontSize: 12.5,
          ),
        ),
      );

  /// Prepara un error técnico para mostrarlo de forma comprensible.
  /// Elimina prefijos o detalles redundantes del mensaje recibido.
  /// Devuelve el texto usado por los avisos de la interfaz.
  String _cleanError(Object error) => error.toString().replaceFirst('Exception: ', '');
}

/// Presenta el horario semanal de un aula.
/// Organiza los bloques por día, franja y período académico.
/// Permite consultar reservas y ejecutar retiros cuando el rol lo permite.
class _ClassroomScheduleDialog extends StatefulWidget {
  /// Crea una instancia de _ClassroomScheduleDialog.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const _ClassroomScheduleDialog({
    required this.repository,
    required this.currentUser,
    required this.classroom,
    required this.onRemoveStart,
    required this.onRemoveEnd,
  });

  final DeclarationRepository repository;
  final AppUser currentUser;
  final Map<String, dynamic> classroom;
  final VoidCallback onRemoveStart;
  final VoidCallback onRemoveEnd;

  /// Crea el objeto que administra el estado del componente.
  /// Asocia la pantalla con la clase que controla sus cambios.
  /// Devuelve la instancia de estado que utilizará Flutter.
  @override
  State<_ClassroomScheduleDialog> createState() => _ClassroomScheduleDialogState();
}

/// Administra los datos y las interacciones del horario semanal.
/// Carga las reservas y calcula el estado de cada celda de la agenda.
/// Actualiza la vista después de una operación permitida.
class _ClassroomScheduleDialogState extends State<_ClassroomScheduleDialog> {
  static const List<String> _days = [
    'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'
  ];

  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _availability = [];
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _periods = [];
  String _selectedPeriodId = '';
  String _selectedPeriodName = '';
  String _legacyPeriodId = '';

  /// Obtiene el valor calculado de _canRemove.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  bool get _canRemove => widget.currentUser.role != UserRole.declarant;
  /// Obtiene el valor calculado de _campusId.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  String get _campusId => (widget.classroom['campusId'] ?? '').toString();
  /// Obtiene el valor calculado de _classroomId.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  String get _classroomId => (widget.classroom['id'] ?? '').toString();

  /// Inicializa el estado del componente al crearse.
  /// Prepara los controladores y las consultas que necesita la pantalla.
  /// Deja el widget listo para cargar y mostrar los datos.
  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Gestiona la operación load.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      // El administrador puede reparar el índice; los demás solo leen los datos permitidos para su rol.
      final periods = await widget.repository.listPeriods();
      final defaultPeriod = await widget.repository.getActivePeriod();
      final canReadRequests = widget.currentUser.role == UserRole.admin ||
          widget.currentUser.role == UserRole.supervisor ||
          widget.currentUser.role == UserRole.hr;
      final requests = canReadRequests
          ? await widget.repository.listClassroomRequests(widget.currentUser)
          : <Map<String, dynamic>>[];
      final availability = await widget.repository.listClassroomAvailability(
        campusId: _campusId,
        classroomId: _classroomId,
      );
      if (!mounted) return;
      final defaultId = (defaultPeriod['id'] ?? defaultPeriod['periodId'] ?? '').toString();
      final defaultName = (defaultPeriod['name'] ?? '').toString();
      final existingSelection = periods.where((period) =>
          (period['id'] ?? period['periodId'] ?? '').toString() == _selectedPeriodId).toList();
      final defaultMatches = periods.where((period) =>
          (period['id'] ?? period['periodId'] ?? '').toString() == defaultId).toList();
      final selected = existingSelection.isNotEmpty
          ? existingSelection.first
          : (defaultMatches.isNotEmpty ? defaultMatches.first : null);
      setState(() {
        _periods = periods;
        if (_selectedPeriodId.isEmpty) {
          _selectedPeriodId = (selected?['id'] ?? selected?['periodId'] ?? defaultId).toString();
          _selectedPeriodName = (selected?['name'] ?? defaultName).toString();
        }
        _legacyPeriodId = defaultId;
        _requests = requests;
        _availability = availability;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 16, 8),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
      title: Row(
        children: [
          const Icon(Icons.calendar_month_outlined, color: AppPalette.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Horario semanal · ${widget.classroom['name'] ?? 'Aula'}'),
          ),
          IconButton(
            tooltip: 'Actualizar agenda',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      content: SizedBox(
        width: 1020,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: _loading
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                )
              : _error != null
                  ? _loadError()
                  : SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${widget.classroom['campusName'] ?? ''} · ${widget.classroom['building'] ?? 'Ubicación no indicada'} · Capacidad: ${widget.classroom['capacity'] ?? 0}',
                            style: const TextStyle(
                              color: AppPalette.muted,
                              fontSize: 12,
                            ),
                          ),
                          if (widget.classroom['active'] != true) ...[
                            const SizedBox(height: 10),
                            const _ScheduleNotice(
                              message: 'Esta aula está inactiva. Los horarios anteriores se muestran como historial, pero no se pueden solicitar nuevos espacios.',
                              warning: true,
                            ),
                          ],
                          const SizedBox(height: 14),
                          DropdownButtonFormField<String>(
                            value: _periods.any((period) => (period['id'] ?? period['periodId'] ?? '').toString() == _selectedPeriodId)
                                ? _selectedPeriodId
                                : null,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Período académico',
                              prefixIcon: Icon(Icons.event_note_outlined),
                              border: OutlineInputBorder(),
                            ),
                            items: _periods.map((period) {
                              final id = (period['id'] ?? period['periodId'] ?? '').toString();
                              return DropdownMenuItem<String>(
                                value: id,
                                child: Text((period['name'] ?? id).toString()),
                              );
                            }).toList(),
                            onChanged: (value) {
                              if (value == null) return;
                              final found = _periods.where((period) =>
                                  (period['id'] ?? period['periodId'] ?? '').toString() == value).toList();
                              if (found.isEmpty) return;
                              setState(() {
                                _selectedPeriodId = value;
                                _selectedPeriodName = (found.first['name'] ?? '').toString();
                              });
                            },
                          ),
                          const SizedBox(height: 12),
                          const Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              _LegendItem(color: AppPalette.scheduleFree, label: 'Libre'),
                              _LegendItem(color: AppPalette.schedulePending, label: 'Pendiente'),
                              _LegendItem(color: AppPalette.scheduleReserved, label: 'Reservado'),
                              _LegendItem(color: AppPalette.scheduleBreak, label: 'Descanso'),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                              width: 970,
                              child: _buildTimetable(),
                            ),
                          ),
                          const SizedBox(height: 18),
                          _buildRemovalHistory(),
                        ],
                      ),
                    ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }

  /// Gestiona la operación load Error.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _loadError() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline, color: AppPalette.danger, size: 30),
            const SizedBox(height: 8),
            const Text(
              'No se pudo cargar la agenda del aula.',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(_error ?? 'Error desconocido.'),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ),
          ],
        ),
      );

  /// Construye la tabla semanal del aula seleccionada.
  /// Organiza días, franjas, descanso y reservas del período activo en la vista.
  /// Permite distinguir espacios libres y horarios ocupados.
  Widget _buildTimetable() {
    final rows = <TableRow>[
      TableRow(
        children: [
          _headerCell('Horario'),
          ..._days.map(_headerCell),
        ],
      ),
    ];
    for (var hour = 7; hour < 20; hour++) {
      rows.add(TableRow(
        children: [
          _timeCell(hour),
          ..._days.map((day) => _scheduleCell(day, hour)),
        ],
      ));
    }
    return Table(
      border: TableBorder.all(color: AppPalette.border, width: 1),
      columnWidths: const {
        0: FixedColumnWidth(125),
        1: FlexColumnWidth(),
        2: FlexColumnWidth(),
        3: FlexColumnWidth(),
        4: FlexColumnWidth(),
        5: FlexColumnWidth(),
        6: FlexColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: rows,
    );
  }

  /// Gestiona la operación header Cell.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _headerCell(String value) => Container(
        height: 40,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        color: AppPalette.secondary,
        child: Text(
          value,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
      );

  /// Gestiona la operación time Cell.
  /// Prepara o transforma los valores que necesita la presentación.
  /// Devuelve el texto, color o dato visual utilizado por la interfaz.
  Widget _timeCell(int hour) => Container(
        height: 42,
        alignment: Alignment.center,
        color: AppPalette.background,
        child: Text(
          '${_two(hour)}:00–${_two(hour + 1)}:00',
          style: const TextStyle(fontSize: 11, color: AppPalette.ink),
        ),
      );

  /// Muestra el estado de una franja horaria del aula.
  /// Considera las reservas y el descanso institucional.
  /// Permite abrir los detalles cuando existe una reserva.
  Widget _scheduleCell(String day, int hour) {
    if (hour == 12) {
      return Container(
        height: 42,
        alignment: Alignment.center,
        color: AppPalette.scheduleBreak,
        child: const Text(
          'Descanso',
          style: TextStyle(fontSize: 10, color: AppPalette.scheduleBreakText),
        ),
      );
    }
    final occupied = _reservationsForCell(day, hour);
    if (occupied.isEmpty) {
      return Container(
        height: 42,
        alignment: Alignment.center,
        color: AppPalette.scheduleFree,
        child: const Text(
          'Libre',
          style: TextStyle(fontSize: 10.5, color: AppPalette.scheduleFreeText),
        ),
      );
    }
    final statuses = occupied.map((item) => (item['status'] ?? 'PENDIENTE').toString()).toSet();
    final pending = statuses.contains('PENDIENTE');
    final color = pending ? AppPalette.schedulePending : AppPalette.scheduleReserved;
    final label = occupied.length > 1
        ? '${occupied.length} reservas'
        : pending
            ? 'Pendiente'
            : 'Reservado';
    final visibleNames = occupied
        .map((reservation) => (_requestForAvailability(reservation)?['ownerName'] ?? reservation['ownerName'] ?? '').toString().trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList();
    return Material(
      color: color,
      child: InkWell(
        onTap: () => _showReservationDetails(occupied, day, hour),
        child: Container(
          height: 42,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: pending ? AppPalette.schedulePendingText : AppPalette.scheduleReservedText,
                ),
              ),
              if (occupied.length == 1 && visibleNames.isNotEmpty)
                Text(
                  visibleNames.first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 8.5, color: AppPalette.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Busca las reservas que ocupan una celda de la agenda.
  /// Compara el día y el intervalo con los bloques guardados.
  /// Devuelve las solicitudes que corresponden a esa franja.
  List<Map<String, dynamic>> _reservationsForCell(String day, int hour) {
    final start = hour * 60;
    final end = (hour + 1) * 60;
    return _availability.where((reservation) {
      final status = (reservation['status'] ?? '').toString();
      if (status != 'PENDIENTE' && status != 'APROBADA') return false;
      final reservationPeriodId = (reservation['periodId'] ?? '').toString().trim();
      final reservationPeriodName = (reservation['period'] ?? reservation['periodName'] ?? '').toString().trim();
      var effectivePeriodId = reservationPeriodId;
      if (effectivePeriodId.isEmpty && reservationPeriodName.isNotEmpty) {
        final matchingPeriod = _periods.where((period) => (period['name'] ?? '').toString() == reservationPeriodName).toList();
        effectivePeriodId = matchingPeriod.isNotEmpty
            ? (matchingPeriod.first['id'] ?? matchingPeriod.first['periodId'] ?? '').toString()
            : reservationPeriodName.toLowerCase()
                .replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i')
                .replaceAll('ó', 'o').replaceAll('ú', 'u')
                .replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
      }
      if (effectivePeriodId.isEmpty) effectivePeriodId = _legacyPeriodId;
      if (_selectedPeriodId.isNotEmpty && effectivePeriodId.isNotEmpty && effectivePeriodId != _selectedPeriodId) return false;
      if (_selectedPeriodId.isNotEmpty && effectivePeriodId.isEmpty && _selectedPeriodName.isNotEmpty && reservationPeriodName != _selectedPeriodName) return false;
      return _slots(reservation['weeklyHours']).any((slot) {
        if (slot['day'] != day) return false;
        final slotStart = _minutes(slot['startTime'] ?? '');
        final slotEnd = _minutes(slot['endTime'] ?? '');
        return slotStart >= 0 && slotEnd > slotStart && start < slotEnd && end > slotStart;
      });
    }).toList();
  }

  /// Abre los detalles de las reservas de la franja seleccionada.
  /// Presenta la información disponible para el usuario autorizado.
  /// Permite revisar o retirar un bloque si los permisos lo permiten.
  Future<void> _showReservationDetails(
    List<Map<String, dynamic>> selected,
    String day,
    int hour,
  ) async {
    final removed = await showDialog<bool>(
      context: context,
      builder: (_) => _ReservationDetailsDialog(
        selectedReservations: selected,
        requests: _requests,
        currentUser: widget.currentUser,
        clickedDay: day,
        clickedHour: hour,
        onRemove: _removeBlock,
      ),
    );
    await _load();
    if (removed == true && mounted) {
      AppMessage.show(context, 'El bloque se retiró de la agenda y quedó registrado en el historial.');
    }
  }

  /// Solicita retirar un bloque de una reserva específica.
  /// Recoge el motivo y comprueba el resultado de la operación.
  /// Actualiza la agenda y el historial cuando el retiro finaliza.
  Future<bool> _removeBlock(
    BuildContext detailContext,
    Map<String, dynamic> request,
    Map<String, String> slot,
  ) async {
    final reason = await showDialog<String>(
      context: detailContext,
      barrierDismissible: false,
      builder: (_) => const _RemovalReasonDialog(),
    );
    if (reason == null || reason.trim().isEmpty) return false;
    widget.onRemoveStart();
    try {
      await widget.repository.removeClassroomScheduleBlock(
        requestId: (request['id'] ?? request['requestId'] ?? '').toString(),
        slot: slot,
        actor: widget.currentUser,
        reason: reason,
      );
      return true;
    } catch (error) {
      if (detailContext.mounted) {
        AppMessage.show(
          detailContext,
          error.toString().replaceFirst('Exception: ', ''),
          isError: true,
        );
      }
      return false;
    } finally {
      widget.onRemoveEnd();
    }
  }

  /// Muestra el historial de bloques retirados del aula.
  /// Presenta las franjas, el motivo y los datos del retiro disponibles.
  /// Permite consultar las modificaciones anteriores de la reserva.
  Widget _buildRemovalHistory() {
    final entries = <Map<String, dynamic>>[];
    for (final request in _requests.where((item) {
      if (item['classroomId'] != _classroomId) return false;
      final requestPeriod = (item['periodId'] ?? '').toString().trim();
      final requestPeriodName = (item['period'] ?? item['periodName'] ?? '').toString().trim();
      if (_selectedPeriodId.isEmpty) return true;
      if (requestPeriod.isNotEmpty) return requestPeriod == _selectedPeriodId;
      if (requestPeriodName.isNotEmpty) return requestPeriodName == _selectedPeriodName;
      // Solo reservas realmente antiguas, sin ID ni nombre de ciclo, usan el período heredado.
      return _legacyPeriodId.isNotEmpty && _legacyPeriodId == _selectedPeriodId;
    })) {
      final removed = ((request['removedSlots'] as List?) ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      for (final item in removed) {
        entries.add({'request': request, 'removed': item});
      }
    }
    entries.sort((a, b) =>
        (b['removed']['removedAt'] ?? '').toString().compareTo(
            (a['removed']['removedAt'] ?? '').toString()));
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: entries.isNotEmpty,
      leading: const Icon(Icons.history, color: AppPalette.primary),
      title: Text('Historial de bloques retirados (${entries.length})'),
      subtitle: const Text('Los bloques retirados ya no ocupan el aula; el motivo queda registrado.'),
      children: entries.isEmpty
          ? const [
              Padding(
                padding: EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Todavía no se han retirado bloques de esta aula.'),
                ),
              ),
            ]
          : entries.map((entry) {
              final request = entry['request'] as Map<String, dynamic>;
              final removed = entry['removed'] as Map<String, dynamic>;
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: const Icon(Icons.event_busy_outlined, color: AppPalette.danger),
                title: Text(
                  '${removed['day'] ?? ''} ${removed['startTime'] ?? ''}–${removed['endTime'] ?? ''} · ${(request['ownerName'] ?? 'Profesor no visible para este rol').toString()}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Motivo: ${(removed['reason'] ?? 'No indicado').toString()}\nRetirado por: ${(removed['removedByName'] ?? 'Usuario autorizado').toString()} · ${(removed['removedAt'] ?? '').toString()}',
                  style: const TextStyle(fontSize: 11),
                ),
                isThreeLine: true,
              );
            }).toList(),
    );
  }

  /// Gestiona la operación request For Availability.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Map<String, dynamic>? _requestForAvailability(Map<String, dynamic> availability) {
    final id = (availability['requestId'] ?? availability['id'] ?? '').toString();
    for (final request in _requests) {
      if ((request['id'] ?? request['requestId'] ?? '').toString() == id) return request;
    }
    return null;
  }

  /// Gestiona la operación slots.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  List<Map<String, String>> _slots(dynamic value) => ((value as List?) ?? const [])
      .whereType<Map>()
      .map((item) => Map<String, String>.from(
            item.map((key, value) => MapEntry(key.toString(), value.toString())),
          ))
      .toList();

  /// Convierte una hora al número de minutos desde medianoche.
  /// Separa las partes de hora para realizar comparaciones de intervalos.
  /// Devuelve el valor numérico utilizado por la agenda.
  int _minutes(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) return -1;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) return -1;
    return hour * 60 + minute;
  }

  /// Asegura que un número se muestre con dos dígitos.
  /// Añade un cero inicial cuando el valor es menor que diez.
  /// Devuelve el texto utilizado para representar la hora.
  String _two(int value) => value.toString().padLeft(2, '0');
}

/// Muestra los detalles de las reservas de un bloque horario.
/// Presenta la información de los profesores y solicitudes seleccionadas.
/// Incluye las acciones de retiro disponibles según los permisos.
class _ReservationDetailsDialog extends StatelessWidget {
  /// Crea una instancia de _ReservationDetailsDialog.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const _ReservationDetailsDialog({
    required this.selectedReservations,
    required this.requests,
    required this.currentUser,
    required this.clickedDay,
    required this.clickedHour,
    required this.onRemove,
  });

  final List<Map<String, dynamic>> selectedReservations;
  final List<Map<String, dynamic>> requests;
  final AppUser currentUser;
  final String clickedDay;
  final int clickedHour;
  final Future<bool> Function(
    BuildContext context,
    Map<String, dynamic> request,
    Map<String, String> slot,
  ) onRemove;

  /// Obtiene el valor calculado de _canRemove.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  bool get _canRemove => currentUser.role != UserRole.declarant;

  /// Gestiona la operación slots.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  List<Map<String, String>> _slots(dynamic value) => ((value as List?) ?? const [])
      .whereType<Map>()
      .map((item) => Map<String, String>.from(
            item.map((key, value) => MapEntry(key.toString(), value.toString())),
          ))
      .toList();

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Reservas · $clickedDay ${clickedHour.toString().padLeft(2, '0')}:00'),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: selectedReservations.map((availability) {
                final requestId = (availability['requestId'] ?? availability['id'] ?? '').toString();
                Map<String, dynamic>? request;
                for (final item in requests) {
                  if ((item['id'] ?? item['requestId'] ?? '').toString() == requestId) {
                    request = item;
                    break;
                  }
                }
                final status = (availability['status'] ?? 'PENDIENTE').toString();
                final slots = _slots(request?['weeklyHours'] ?? availability['weeklyHours']);
                final statusText = request == null
                    ? ((availability['reservationType'] ?? '') == 'DRAFT'
                        ? 'Reserva temporal de un borrador'
                        : 'Horario ocupado · detalles de la solicitud protegidos')
                    : status == 'APROBADA'
                        ? 'Aprobada al finalizar la declaración'
                        : 'Pendiente de completar la revisión de la declaración';
                final removedSlots = ((request?['removedSlots'] as List?) ?? const [])
                    .whereType<Map>()
                    .map((item) => Map<String, dynamic>.from(item))
                    .toList();
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: AppPalette.surfaceAlt,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppPalette.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (request?['ownerName'] ?? availability['ownerName'] ?? (status == 'APROBADA' ? 'Reserva aprobada' : 'Reserva pendiente')).toString(),
                        style: const TextStyle(fontWeight: FontWeight.w800, color: AppPalette.ink),
                      ),
                      const SizedBox(height: 4),
                      Text(statusText, style: const TextStyle(fontSize: 12, color: AppPalette.muted)),
                      const SizedBox(height: 10),
                      ...slots.map((slot) {
                        final canRemoveThis = _canRemove && request != null &&
                            ['PENDIENTE', 'APROBADA'].contains(status) && request['status'] == status;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              const Icon(Icons.schedule, size: 17, color: AppPalette.primary),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  '${slot['day']} ${slot['startTime']}–${slot['endTime']}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (canRemoveThis)
                                TextButton.icon(
                                  onPressed: () async {
                                    final removed = await onRemove(context, request!, slot);
                                    if (removed && context.mounted) Navigator.pop(context, true);
                                  },
                                  icon: const Icon(Icons.event_busy_outlined, size: 16),
                                  label: const Text('Retirar'),
                                ),
                            ],
                          ),
                        );
                      }),
                      if (removedSlots.isNotEmpty) ...[
                        const Divider(),
                        const Text('Bloques retirados anteriormente', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                        ...removedSlots.map((removed) => Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                '${removed['day']} ${removed['startTime']}–${removed['endTime']} · ${(removed['reason'] ?? '').toString()}',
                                style: const TextStyle(fontSize: 11, color: AppPalette.danger),
                              ),
                            )),
                      ],
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cerrar')),
        ],
      );
}

/// Representa un elemento de la leyenda de colores de la agenda.
/// Relaciona un color con una descripción breve.
/// Ayuda a interpretar los estados de las celdas horarias.
class _LegendItem extends StatelessWidget {
  /// Crea una instancia de _LegendItem.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const _LegendItem({required this.color, required this.label});
  final Color color;
  final String label;

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3), border: Border.all(color: AppPalette.border) ),
          ),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 11, color: AppPalette.muted)),
        ],
      );
}

/// Muestra una nota informativa relacionada con la agenda.
/// Explica una regla o condición que debe conocer la persona usuaria.
/// Mantiene el aviso dentro del diseño común de la aplicación.
class _ScheduleNotice extends StatelessWidget {
  /// Crea una instancia de _ScheduleNotice.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const _ScheduleNotice({required this.message, this.warning = false});
  final String message;
  final bool warning;

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: warning ? AppPalette.warningSoft : AppPalette.primarySoft,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(message, style: const TextStyle(fontSize: 12)),
      );
}

/// Presenta el formulario para crear o editar un aula.
/// Permite ingresar los datos generales y el horario semanal permitido.
/// Devuelve los valores para que el repositorio los guarde.
class _ClassroomEditor extends StatefulWidget {
  /// Crea una instancia de _ClassroomEditor.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const _ClassroomEditor({this.initialRoom});
  final Map<String, dynamic>? initialRoom;

  /// Crea el objeto que administra el estado del componente.
  /// Asocia la pantalla con la clase que controla sus cambios.
  /// Devuelve la instancia de estado que utilizará Flutter.
  @override
  State<_ClassroomEditor> createState() => _ClassroomEditorState();
}

/// Controla los campos del formulario de aula.
/// Inicializa los datos y valida la información ingresada.
/// Prepara el resultado para guardarlo desde la pantalla de aulas.
class _ClassroomEditorState extends State<_ClassroomEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _buildingController;
  late final TextEditingController _capacityController;
  late String _campusId;
  late bool _active;

  /// Inicializa el estado del componente al crearse.
  /// Prepara los controladores y las consultas que necesita la pantalla.
  /// Deja el widget listo para cargar y mostrar los datos.
  @override
  void initState() {
    super.initState();
    final room = widget.initialRoom;
    _nameController = TextEditingController(text: (room?['name'] ?? '').toString());
    _buildingController = TextEditingController(text: (room?['building'] ?? '').toString());
    _capacityController = TextEditingController(text: (room?['capacity'] ?? 30).toString());
    _campusId = (room?['campusId'] ?? 'sur').toString();
    _active = room?['active'] != false;
  }

  /// Libera los recursos utilizados por el componente.
  /// Cierra controladores y suscripciones que ya no se necesitan.
  /// Evita mantener recursos activos cuando se abandona la pantalla.
  @override
  void dispose() {
    _nameController.dispose();
    _buildingController.dispose();
    _capacityController.dispose();
    super.dispose();
  }

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.initialRoom == null ? 'Registrar aula' : 'Modificar aula'),
        content: SizedBox(
          width: 620,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(labelText: 'Nombre o código del aula', border: OutlineInputBorder()),
                    validator: (value) => (value ?? '').trim().isEmpty ? 'Digite el nombre del aula.' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _campusId,
                    decoration: const InputDecoration(labelText: 'Sede', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'sur', child: Text('Sede del Sur')),
                      DropdownMenuItem(value: 'pacifico', child: Text('Sede del Pacífico')),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _campusId = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _buildingController,
                    decoration: const InputDecoration(labelText: 'Edificio o ubicación', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _capacityController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Capacidad (personas)', border: OutlineInputBorder()),
                    validator: (value) {
                      final capacity = int.tryParse((value ?? '').trim());
                      return capacity == null || capacity < 1 || capacity > 500
                          ? 'Indique una capacidad entre 1 y 500.'
                          : null;
                    },
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppPalette.primarySoft, borderRadius: BorderRadius.circular(10)),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.schedule, color: AppPalette.primary),
                        SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            'Todas las aulas tienen el mismo horario: lunes a sábado, de 07:00 a 20:00, con descanso de 12:00 a 13:00. No es necesario configurarlo.',
                            style: TextStyle(fontSize: 12, color: AppPalette.primaryDark),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _active,
                    onChanged: (value) => setState(() => _active = value),
                    title: const Text('Aula activa'),
                    subtitle: const Text('Las aulas inactivas no pueden recibir nuevas solicitudes.'),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (!_formKey.currentState!.validate()) return;
              Navigator.pop(context, <String, dynamic>{
                'name': _nameController.text.trim(),
                'campusId': _campusId,
                'building': _buildingController.text.trim(),
                'capacity': int.parse(_capacityController.text.trim()),
                'active': _active,
              });
            },
            child: const Text('Guardar aula'),
          ),
        ],
      );
}

/// Solicita el motivo para retirar un bloque de una reserva.
/// Impide confirmar la operación cuando falta el motivo requerido.
/// Devuelve la justificación que se conservará en el historial.
class _RemovalReasonDialog extends StatefulWidget {
  /// Crea una instancia de _RemovalReasonDialog.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const _RemovalReasonDialog();

  /// Crea el objeto que administra el estado del componente.
  /// Asocia la pantalla con la clase que controla sus cambios.
  /// Devuelve la instancia de estado que utilizará Flutter.
  @override
  State<_RemovalReasonDialog> createState() => _RemovalReasonDialogState();
}

/// Controla el formulario del motivo de retiro.
/// Gestiona el texto escrito y las acciones de cancelar o confirmar.
/// Entrega una respuesta al diálogo que solicitó la justificación.
class _RemovalReasonDialogState extends State<_RemovalReasonDialog> {
  final _controller = TextEditingController();
  String? _error;

  /// Libera los recursos utilizados por el componente.
  /// Cierra controladores y suscripciones que ya no se necesitan.
  /// Evita mantener recursos activos cuando se abandona la pantalla.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Retirar bloque aprobado'),
        content: TextField(
          controller: _controller,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Motivo de la retirada',
            hintText: 'Explique por qué se libera este horario...',
            errorText: _error,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (_controller.text.trim().isEmpty) {
                setState(() => _error = 'Escriba el motivo de la retirada.');
                return;
              }
              Navigator.pop(context, _controller.text.trim());
            },
            child: const Text('Retirar bloque'),
          ),
        ],
      );
}
