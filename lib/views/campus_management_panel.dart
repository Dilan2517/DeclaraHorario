import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/declaration_repository.dart';
import '../widgets/app_message.dart';

/// Presenta el catálogo institucional de sedes.
/// Permite registrar, renombrar y eliminar sedes sin referencias activas.
/// Mantiene los identificadores que utilizan perfiles y aulas.
class CampusManagementPanel extends StatefulWidget {
  /// Crea la pantalla de administración de sedes.
  /// Recibe el repositorio responsable de la persistencia institucional.
  /// Permite consultar y modificar el catálogo de sedes.
  const CampusManagementPanel({super.key, required this.repository});

  final DeclarationRepository repository;

  @override
  State<CampusManagementPanel> createState() => _CampusManagementPanelState();
}

/// Controla las operaciones del catálogo de sedes.
/// Carga los registros y solicita confirmación para eliminarlos.
/// Actualiza la pantalla después de cada cambio satisfactorio.
class _CampusManagementPanelState extends State<CampusManagementPanel> {
  Future<List<Map<String, dynamic>>> _campusesFuture = Future.value(<Map<String, dynamic>>[]);
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Inicializa los registros de las sedes existentes.
  /// Crea los dos registros históricos cuando el catálogo aún está vacío.
  /// Conserva los identificadores `sur` y `pacifico` ya utilizados.
  Future<void> _load() async {
    setState(() => _saving = true);
    try {
      await widget.repository.ensureDefaultCampuses();
      _campusesFuture = widget.repository.listCampuses(includeInactive: true);
    } catch (error) {
      _campusesFuture = Future.error(error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Abre el formulario de creación o edición de una sede.
  /// Conserva el identificador al editar para no romper referencias.
  /// Guarda los cambios y refresca el catálogo.
  Future<void> _editCampus({Map<String, dynamic>? campus}) async {
    final id = (campus?['id'] ?? '').toString();
    final controller = TextEditingController(text: (campus?['name'] ?? '').toString());
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(campus == null ? 'Registrar sede' : 'Modificar sede'),
        content: SizedBox(
          width: 430,
          child: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nombre de la sede', hintText: 'Ej. Sede de Guanacaste'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
          FilledButton.icon(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), icon: const Icon(Icons.save_outlined), label: const Text('Guardar')),
        ],
      ),
    );
    controller.dispose();
    if (result == null || result.trim().isEmpty || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.repository.saveCampus(id: id, name: result);
      await _refresh();
      _message(campus == null ? 'Sede registrada.' : 'Sede actualizada.');
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Solicita confirmación y elimina una sede sin referencias.
  /// El repositorio impide borrar sedes vinculadas a usuarios o trámites.
  /// Actualiza los selectores del sistema al completar la operación.
  Future<void> _deleteCampus(Map<String, dynamic> campus) async {
    final id = (campus['id'] ?? '').toString();
    final name = (campus['name'] ?? 'esta sede').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar sede'),
        content: Text('¿Desea retirar "$name" del catálogo? Si conserva usuarios, aulas o trámites, se desactivará para proteger el historial.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: AppPalette.danger), onPressed: () => Navigator.pop(dialogContext, true), icon: const Icon(Icons.delete_outline), label: const Text('Eliminar sede')),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _saving = true);
    try {
      final deleted = await widget.repository.deleteCampus(id);
      await _refresh();
      _message(deleted
          ? 'Sede eliminada.'
          : 'La sede se desactivó porque conserva usuarios, aulas o trámites históricos.');
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Reactiva una sede retirada que conserva sus registros históricos.
  /// Recupera su disponibilidad para perfiles y aulas.
  /// Actualiza el catálogo después de guardar el cambio.
  Future<void> _activateCampus(Map<String, dynamic> campus) async {
    setState(() => _saving = true);
    try {
      await widget.repository.activateCampus((campus['id'] ?? '').toString());
      await _refresh();
      _message('Sede reactivada.');
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Activa o desactiva una sede sin borrar su historial.
  /// Impide dejar el sistema sin ninguna sede activa.
  /// Refresca los selectores y el catálogo al completar el cambio.
  Future<void> _setCampusActive(Map<String, dynamic> campus, bool active) async {
    final name = (campus['name'] ?? 'la sede').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(active ? 'Activar sede' : 'Desactivar sede'),
        content: Text(active
            ? '¿Desea activar "$name" para permitir nuevas asignaciones y declaraciones?'
            : '¿Desea desactivar "$name"? El personal podrá consultar el historial, pero no crear ni enviar nuevas declaraciones.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: active ? AppPalette.primary : AppPalette.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(active ? 'Activar sede' : 'Desactivar sede'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _saving = true);
    try {
      if (active) {
        await widget.repository.activateCampus((campus['id'] ?? '').toString());
      } else {
        await widget.repository.deactivateCampus((campus['id'] ?? '').toString());
      }
      await _refresh();
      _message(active ? 'Sede activada.' : 'Sede desactivada.');
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Actualiza la lista de sedes desde el repositorio.
  /// Mantiene la pantalla en la sección actual.
  /// Permite reflejar cambios hechos por otros administradores.
  Future<void> _refresh() async {
    final wasSaving = _saving;
    if (!wasSaving && mounted) setState(() => _saving = true);
    try {
      // No reemplaza la lista actual por un spinner; primero obtiene el catálogo actualizado.
      final campuses = await widget.repository.listCampuses(includeInactive: true);
      if (mounted) {
        setState(() => _campusesFuture = Future.value(campuses));
      }
    } catch (error) {
      if (mounted) _message('No se pudo actualizar el catálogo: ${_cleanError(error)}', error: true);
    } finally {
      if (mounted && !wasSaving) setState(() => _saving = false);
    }
  }

  /// Construye la pantalla de mantenimiento del catálogo de sedes.
  /// Muestra las sedes activas e inactivas y sus acciones.
  /// Mantiene los cambios dentro del módulo de administración.
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF003B66), Color(0xFF006EAD)]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(children: [
        const Icon(Icons.account_balance_outlined, color: Colors.white, size: 32),
        const SizedBox(width: 14),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Administración de sedes', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
          SizedBox(height: 4),
          Text('Agregue nuevas sedes y mantenga el catálogo institucional.', style: TextStyle(color: Color(0xFFD8F3FC), fontSize: 12)),
        ])),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppPalette.primaryDark),
          onPressed: _saving ? null : () => _editCampus(),
          icon: const Icon(Icons.add),
          label: const Text('Nueva sede'),
        ),
      ]),
    ),
    const SizedBox(height: 16),
    Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17), border: Border.all(color: AppPalette.border), boxShadow: const [BoxShadow(color: Color(0x10003B66), blurRadius: 14, offset: Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Icon(Icons.location_city_outlined, color: AppPalette.primary), const SizedBox(width: 9), const Expanded(child: Text('Sedes registradas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppPalette.ink))), IconButton(tooltip: 'Actualizar', onPressed: _saving ? null : _refresh, icon: const Icon(Icons.refresh))]),
        const SizedBox(height: 8),
        if (_saving) ...[
          const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 8),
        ],
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _campusesFuture,
          builder: (context, snapshot) {
            if ((snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) ||
                (_saving && (snapshot.data?.isEmpty ?? true))) {
              return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
            }
            if (snapshot.hasError) return Text('No se pudieron cargar las sedes: ${_cleanError(snapshot.error!)}');
            final campuses = snapshot.data ?? [];
            if (campuses.isEmpty) return const Text('No hay sedes registradas.');
            return Column(children: campuses.map((campus) {
              final active = campus['active'] != false;
              return Container(
                margin: const EdgeInsets.only(bottom: 9),
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                decoration: BoxDecoration(color: AppPalette.surfaceAlt, borderRadius: BorderRadius.circular(13), border: Border.all(color: AppPalette.border)),
                child: Row(children: [
                  CircleAvatar(backgroundColor: active ? AppPalette.primarySoft : AppPalette.neutralSoft, child: Icon(Icons.account_balance_outlined, color: active ? AppPalette.primary : AppPalette.neutral)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text((campus['name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w800, color: AppPalette.ink)),
                    Text('Identificador: ${(campus['id'] ?? '').toString()} · ${active ? 'Activa' : 'Inactiva'}', style: const TextStyle(fontSize: 11, color: AppPalette.muted)),
                  ])),
                  Switch.adaptive(
                    value: active,
                    onChanged: _saving ? null : (value) => _setCampusActive(campus, value),
                    activeColor: AppPalette.success,
                  ),
                  IconButton(tooltip: 'Editar sede', onPressed: _saving || !active ? null : () => _editCampus(campus: campus), icon: const Icon(Icons.edit_rounded, color: AppPalette.primary)),
                  IconButton(tooltip: 'Eliminar sede', onPressed: _saving ? null : () => _deleteCampus(campus), icon: const Icon(Icons.delete_outline_rounded, color: AppPalette.danger)),
                ]),
              );
            }).toList());
          },
        ),
      ]),
    ),
  ]);

  /// Muestra un mensaje temporal sobre el resultado de una operación.
  /// Distingue los avisos informativos de los errores.
  /// Mantiene las notificaciones en el contexto de la pantalla actual.
  void _message(String message, {bool error = false}) => AppMessage.show(context, message, isError: error);

  /// Limpia el prefijo técnico de las excepciones del repositorio.
  /// Conserva el mensaje útil para la administración.
  /// Devuelve el texto que se muestra en la notificación.
  String _cleanError(Object error) => error.toString().replaceFirst('Exception: ', '');
}
