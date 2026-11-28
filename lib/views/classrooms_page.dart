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
    final wasBusy = _busy;
    if (!wasBusy && mounted) setState(() => _busy = true);
    try {
      // Consulta primero; conserva las tarjetas visibles mientras llegan los datos nuevos.
      final classrooms = await widget.repository.listClassrooms(
        campusId: _isAdmin ? null : widget.currentUser.campusId,
        activeOnly: false,
      );
      if (mounted) {
        setState(() => _classroomsFuture = Future.value(classrooms));
      }
    } catch (error) {
      _message('No se pudo actualizar la lista de aulas: ${_cleanError(error)}', error: true);
    } finally {
      if (mounted && !wasBusy) setState(() => _busy = false);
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
              if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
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
          color: AppPalette.primaryDark,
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
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppPalette.border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x090E3854),
              blurRadius: 18,
              offset: Offset(0, 5),
            ),
          ],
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
            if (_busy) ...[
              const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: 8),
            ],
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
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppPalette.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x070E3854),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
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
                if (_isAdmin) ...[
                  IconButton(
                    tooltip: active ? 'Desactivar aula' : 'Activar aula',
                    onPressed: _busy ? null : () => _toggleClassroom(room, !active),
                    icon: Icon(
                      active ? Icons.toggle_on_rounded : Icons.toggle_off_rounded,
                      size: 27,
                      color: active ? AppPalette.success : AppPalette.danger,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Modificar aula',
                    onPressed: _busy ? null : () => _editClassroom(room),
                    icon: const Icon(Icons.edit_outlined, color: AppPalette.primary),
                  ),
                ]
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
    // Cerrar la agenda no modifica el catálogo de aulas; no se recarga la lista.
  }

  /// Activa o desactiva un aula completa.
  /// Conserva las reservas existentes y solicita confirmación al administrador.
  /// Impide que se generen nuevas reservas cuando el aula queda inactiva.
  Future<void> _toggleClassroom(Map<String, dynamic> room, bool active) async {
    final name = (room['name'] ?? 'el aula').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(active ? 'Activar aula' : 'Desactivar aula'),
        content: Text(active
            ? '¿Desea activar "$name" para nuevas solicitudes?'
            : '¿Desea desactivar "$name"? Las reservas e historial se conservan, pero no se aceptarán nuevos horarios.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: active ? AppPalette.primary : AppPalette.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(active ? 'Activar aula' : 'Desactivar aula'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await widget.repository.saveClassroom(
        id: (room['id'] ?? '').toString(),
        name: (room['name'] ?? '').toString(),
        campusId: (room['campusId'] ?? '').toString(),
        building: (room['building'] ?? '').toString(),
        capacity: (room['capacity'] as num?)?.toInt() ?? 1,
        weeklyHours: const <Map<String, String>>[],
        active: active,
      );
      _message(active ? 'Aula activada.' : 'Aula desactivada.');
      await _refresh();
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Gestiona la operación edit Classroom.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _editClassroom([Map<String, dynamic>? room]) async {
    final List<Map<String, dynamic>> campuses;
    try {
      await widget.repository.ensureDefaultCampuses();
      campuses = await widget.repository.listCampuses();
    } catch (error) {
      _message(_cleanError(error), error: true);
      return;
    }
    if (campuses.isEmpty) {
      _message('No hay sedes activas en el catálogo.', error: true);
      return;
    }
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ClassroomEditor(initialRoom: room, campuses: campuses),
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
  List<Map<String, dynamic>> _teachingAssignments = [];
  List<Map<String, dynamic>> _specialRequests = [];
  List<Map<String, dynamic>> _manualBlocks = [];
  bool _updating = false;
  bool _hasLoadedData = false;
  List<Map<String, dynamic>> _periods = [];
  String _selectedPeriodId = '';
  String _selectedPeriodName = '';
  String _legacyPeriodId = '';

  /// Obtiene el valor calculado de _canRemove.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  bool get _canRemove => widget.currentUser.role == UserRole.admin ||
      widget.currentUser.role == UserRole.supervisor ||
      widget.currentUser.role == UserRole.hr;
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
  Future<void> _load({bool preserveContent = false}) async {
    if (mounted) {
      setState(() {
        _loading = !preserveContent || !_hasLoadedData;
        _updating = preserveContent && _hasLoadedData;
        if (_loading) _error = null;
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
      final manualBlocks = await widget.repository.listClassroomScheduleBlocks(
        campusId: _campusId,
        classroomId: _classroomId,
        includeInactive: true,
      );
      final teachingAssignments = await widget.repository.listCampusTeachingAssignments(widget.currentUser, campusId: _campusId);
      final specialRequests = await widget.repository.listCampusSpecialClassroomRequests(widget.currentUser, campusId: _campusId);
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
        _teachingAssignments = teachingAssignments;
        _specialRequests = specialRequests;
        _manualBlocks = manualBlocks;
        _loading = false;
        _updating = false;
        _hasLoadedData = true;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      if (preserveContent && _hasLoadedData) {
        setState(() => _updating = false);
        AppMessage.show(context, 'No se pudo actualizar la agenda: $message', isError: true);
      } else {
        setState(() {
          _error = message;
          _loading = false;
          _updating = false;
        });
      }
    }
  }

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
      title: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppPalette.primaryDark, AppPalette.primary],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(15),
          boxShadow: const [
            BoxShadow(
              color: Color(0x2207355A),
              blurRadius: 14,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0x22FFFFFF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x44FFFFFF)),
              ),
              child: const Icon(
                Icons.calendar_month_outlined,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'AGENDA SEMANAL',
                    style: TextStyle(
                      color: Color(0xFFBBD7EA),
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    (widget.classroom['name'] ?? 'Aula').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Actualizar agenda',
              onPressed: _loading || _updating ? null : () => _load(preserveContent: true),
              color: Colors.white,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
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
                          if (_updating) ...[
                            const LinearProgressIndicator(minHeight: 2),
                            const SizedBox(height: 8),
                          ],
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
                              _LegendItem(color: AppPalette.scheduleBlocked, label: 'Bloqueado'),
                              _LegendItem(color: AppPalette.scheduleBreak, label: 'Descanso'),
                            ],
                          ),
                          if (_canRemove) ...[
                            const SizedBox(height: 8),
                            const _ScheduleNotice(
                              message: 'Administración, superiores y RR. HH. pueden seleccionar una celda libre para bloquear esa hora. Las celdas bloqueadas se pueden liberar desde la misma agenda.',
                            ),
                          ],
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
                          if (_canRemove) ...[
                            const SizedBox(height: 10),
                            _buildManualBlockHistory(),
                          ],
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
    return Container(
      decoration: BoxDecoration(
        color: AppPalette.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppPalette.border, width: 1.1),
        boxShadow: const [
          BoxShadow(color: Color(0x100D3150), blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Table(
          border: TableBorder.all(color: AppPalette.border, width: 0.8),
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
        ),
      ),
    );
  }

  /// Gestiona la operación header Cell.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _headerCell(String value) => Container(
        height: 46,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        color: AppPalette.primaryDark,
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
        height: 46,
        alignment: Alignment.center,
        color: const Color(0xFFE1EBF3),
        child: Text(
          '${_two(hour)}:00–${_two(hour + 1)}:00',
          style: const TextStyle(fontSize: 10.5, color: AppPalette.ink, fontWeight: FontWeight.w700),
        ),
      );

  /// Muestra el estado de una franja horaria del aula.
  /// Considera las reservas y el descanso institucional.
  /// Permite abrir los detalles cuando existe una reserva.
  Widget _scheduleCell(String day, int hour) {
    if (hour == 12) {
      return Container(
        height: 46,
        alignment: Alignment.center,
        color: AppPalette.scheduleBreak,
        child: const Text(
          'Descanso',
          style: TextStyle(fontSize: 10, color: AppPalette.scheduleBreakText, fontWeight: FontWeight.w700),
        ),
      );
    }
    final manualBlock = _manualBlockForCell(day, hour);
    if (manualBlock != null) {
      return Material(
        color: AppPalette.scheduleBlocked,
        child: InkWell(
          onTap: _canRemove
              ? () => _releaseManualBlock(manualBlock)
              : null,
          child: Container(
            height: 46,
            alignment: Alignment.center,
            margin: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppPalette.scheduleBlocked,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppPalette.scheduleBlockedText.withValues(alpha: 0.35)),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Text('Bloqueada', style: TextStyle(fontSize: 10.5, color: AppPalette.scheduleBlockedText, fontWeight: FontWeight.w800)),
              if (_canRemove)
                const Text('Liberar', style: TextStyle(fontSize: 8.5, color: AppPalette.scheduleBlockedText)),
            ]),
          ),
        ),
      );
    }
    final occupied = _reservationsForCell(day, hour);
    if (occupied.isEmpty) {
      final cell = Container(
        height: 46,
        alignment: Alignment.center,
        color: AppPalette.scheduleFree,
        child: Container(
          margin: const EdgeInsets.all(4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFEAF6EF),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            _canRemove ? 'Libre  +' : 'Libre',
            style: const TextStyle(fontSize: 10.5, color: AppPalette.scheduleFreeText, fontWeight: FontWeight.w700),
          ),
        ),
      );
      if (!_canRemove) return cell;
      return Material(
        color: AppPalette.scheduleFree,
        child: InkWell(
          onTap: () => _createManualBlock(day, hour),
          child: cell,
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
    final singleReservation = occupied.length == 1 ? occupied.first : null;
    final singleType = (singleReservation?['reservationType'] ?? '').toString();
    final singleCourseCode = (singleReservation?['courseCode'] ?? '').toString().trim();
    final singleCourseName = (singleReservation?['courseName'] ?? '').toString().trim();
    final singleOwner = (singleReservation?['ownerName'] ?? '').toString().trim();
    final singleIdentification = (singleReservation?['ownerIdentification'] ?? '').toString().trim();
    final singleActivity = (singleReservation?['activity'] ?? '').toString().trim();
    final topLabel = singleCourseCode.isNotEmpty
        ? '$singleCourseCode · $singleCourseName'
        : singleType == 'SPECIAL_REQUEST' && singleActivity.isNotEmpty
            ? singleActivity
            : label;
    final secondaryLabel = singleCourseCode.isNotEmpty
        ? 'Profesor: $singleOwner'
        : singleType == 'SPECIAL_REQUEST'
            ? '$singleOwner${singleIdentification.isNotEmpty ? ' · Cédula: $singleIdentification' : ''}'
            : (singleReservation?['activity'] ?? singleReservation?['ownerName'] ?? '').toString().trim();
    return Material(
      color: color,
      child: InkWell(
        onTap: () => _showReservationDetails(occupied, day, hour),
        child: Container(
          height: 46,
          alignment: Alignment.center,
          margin: const EdgeInsets.all(3),
          padding: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                topLabel,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: singleCourseCode.isNotEmpty ? 9.5 : 10.5,
                  fontWeight: FontWeight.w800,
                  color: pending ? AppPalette.schedulePendingText : AppPalette.scheduleReservedText,
                ),
              ),
              if (occupied.length == 1 && secondaryLabel.isNotEmpty)
                Text(
                  secondaryLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 8.2, color: AppPalette.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Busca un bloqueo administrativo para la franja seleccionada.
  /// Considera únicamente bloqueos activos del período visible.
  /// Devuelve el registro que ocupa la celda o null si está disponible.
  Map<String, dynamic>? _manualBlockForCell(String day, int hour) {
    final start = hour * 60;
    final end = (hour + 1) * 60;
    for (final block in _manualBlocks) {
      if (block['active'] != true || block['day'] != day) continue;
      if ((block['periodId'] ?? '').toString() != _selectedPeriodId) continue;
      final blockStart = _minutes(block['startTime'] ?? '');
      final blockEnd = _minutes(block['endTime'] ?? '');
      if (blockStart >= 0 && blockEnd > blockStart && start < blockEnd && end > blockStart) return block;
    }
    return null;
  }

  /// Registra el bloqueo de una hora libre de la agenda.
  /// Solicita el motivo y utiliza el ciclo seleccionado actualmente.
  /// Actualiza la tabla al guardar correctamente.
  Future<void> _createManualBlock(String day, int hour) async {
    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Bloquear hora del aula'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${widget.classroom['name']} · $day · ${_two(hour)}:00–${_two(hour + 1)}:00'),
            const SizedBox(height: 12),
            TextField(controller: reasonController, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Motivo del bloqueo', hintText: 'Ej. Mantenimiento del aula')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
          FilledButton.icon(onPressed: () => Navigator.pop(dialogContext, reasonController.text.trim()), icon: const Icon(Icons.lock_outline), label: const Text('Bloquear hora')),
        ],
      ),
    );
    reasonController.dispose();
    if (reason == null || reason.trim().isEmpty) return;
    if (mounted) setState(() => _updating = true);
    try {
      await widget.repository.createClassroomScheduleBlock(
        campusId: _campusId,
        classroomId: _classroomId,
        classroomName: (widget.classroom['name'] ?? '').toString(),
        periodId: _selectedPeriodId,
        periodName: _selectedPeriodName,
        day: day,
        startTime: '${_two(hour)}:00',
        endTime: '${_two(hour + 1)}:00',
        reason: reason,
        actor: widget.currentUser,
      );
      AppMessage.show(context, 'Hora bloqueada y registrada en el historial.');
      await _load(preserveContent: true);
    } catch (error) {
      if (mounted) {
        setState(() => _updating = false);
        AppMessage.show(context, error.toString().replaceFirst('Exception: ', ''), isError: true);
      }
    }
  }

  /// Libera una franja bloqueada por administración.
  /// Solicita el motivo y conserva los datos del bloqueo anterior.
  /// Actualiza la agenda cuando la liberación termina correctamente.
  Future<void> _releaseManualBlock(Map<String, dynamic> block) async {
    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Liberar hora bloqueada'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${block['day']} · ${block['startTime']}–${block['endTime']}'),
            Text('Motivo original: ${block['reason'] ?? 'No indicado'}', style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            TextField(controller: reasonController, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Motivo de liberación')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
          FilledButton.icon(onPressed: () => Navigator.pop(dialogContext, reasonController.text.trim()), icon: const Icon(Icons.lock_open_outlined), label: const Text('Liberar hora')),
        ],
      ),
    );
    reasonController.dispose();
    if (reason == null || reason.trim().isEmpty) return;
    if (mounted) setState(() => _updating = true);
    try {
      await widget.repository.releaseClassroomScheduleBlock(
        blockId: (block['id'] ?? '').toString(),
        reason: reason,
        actor: widget.currentUser,
      );
      AppMessage.show(context, 'Bloqueo administrativo liberado. El cambio quedó registrado.');
      await _load(preserveContent: true);
    } catch (error) {
      if (mounted) {
        setState(() => _updating = false);
        AppMessage.show(context, error.toString().replaceFirst('Exception: ', ''), isError: true);
      }
    }
  }

  /// Busca las reservas que ocupan una celda de la agenda.
  /// Compara el día y el intervalo con los bloques guardados.
  /// Devuelve las solicitudes que corresponden a esa franja.
  List<Map<String, dynamic>> _reservationsForCell(String day, int hour) {
    final start = hour * 60;
    final end = (hour + 1) * 60;
    final existing = _availability.where((reservation) {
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
    final additional = <Map<String, dynamic>>[];
    for (final assignment in _teachingAssignments) {
      if (assignment['classroomId'] != _classroomId ||
          assignment['periodId'] != _selectedPeriodId ||
          !_recordDays(assignment).contains(day)) continue;
      final a = _minutes(assignment['startTime'] ?? ''), b = _minutes(assignment['endTime'] ?? '');
      if (a >= 0 && b > a && start < b && end > a) {
        additional.add({...assignment, 'requestId': assignment['id'], 'status': assignment['status'] == 'ACCEPTED' ? 'APROBADA' : 'PENDIENTE', 'reservationType': 'TEACHING_ASSIGNMENT', 'ownerName': assignment['teacherName'], 'weeklyHours': [{'day': day, 'startTime': assignment['startTime'], 'endTime': assignment['endTime']}]});
      }
    }
    for (final request in _specialRequests) {
      if (request['classroomId'] != _classroomId ||
          request['periodId'] != _selectedPeriodId ||
          !_recordDays(request).contains(day) ||
          !['PENDING_APPROVAL','APPROVED'].contains(request['status'])) continue;
      final a = _minutes(request['startTime'] ?? ''), b = _minutes(request['endTime'] ?? '');
      if (a >= 0 && b > a && start < b && end > a) {
        additional.add({...request, 'requestId': request['id'], 'status': request['status'] == 'APPROVED' ? 'APROBADA' : 'PENDIENTE', 'reservationType': 'SPECIAL_REQUEST', 'weeklyHours': [{'day': day, 'startTime': request['startTime'], 'endTime': request['endTime']}]});
      }
    }
    final legacyWithoutDuplicates = existing.where((reservation) {
      final owner = (reservation['ownerName'] ?? '').toString();
      return !_teachingAssignments.any((assignment) {
        if (assignment['classroomId'] != _classroomId ||
            assignment['periodId'] != _selectedPeriodId ||
            !_recordDays(assignment).contains(day)) return false;
        if ((assignment['teacherName'] ?? '').toString() != owner) return false;
        return _slots(reservation['weeklyHours']).any((slot) => slot['day'] == day && slot['startTime'] == assignment['startTime'] && slot['endTime'] == assignment['endTime']);
      });
    }).toList();
    return [...legacyWithoutDuplicates, ...additional];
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
    if (removed == true && mounted) {
      await _load(preserveContent: true);
      if (mounted) AppMessage.show(context, 'La hora seleccionada quedó liberada y registrada en el historial.');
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

  /// Muestra el historial de bloqueos administrativos liberados.
  /// Presenta el período, el motivo original y quién liberó la hora.
  /// Conserva visible la trazabilidad sin ocupar nuevamente la agenda.
  Widget _buildManualBlockHistory() {
    final entries = _manualBlocks.where((block) {
      if (block['active'] == true) return false;
      if (_selectedPeriodId.isEmpty) return true;
      final periodId = (block['periodId'] ?? '').toString();
      if (periodId.isNotEmpty) return periodId == _selectedPeriodId;
      return (block['period'] ?? '').toString() == _selectedPeriodName;
    }).toList()
      ..sort((a, b) => (b['releasedAt'] ?? '').toString().compareTo((a['releasedAt'] ?? '').toString()));

    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      leading: const Icon(Icons.lock_clock_outlined, color: AppPalette.primary),
      title: Text('Historial de bloqueos administrativos (${entries.length})'),
      subtitle: const Text('Las horas liberadas permanecen registradas para auditoría.'),
      children: entries.isEmpty
          ? const [
              Padding(
                padding: EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('No hay bloqueos administrativos liberados en este período.'),
                ),
              ),
            ]
          : entries.map((block) => ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: const Icon(Icons.lock_open_outlined, color: AppPalette.success),
                title: Text(
                  '${block['day'] ?? ''} ${block['startTime'] ?? ''}–${block['endTime'] ?? ''}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Motivo original: ${(block['reason'] ?? 'No indicado').toString()}\nLiberado por: ${(block['releasedByName'] ?? 'Usuario autorizado').toString()} · ${(block['releasedAt'] ?? '').toString()}\nMotivo de liberación: ${(block['releaseReason'] ?? 'No indicado').toString()}',
                  style: const TextStyle(fontSize: 11),
                ),
                isThreeLine: true,
              )).toList(),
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
  List<String> _recordDays(Map<String, dynamic> item) {
    final storedDays = item['days'];
    if (storedDays is List && storedDays.isNotEmpty) {
      return storedDays.map((value) => value.toString()).toList();
    }
    final day = (item['day'] ?? '').toString();
    return day.isEmpty ? <String>[] : <String>[day];
  }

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
  bool get _canRemove => currentUser.role == UserRole.admin ||
      currentUser.role == UserRole.supervisor ||
      currentUser.role == UserRole.hr;

  /// Comprueba si la hora seleccionada está completamente dentro del bloque.
  /// Evita liberar minutos que no pertenecen a la reserva original.
  /// Devuelve si el rol puede ejecutar la operación sobre esa franja.
  bool _containsClickedHour(Map<String, String> slot) {
    if (slot['day'] != clickedDay) return false;
    final start = _timeToMinutes(slot['startTime'] ?? '');
    final end = _timeToMinutes(slot['endTime'] ?? '');
    final selectedStart = clickedHour * 60;
    final selectedEnd = (clickedHour + 1) * 60;
    return start >= 0 && end > start && selectedStart >= start && selectedEnd <= end;
  }

  /// Convierte la hora al número de minutos desde medianoche.
  /// Facilita comparar la celda seleccionada con la reserva.
  /// Devuelve -1 cuando el valor no tiene un formato válido.
  int _timeToMinutes(String value) {
    final match = RegExp(r'^([0-9]{1,2}):([0-9]{2})$').firstMatch(value.trim());
    if (match == null) return -1;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) return -1;
    return hour * 60 + minute;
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
                final reservationType = (availability['reservationType'] ?? '').toString();
                final statusText = (availability['courseCode'] ?? '').toString().isNotEmpty
                    ? 'Profesor: ${availability['ownerName'] ?? 'No indicado'} · Curso asignado; declaración en preparación'
                    : reservationType == 'TEACHING_ASSIGNMENT'
                    ? 'Profesor: ${availability['teacherName'] ?? 'No indicado'} · Asignación ${availability['status'] == 'APROBADA' ? 'aceptada' : 'pendiente de aceptación'}'
                    : reservationType == 'SPECIAL_REQUEST'
                        ? 'Actividad especial: ${availability['activity'] ?? ''} · Solicitud ${availability['status'] == 'APROBADA' ? 'aprobada' : 'pendiente'}'
                        : request == null
                            ? (reservationType == 'DRAFT' ? 'Reserva temporal de un borrador' : 'Horario ocupado · detalles de la solicitud protegidos')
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
                        (availability['courseCode'] ?? '').toString().isNotEmpty
                            ? '${availability['courseCode'] ?? ''} · ${availability['courseName'] ?? 'Curso'}'
                            : reservationType == 'TEACHING_ASSIGNMENT'
                                ? '${availability['courseCode'] ?? ''} · ${availability['courseName'] ?? 'Curso'}'
                            : reservationType == 'SPECIAL_REQUEST'
                                ? '${availability['ownerName'] ?? 'Profesor'} · Cédula: ${availability['ownerIdentification'] ?? 'No disponible'}'
                                : (request?['ownerName'] ?? availability['ownerName'] ?? (status == 'APROBADA' ? 'Reserva aprobada' : 'Reserva pendiente')).toString(),
                        style: const TextStyle(fontWeight: FontWeight.w800, color: AppPalette.ink),
                      ),
                      const SizedBox(height: 4),
                      Text(statusText, style: const TextStyle(fontSize: 12, color: AppPalette.muted)),
                      const SizedBox(height: 10),
                      ...slots.map((slot) {
                        final canRemoveThis = _canRemove && request != null &&
                            ['PENDIENTE', 'APROBADA'].contains(status) &&
                            request['status'] == status && _containsClickedHour(slot);
                        final selectedHour = <String, String>{
                          'day': clickedDay,
                          'startTime': '${clickedHour.toString().padLeft(2, '0')}:00',
                          'endTime': '${(clickedHour + 1).toString().padLeft(2, '0')}:00',
                        };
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
                                    final removed = await onRemove(context, request!, selectedHour);
                                    if (removed && context.mounted) Navigator.pop(context, true);
                                  },
                                  icon: const Icon(Icons.event_busy_outlined, size: 16),
                                  label: Text('Liberar ${selectedHour['startTime']}–${selectedHour['endTime']}'),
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
  const _ClassroomEditor({this.initialRoom, required this.campuses});
  final Map<String, dynamic>? initialRoom;
  final List<Map<String, dynamic>> campuses;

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
    _campusId = (room?['campusId'] ?? widget.campuses.first['id'] ?? '').toString();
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
                    items: widget.campuses.map((campus) => DropdownMenuItem<String>(
                      value: (campus['id'] ?? '').toString(),
                      child: Text((campus['name'] ?? '').toString()),
                    )).toList(),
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
        title: const Text('Liberar horario del aula'),
        content: TextField(
          controller: _controller,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Motivo de la liberación',
            hintText: 'Ej. Se autorizó liberar esta hora para otros usos.',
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
            child: const Text('Liberar horario'),
          ),
        ],
      );
}
