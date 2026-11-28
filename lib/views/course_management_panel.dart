import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../services/declaration_repository.dart';
import '../widgets/app_message.dart';

/// Presenta el catálogo institucional de cursos por sede.
/// Permite registrar, editar y desactivar cursos desde administración.
/// Cada curso queda vinculado a una sede desde su creación.
class CourseManagementPanel extends StatefulWidget {
  const CourseManagementPanel({super.key, required this.repository});

  final DeclarationRepository repository;

  @override
  State<CourseManagementPanel> createState() => _CourseManagementPanelState();
}

class _CourseManagementPanelState extends State<CourseManagementPanel> {
  List<Map<String, dynamic>> _campuses = [];
  List<Map<String, dynamic>> _courses = [];
  String _campusFilter = '';
  String _search = '';
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await widget.repository.ensureDefaultCampuses();
      final campuses = await widget.repository.listCampuses();
      final courses = await widget.repository.listCourses(activeOnly: false);
      if (!mounted) return;
      setState(() {
        _campuses = campuses;
        _courses = courses;
        if (_campusFilter.isEmpty && campuses.isNotEmpty) {
          _campusFilter = 'all';
        }
      });
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editCourse({Map<String, dynamic>? course}) async {
    final code = TextEditingController(text: (course?['code'] ?? '').toString());
    final name = TextEditingController(text: (course?['name'] ?? '').toString());
    String selectedCampus = (course?['campusId'] ??
        (_campuses.isNotEmpty ? _campuses.first['id'] : '')).toString();
    final result = await showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(course == null ? 'Registrar curso' : 'Editar curso'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Código del curso',
                    hintText: 'Ej. IF-0001',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: name,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Nombre del curso'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selectedCampus.isEmpty ? null : selectedCampus,
                  decoration: const InputDecoration(
                    labelText: 'Sede a la que pertenece el curso',
                    helperText: 'El curso solo estará disponible para esa sede.',
                  ),
                  items: _campuses.map((campus) => DropdownMenuItem<String>(
                    value: (campus['id'] ?? '').toString(),
                    child: Text((campus['name'] ?? '').toString()),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) setDialogState(() => selectedCampus = value);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, {
                'code': code.text.trim(),
                'name': name.text.trim(),
                'campusId': selectedCampus,
              }),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Guardar curso'),
            ),
          ],
        ),
      ),
    );
    code.dispose();
    name.dispose();
    if (result == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await widget.repository.saveCourse(
        id: (course?['id'] ?? '').toString(),
        code: result['code']!,
        name: result['name']!,
        campusId: result['campusId']!,
        active: course?['active'] != false,
      );
      await _load();
      _message(course == null ? 'Curso registrado.' : 'Curso actualizado.');
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _setActive(Map<String, dynamic> course, bool active) async {
    setState(() => _saving = true);
    try {
      await widget.repository.saveCourse(
        id: (course['id'] ?? '').toString(),
        code: (course['code'] ?? '').toString(),
        name: (course['name'] ?? '').toString(),
        campusId: (course['campusId'] ?? '').toString(),
        active: active,
      );
      await _load();
      _message(active ? 'Curso activado.' : 'Curso desactivado.');
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _courses.where((course) {
      final campusMatches = _campusFilter == 'all' || course['campusId'] == _campusFilter;
      final query = _search.toLowerCase();
      final textMatches = query.isEmpty ||
          (course['code'] ?? '').toString().toLowerCase().contains(query) ||
          (course['name'] ?? '').toString().toLowerCase().contains(query) ||
          (course['campusName'] ?? '').toString().toLowerCase().contains(query);
      return campusMatches && textMatches;
    }).toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF003B66), Color(0xFF087BAE)]),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 12,
          children: [
            const SizedBox(
              width: 430,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Catálogo de cursos', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                SizedBox(height: 5),
                Text('Registre los cursos y asígneles la sede donde estarán disponibles.', style: TextStyle(color: Color(0xFFD8F3FC), fontSize: 12)),
              ]),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppPalette.primaryDark),
              onPressed: _saving || _campuses.isEmpty ? null : () => _editCourse(),
              icon: const Icon(Icons.add),
              label: const Text('Nuevo curso'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppPalette.border)),
        child: Column(children: [
          Row(children: [
            Expanded(
              child: TextField(
                onChanged: (value) => setState(() => _search = value.trim()),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Buscar por código, nombre o sede...',
                ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton(tooltip: 'Actualizar', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
          ]),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _campusFilter.isEmpty ? null : _campusFilter,
            decoration: const InputDecoration(labelText: 'Filtrar catálogo por sede'),
            items: [
              const DropdownMenuItem(value: 'all', child: Text('Todas las sedes')),
              ..._campuses.map((campus) => DropdownMenuItem(
                value: (campus['id'] ?? '').toString(),
                child: Text((campus['name'] ?? '').toString()),
              )),
            ],
            onChanged: (value) => setState(() => _campusFilter = value ?? 'all'),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      if (_loading) const LinearProgressIndicator(minHeight: 2),
      if (!_loading && visible.isEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppPalette.border)),
          child: const Column(children: [
            Icon(Icons.menu_book_outlined, size: 36, color: AppPalette.muted),
            SizedBox(height: 9),
            Text('No hay cursos para mostrar.', style: TextStyle(fontWeight: FontWeight.w700)),
            SizedBox(height: 4),
            Text('Registre un curso o cambie el filtro de sede.', style: TextStyle(color: AppPalette.muted, fontSize: 12)),
          ]),
        ),
      ...visible.map((course) {
        final active = course['active'] == true;
        return Container(
          margin: const EdgeInsets.only(bottom: 9),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppPalette.border)),
          child: Row(children: [
            CircleAvatar(
              backgroundColor: active ? AppPalette.primarySoft : AppPalette.neutralSoft,
              child: Icon(Icons.menu_book_outlined, color: active ? AppPalette.primary : AppPalette.neutral),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${course['code'] ?? ''} · ${course['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppPalette.ink)),
              Text('${course['campusName'] ?? 'Sede no disponible'} · ${active ? 'Activo' : 'Inactivo'}', style: const TextStyle(fontSize: 11, color: AppPalette.muted)),
            ])),
            Switch.adaptive(value: active, onChanged: _saving ? null : (value) => _setActive(course, value)),
            IconButton(tooltip: 'Editar curso', onPressed: _saving ? null : () => _editCourse(course: course), icon: const Icon(Icons.edit_outlined, color: AppPalette.primary)),
          ]),
        );
      }),
    ]);
  }

  void _message(String message, {bool error = false}) => AppMessage.show(context, message, isError: error);
  String _cleanError(Object error) => error.toString().replaceFirst('Exception: ', '');
}
