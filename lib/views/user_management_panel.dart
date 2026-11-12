import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_theme.dart';
import '../services/declaration_repository.dart';
import '../widgets/app_message.dart';

/// Presenta la administración de perfiles y roles.
/// Permite asignar sede, unidad, superior y estado de acceso.
/// Mantiene las cuentas organizadas según las reglas del sistema.
class UserManagementPanel extends StatefulWidget {
  /// Crea una instancia de UserManagementPanel.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const UserManagementPanel({
    super.key,
    required this.repository,
    required this.isDemo,
    required this.currentUid,
  });

  final DeclarationRepository repository;
  final bool isDemo;
  final String currentUid;

  /// Crea el objeto que administra el estado del componente.
  /// Asocia la pantalla con la clase que controla sus cambios.
  /// Devuelve la instancia de estado que utilizará Flutter.
  @override
  State<UserManagementPanel> createState() => _UserManagementPanelState();
}

/// Controla la búsqueda, edición y creación de perfiles.
/// Filtra superiores por sede y unidad y valida los datos del usuario.
/// Envía los cambios al repositorio y muestra sus resultados.
class _UserManagementPanelState extends State<UserManagementPanel> {
  List<Map<String, dynamic>> _campuses = [];

  late Future<List<Map<String, dynamic>>> _profilesFuture;
  final TextEditingController _searchController = TextEditingController();
  String _searchTerm = '';
  bool _saving = false;
  bool _showInactive = false;

  /// Inicializa el estado del componente al crearse.
  /// Prepara los controladores y las consultas que necesita la pantalla.
  /// Deja el widget listo para cargar y mostrar los datos.
  @override
  void initState() {
    super.initState();
    _profilesFuture = widget.repository.listUserProfiles();
    _loadCampuses();
  }

  /// Carga las sedes activas disponibles para asignar perfiles.
  /// Crea el catálogo inicial si el proyecto aún no contiene sedes.
  /// Mantiene actualizados los selectores de creación y edición.
  Future<void> _loadCampuses() async {
    try {
      await widget.repository.ensureDefaultCampuses();
      final campuses = await widget.repository.listCampuses();
      if (mounted) setState(() => _campuses = campuses);
    } catch (_) {
      // El formulario mostrará el catálogo vacío y no permitirá asignaciones inválidas.
    }
  }

  /// Libera los recursos utilizados por el componente.
  /// Cierra controladores y suscripciones que ya no se necesitan.
  /// Evita mantener recursos activos cuando se abandona la pantalla.
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppPalette.border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x080E3854),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF003B66), Color(0xFF006EAD)]),
                borderRadius: BorderRadius.circular(15),
              ),
              child: const Row(children: [
                Icon(Icons.manage_accounts_outlined, color: Colors.white, size: 30),
                SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Administración de usuarios', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                  SizedBox(height: 4),
                  Text('Cree perfiles, modifique asignaciones o retire accesos.', style: TextStyle(color: Color(0xFFD8F3FC), fontSize: 11.5)),
                ])),
              ]),
            ),
            const SizedBox(height: 16),
            if (widget.isDemo)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: AppPalette.primarySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'La gestión de perfiles está disponible con Firebase. En modo demostración, los usuarios son simulados.',
                  style: TextStyle(
                      fontSize: 12, height: 1.5, color: AppPalette.primary),
                ),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) =>
                          setState(() => _searchTerm = value.trim().toLowerCase()),
                      decoration: InputDecoration(
                        hintText: 'Buscar por nombre, correo, rol o sede',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _searchTerm.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Limpiar búsqueda',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchTerm = '');
                                },
                                icon: const Icon(Icons.close),
                              ),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Actualizar lista',
                    onPressed: _saving ? null : _reload,
                    icon: const Icon(Icons.refresh),
                  ),
                  const SizedBox(width: 4),
                  FilterChip(
                    selected: _showInactive,
                    label: const Text('Ver inactivos'),
                    onSelected: (value) => setState(() => _showInactive = value),
                  ),
                  const SizedBox(width: 4),
                  FilledButton.icon(
                    onPressed: _saving ? null : _createProfile,
                    icon: const Icon(Icons.person_add_alt_1, size: 18),
                    label: const Text('Nuevo perfil'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Cree la cuenta de acceso y configure sus permisos desde esta pantalla.',
                style: TextStyle(fontSize: 11, color: AppPalette.muted),
              ),
              const SizedBox(height: 14),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: _profilesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                    return const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'No se pudieron consultar los perfiles. Revise los permisos de Firestore.',
                          style: const TextStyle(
                              color: AppPalette.danger, fontSize: 12),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _reload,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Reintentar'),
                          ),
                        ),
                      ],
                    );
                  }
                  final profiles = (snapshot.data ?? []).where((profile) => _showInactive || profile['active'] == true).toList();
                  final filtered = profiles.where(_matchesSearch).toList();
                  if (profiles.isEmpty) {
                    return const Text(
                      'Todavía no hay perfiles. Registre uno para una cuenta existente en Firebase Authentication.',
                    );
                  }
                  if (filtered.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 18),
                      child: Text('No hay usuarios que coincidan con la búsqueda.'),
                    );
                  }
                  return Column(children: filtered.map(_profileCard).toList());
                },
              ),
              if (_saving) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(minHeight: 2),
              ],
            ],
          ],
        ),
      );

  /// Comprueba si un perfil coincide con el texto de búsqueda.
  /// Compara los campos disponibles para localizar la cuenta.
  /// Devuelve si el perfil debe mantenerse en la lista filtrada.
  bool _matchesSearch(Map<String, dynamic> profile) {
    if (_searchTerm.isEmpty) return true;
    final searchText = [
      profile['name'],
      profile['email'],
      profile['role'],
      profile['campusName'],
      profile['campusId'],
      profile['unit'],
    ].map((value) => (value ?? '').toString().toLowerCase()).join(' ');
    return searchText.contains(_searchTerm);
  }

  /// Construye la tarjeta de un perfil de usuario.
  /// Muestra nombre, rol, sede, unidad y estado de acceso.
  /// Incluye la acción de edición disponible para administración.
  Widget _profileCard(Map<String, dynamic> profile) {
    final name =
        (profile['name'] ?? profile['displayName'] ?? 'Usuario sin nombre')
            .toString();
    final email = (profile['email'] ?? '').toString();
    final role = (profile['role'] ?? 'declarant').toString();
    final campus = role == 'admin' || role == 'administrator'
        ? 'Todas las sedes'
        : _campusName(
            (profile['campusId'] ?? '').toString(),
            (profile['campusName'] ?? '').toString(),
          );
    final active = profile['active'] == true;
    final uid = (profile['uid'] ?? '').toString();

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppPalette.ink)),
        const SizedBox(height: 3),
        Text(email.isEmpty ? 'Sin correo en el perfil' : email, style: const TextStyle(fontSize: 11, color: AppPalette.muted)),
        const SizedBox(height: 4),
        Text('$campus · ${_roleLabel(role)}', style: const TextStyle(fontSize: 10.5, color: AppPalette.primary)),
        const SizedBox(height: 4),
        Text(active ? 'Acceso activo' : 'Acceso desactivado', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: active ? AppPalette.success : AppPalette.danger)),
      ],
    );

    final actions = Wrap(
      spacing: 7,
      runSpacing: 6,
      alignment: WrapAlignment.end,
      children: [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: AppPalette.primary),
          onPressed: _saving ? null : () => _editProfile(profile),
          icon: const Icon(Icons.edit_rounded, size: 16),
          label: const Text('Editar'),
        ),
        if (uid != widget.currentUid && active)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppPalette.danger, side: const BorderSide(color: AppPalette.danger)),
            onPressed: _saving ? null : () => _deleteProfile(profile),
            icon: const Icon(Icons.delete_outline_rounded, size: 16),
            label: const Text('Eliminar'),
          ),
        if (uid != widget.currentUid && !active)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppPalette.success),
            onPressed: _saving ? null : () => _setProfileActive(uid, true),
            icon: const Icon(Icons.restore_rounded, size: 16),
            label: const Text('Restaurar'),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 680;
        return Container(
          margin: const EdgeInsets.only(bottom: 9),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: AppPalette.surfaceAlt,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppPalette.border),
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      CircleAvatar(
                        backgroundColor: active ? AppPalette.primarySoft : AppPalette.dangerSoft,
                        child: Icon(active ? Icons.person_outline : Icons.person_off_outlined, color: active ? AppPalette.primary : AppPalette.danger),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: info),
                    ]),
                    const SizedBox(height: 10),
                    Align(alignment: Alignment.centerRight, child: actions),
                  ],
                )
              : Row(children: [
                  CircleAvatar(
                    backgroundColor: active ? AppPalette.primarySoft : AppPalette.dangerSoft,
                    child: Icon(active ? Icons.person_outline : Icons.person_off_outlined, color: active ? AppPalette.primary : AppPalette.danger),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: info),
                  const SizedBox(width: 8),
                  actions,
                ]),
        );
      },
    );
  }

  /// Filtra los superiores disponibles para una asignación.
  /// Exige que coincidan la sede, la unidad y el estado activo.
  /// Devuelve las opciones válidas para el selector del perfil.
  List<Map<String, dynamic>> _supervisorsForAssignment(
    List<Map<String, dynamic>> profiles,
    String campusId,
    String unit,
  ) {
    final unitKey = _unitKey(unit);
    final supervisors = profiles.where((profile) {
      return (profile['role'] ?? '').toString().toLowerCase() == 'supervisor' &&
          profile['active'] == true &&
          (profile['campusId'] ?? '').toString() == campusId &&
          campusId.isNotEmpty &&
          unitKey.isNotEmpty &&
          _unitKey((profile['unit'] ?? '').toString()) == unitKey;
    }).toList();
    supervisors.sort((a, b) =>
        (a['name'] ?? a['email'] ?? '').toString().compareTo(
            (b['name'] ?? b['email'] ?? '').toString()));
    return supervisors;
  }

  /// Comprueba si el superior seleccionado pertenece al alcance indicado.
  /// Compara UID, sede y unidad con los perfiles disponibles.
  /// Permite validar la asignación antes de guardar el perfil.
  bool _hasSupervisor(
    List<Map<String, dynamic>> profiles,
    String campusId,
    String unit,
    String supervisorUid,
  ) {
    return supervisorUid.isNotEmpty &&
        _supervisorsForAssignment(profiles, campusId, unit).any(
          (profile) => (profile['uid'] ?? '').toString() == supervisorUid,
        );
  }

  /// Construye el selector de superior jerárquico.
  /// Muestra únicamente las opciones que corresponden a la sede y unidad.
  /// Actualiza la selección al cambiar los datos del perfil.
  Widget _supervisorDropdown({
    required List<Map<String, dynamic>> profiles,
    required String campusId,
    required String unit,
    required String selectedUid,
    required ValueChanged<String?> onChanged,
  }) {
    final supervisors = _supervisorsForAssignment(profiles, campusId, unit);
    if (supervisors.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text(
          unit.trim().isEmpty
              ? 'Seleccione primero la unidad académica o administrativa.'
              : 'No hay superiores activos de ${unit.trim()} en esta sede. Registre un superior con la misma sede y unidad.',
          style: const TextStyle(fontSize: 11.5, color: AppPalette.warning, height: 1.4),
        ),
      );
    }
    final selected = supervisors.any(
      (profile) => (profile['uid'] ?? '').toString() == selectedUid,
    ) ? selectedUid : null;
    return DropdownButtonFormField<String>(
      value: selected,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Superior jerárquico asignado',
        border: OutlineInputBorder(),
      ),
      hint: const Text('Seleccione un superior de la misma unidad'),
      items: supervisors.map((profile) {
        final profileUid = (profile['uid'] ?? '').toString();
        final profileName = (profile['name'] ?? profile['email'] ?? 'Superior sin nombre').toString();
        return DropdownMenuItem<String>(
          value: profileUid,
          child: Text(profileName, overflow: TextOverflow.ellipsis),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }

  /// Normaliza el nombre de una unidad para compararlo de forma consistente.
  /// Ignora diferencias de mayúsculas, espacios y tildes.
  /// Devuelve una clave útil para filtrar y validar asignaciones.
  String _unitKey(String value) => value.trim().toLowerCase()
      .replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i')
      .replaceAll('ó', 'o').replaceAll('ú', 'u').replaceAll('ü', 'u')
      .replaceAll(RegExp(r'\s+'), ' ');

  /// Obtiene las unidades disponibles para el rol seleccionado.
  /// Combina las unidades configuradas con las opciones especiales del sistema.
  /// Devuelve las alternativas mostradas en el formulario de perfiles.
  List<String> _unitsForRole(
    List<String> availableUnits,
    String role, [
    String selectedUnit = '',
  ]) {
    final options = <String>[];
    void addIfMissing(String value) {
      final clean = value.trim();
      if (clean.isEmpty) return;
      if (!options.any((item) => _unitKey(item) == _unitKey(clean))) {
        options.add(clean);
      }
    }

    for (final unit in availableUnits) {
      addIfMissing(unit);
    }
    if (role == 'hr') addIfMissing('Recursos Humanos');
    if (selectedUnit.trim().isNotEmpty && selectedUnit.trim() != 'Administración general') {
      addIfMissing(selectedUnit);
    }
    options.sort();
    return options;
  }

  /// Obtiene el nombre oficial de una unidad equivalente.
  /// Compara los nombres normalizados con el catálogo disponible.
  /// Devuelve la denominación registrada para evitar duplicados.
  String _canonicalUnit(List<String> availableUnits, String value) {
    for (final unit in availableUnits) {
      if (_unitKey(unit) == _unitKey(value)) return unit;
    }
    return value.trim();
  }

  /// Construye el selector de unidad académica o administrativa.
  /// Muestra las unidades permitidas para el rol y la sede.
  /// Entrega la opción seleccionada al formulario de perfil.
  Widget _unitDropdown({
    required List<String> units,
    required String selectedUnit,
    required ValueChanged<String?> onChanged,
  }) {
    if (units.isEmpty) {
      return const Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'No hay unidades registradas. Agréguelas en el catálogo del panel de Administración.',
          style: TextStyle(fontSize: 11.5, color: AppPalette.warning, height: 1.4),
        ),
      );
    }
    final current = units.contains(selectedUnit) ? selectedUnit : null;
    return DropdownButtonFormField<String>(
      value: current,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Unidad académica o administrativa',
        border: OutlineInputBorder(),
      ),
      hint: const Text('Seleccione una unidad'),
      items: units.map((unit) => DropdownMenuItem<String>(
        value: unit,
        child: Text(unit, overflow: TextOverflow.ellipsis),
      )).toList(),
      onChanged: onChanged,
    );
  }

  /// Abre el formulario para crear un perfil de usuario.
  /// Solicita los datos necesarios para asignar rol, sede, unidad y superior.
  /// Envía el perfil para su creación cuando los datos son válidos.
  Future<void> _createProfile() async {
    List<Map<String, dynamic>> existingProfiles;
    List<String> availableUnits;
    try {
      await widget.repository.ensureDefaultCampuses();
      _campuses = await widget.repository.listCampuses();
      if (_campuses.isEmpty) throw Exception('Registre al menos una sede antes de crear usuarios.');
      existingProfiles = await widget.repository.listUserProfiles();
      availableUnits = await widget.repository.listUnits();
    } catch (error) {
      _showMessage(error.toString().replaceFirst('Exception: ', ''), isError: true);
      return;
    }

    final nameController = TextEditingController();
    final identificationController = TextEditingController();
    final phoneController = TextEditingController();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    String selectedSupervisorUid = '';
    String selectedRole = 'declarant';
    String selectedCampusId = (_campuses.isEmpty ? '' : (_campuses.first['id'] ?? '').toString());
    String selectedUnit = _unitsForRole(availableUnits, selectedRole).isEmpty
        ? ''
        : _unitsForRole(availableUnits, selectedRole).first;

    final result = await _showDialogAndWait<Map<String, dynamic>>(
      (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Crear cuenta de usuario'),
          content: SizedBox(
            width: 470,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'La cuenta de acceso y el perfil se crearán juntos.',
                      style: TextStyle(fontSize: 12, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nombre completo',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (selectedRole == 'declarant') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: identificationController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Identificación del profesor',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Teléfono del profesor (8 dígitos)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Contraseña inicial',
                      helperText: 'Mínimo 8 caracteres. Entréguela al usuario de forma segura.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedRole,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Rol',
                      border: OutlineInputBorder(),
                    ),
                    items: _roleOptions.map((role) => DropdownMenuItem<String>(
                      value: role['id'],
                      child: Text(role['name']!),
                    )).toList(),
                    onChanged: (value) => setDialogState(() {
                      selectedRole = value ?? selectedRole;
                      final options = _unitsForRole(availableUnits, selectedRole);
                      selectedUnit = selectedRole == 'admin'
                          ? 'Administración general'
                          : options.contains(selectedUnit)
                              ? selectedUnit
                              : options.isEmpty ? '' : options.first;
                      if (!_hasSupervisor(existingProfiles, selectedCampusId, selectedUnit, selectedSupervisorUid)) {
                        selectedSupervisorUid = '';
                      }
                    }),
                  ),
                  if (selectedRole != 'admin') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedCampusId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Sede asignada',
                        border: OutlineInputBorder(),
                      ),
                      items: _campuses.map((campus) => DropdownMenuItem<String>(
                        value: (campus['id'] ?? '').toString(),
                        child: Text((campus['name'] ?? '').toString()),
                      )).toList(),
                      onChanged: (value) => setDialogState(() {
                        selectedCampusId = value ?? selectedCampusId;
                        if (!_hasSupervisor(existingProfiles, selectedCampusId, selectedUnit, selectedSupervisorUid)) {
                          selectedSupervisorUid = '';
                        }
                      }),
                    ),
                  ] else ...[
                    const SizedBox(height: 12),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('El administrador general no tiene una sede asignada.'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (selectedRole == 'admin')
                    const InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Unidad',
                        border: OutlineInputBorder(),
                      ),
                      child: Text('Administración general'),
                    )
                  else
                    _unitDropdown(
                      units: _unitsForRole(availableUnits, selectedRole),
                      selectedUnit: selectedUnit,
                      onChanged: (value) => setDialogState(() {
                        selectedUnit = value ?? '';
                        if (!_hasSupervisor(existingProfiles, selectedCampusId, selectedUnit, selectedSupervisorUid)) {
                          selectedSupervisorUid = '';
                        }
                      }),
                    ),
                  if (selectedRole == 'declarant') ...[
                    const SizedBox(height: 12),
                    _supervisorDropdown(
                      profiles: existingProfiles,
                      campusId: selectedCampusId,
                      unit: selectedUnit,
                      selectedUid: selectedSupervisorUid,
                      onChanged: (value) => setDialogState(
                        () => selectedSupervisorUid = value ?? '',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () {
                final campus = _campuses.firstWhere((item) => item['id'] == selectedCampusId, orElse: () => <String, dynamic>{'id': '', 'name': ''});
                Navigator.of(dialogContext).pop({
                  'name': nameController.text.trim(),
                  'identification': identificationController.text.trim(),
                  'phone': phoneController.text.trim(),
                  'email': emailController.text.trim().toLowerCase(),
                  'password': passwordController.text,
                  'role': selectedRole,
                  'unit': selectedRole == 'admin' ? 'Administración general' : selectedUnit,
                  'supervisorUid': selectedRole == 'declarant' ? selectedSupervisorUid : '',
                  'campusId': selectedRole == 'admin' ? '' : selectedCampusId,
                  'campusName': selectedRole == 'admin' ? '' : (campus['name'] ?? '').toString(),
                });
              },
              icon: const Icon(Icons.person_add_alt_1, size: 17),
              label: const Text('Crear cuenta'),
            ),
          ],
        ),
      ),
    );

    nameController.dispose();
    identificationController.dispose();
    phoneController.dispose();
    emailController.dispose();
    passwordController.dispose();
    if (result == null || !mounted) return;

    final name = (result['name'] ?? '').toString();
    final email = (result['email'] ?? '').toString();
    final password = (result['password'] ?? '').toString();
    final role = (result['role'] ?? '').toString();
    final unit = (result['unit'] ?? '').toString();
    final campusId = (result['campusId'] ?? '').toString();
    final supervisorUid = (result['supervisorUid'] ?? '').toString();

    if (name.isEmpty) {
      _showMessage('Digite el nombre completo.', isError: true);
      return;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _showMessage('Digite un correo electrónico válido.', isError: true);
      return;
    }
    if (password.length < 8) {
      _showMessage('La contraseña inicial debe tener al menos 8 caracteres.', isError: true);
      return;
    }
    if (role != 'admin' && unit.isEmpty) {
      _showMessage('Seleccione una unidad. Si no aparece, agréguela en el catálogo de Administración.', isError: true);
      return;
    }
    final identification = (result['identification'] ?? '').toString().trim();
    final phone = (result['phone'] ?? '').toString().trim();
    if (role == 'declarant' && identification.isEmpty) {
      _showMessage('Digite la identificación del profesor.', isError: true);
      return;
    }
    if (role == 'declarant' && !RegExp(r'^\d{8}$').hasMatch(phone)) {
      _showMessage('El teléfono del profesor debe contener 8 dígitos.', isError: true);
      return;
    }
    if (role == 'declarant' && !_hasSupervisor(existingProfiles, campusId, unit, supervisorUid)) {
      _showMessage('Seleccione un superior jerárquico activo de la misma sede y unidad.', isError: true);
      return;
    }

    await _saveProfile(() async {
      await widget.repository.createUserAccount(
        name: name,
        identification: identification,
        phone: phone,
        email: email,
        password: password,
        role: role,
        unit: unit,
        supervisorUid: supervisorUid,
        campusId: campusId,
        campusName: (result['campusName'] ?? '').toString(),
      );
    }, 'Cuenta creada y perfil registrado.');
  }

  /// Abre el formulario para editar un perfil existente.
  /// Carga la información actual de la cuenta para su modificación.
  /// Permite administrar la unidad y el superior asignado.
  Future<void> _editProfile(Map<String, dynamic> profile) async {
    final uid = (profile['uid'] ?? '').toString();
    if (uid.isEmpty) return;
    List<Map<String, dynamic>> existingProfiles;
    List<String> availableUnits;
    try {
      await widget.repository.ensureDefaultCampuses();
      _campuses = await widget.repository.listCampuses();
      if (_campuses.isEmpty) throw Exception('Registre al menos una sede antes de editar usuarios.');
      existingProfiles = await widget.repository.listUserProfiles();
      availableUnits = await widget.repository.listUnits();
    } catch (error) {
      _showMessage(error.toString().replaceFirst('Exception: ', ''), isError: true);
      return;
    }
    final storedRole = (profile['role'] ?? 'declarant').toString().toLowerCase();
    String selectedRole = switch (storedRole) {
      'declarante' => 'declarant',
      'rrhh' => 'hr',
      'administrator' => 'admin',
      _ => storedRole,
    };
    if (!_roleOptions.any((role) => role['id'] == selectedRole)) {
      selectedRole = 'declarant';
    }
    String selectedCampusId = (profile['campusId'] ?? 'sur').toString();
    if (!_campuses.any((campus) => campus['id'] == selectedCampusId)) {
      selectedCampusId = (_campuses.isEmpty ? '' : (_campuses.first['id'] ?? '').toString());
    }
    bool selectedActive = profile['active'] == true;
    final nameController = TextEditingController(
        text: (profile['name'] ?? '').toString());
    final identificationController = TextEditingController(
        text: (profile['identification'] ?? '').toString());
    final phoneController = TextEditingController(
        text: (profile['phone'] ?? '').toString());
    final emailController = TextEditingController(
        text: (profile['email'] ?? '').toString());
    String selectedUnit = selectedRole == 'admin'
        ? 'Administración general'
        : _canonicalUnit(availableUnits, (profile['unit'] ?? '').toString());
    String selectedSupervisorUid = (profile['supervisorUid'] ?? '').toString();
    final isCurrentUser = uid == widget.currentUid;

    final result = await _showDialogAndWait<Map<String, dynamic>>(
      (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Editar perfil'),
          content: SizedBox(
            width: 470,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('UID: $uid',
                      style: const TextStyle(
                          fontSize: 10.5, color: AppPalette.muted)),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Nombre completo',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: identificationController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Identificación',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Teléfono (8 dígitos)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailController,
                    readOnly: true,
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                      helperText: 'El correo de acceso se administra desde Firebase Authentication.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedRole,
                    decoration: const InputDecoration(
                      labelText: 'Rol',
                      border: OutlineInputBorder(),
                    ),
                    items: _roleOptions
                        .map((role) => DropdownMenuItem<String>(
                              value: role['id'],
                              child: Text(role['name']!),
                            ))
                        .toList(),
                    onChanged: isCurrentUser
                        ? null
                        : (value) => setDialogState(() {
                            selectedRole = value ?? selectedRole;
                            final options = _unitsForRole(
                              availableUnits,
                              selectedRole,
                              selectedUnit,
                            );
                            selectedUnit = selectedRole == 'admin'
                                ? 'Administración general'
                                : options.contains(selectedUnit)
                                    ? selectedUnit
                                    : options.isEmpty ? '' : options.first;
                            if (!_hasSupervisor(existingProfiles, selectedCampusId, selectedUnit, selectedSupervisorUid)) {
                              selectedSupervisorUid = '';
                            }
                          }),
                  ),
                  if (isCurrentUser)
                    const Padding(
                      padding: EdgeInsets.only(top: 5),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'No puede cambiar su propio rol desde esta pantalla.',
                          style: TextStyle(
                              fontSize: 10.5, color: AppPalette.warning),
                        ),
                      ),
                    ),
                  if (selectedRole != 'admin') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedCampusId,
                      decoration: const InputDecoration(
                        labelText: 'Sede asignada',
                        border: OutlineInputBorder(),
                      ),
                      items: _campuses
                          .map((campus) => DropdownMenuItem<String>(
                                value: (campus['id'] ?? '').toString(),
                                child: Text((campus['name'] ?? '').toString()),
                              ))
                          .toList(),
                      onChanged: (value) => setDialogState(() {
                        selectedCampusId = value ?? selectedCampusId;
                        if (!_hasSupervisor(existingProfiles, selectedCampusId, selectedUnit, selectedSupervisorUid)) {
                          selectedSupervisorUid = '';
                        }
                      }),
                    ),
                  ] else ...[
                    const SizedBox(height: 12),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('El administrador general no tiene una sede asignada.'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (selectedRole == 'admin')
                    const InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Unidad',
                        border: OutlineInputBorder(),
                      ),
                      child: Text('Administración general'),
                    )
                  else
                    _unitDropdown(
                      units: _unitsForRole(availableUnits, selectedRole, selectedUnit),
                      selectedUnit: selectedUnit,
                      onChanged: (value) => setDialogState(() {
                        selectedUnit = value ?? '';
                        if (!_hasSupervisor(existingProfiles, selectedCampusId, selectedUnit, selectedSupervisorUid)) {
                          selectedSupervisorUid = '';
                        }
                      }),
                    ),

                  if (selectedRole == 'declarant') ...[
                    const SizedBox(height: 12),
                    _supervisorDropdown(
                      profiles: existingProfiles,
                      campusId: selectedCampusId,
                      unit: selectedUnit,
                      selectedUid: selectedSupervisorUid,
                      onChanged: (value) => setDialogState(
                        () => selectedSupervisorUid = value ?? '',
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Acceso activo'),
                    subtitle: Text(isCurrentUser
                        ? 'No puede desactivar su propia cuenta.'
                        : 'Desactive el acceso sin borrar su historial.'),
                    value: selectedActive,
                    onChanged: isCurrentUser
                        ? null
                        : (value) => setDialogState(
                            () => selectedActive = value),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final campus = _campuses.firstWhere(
                    (item) => item['id'] == selectedCampusId,
                    orElse: () => <String, dynamic>{'id': '', 'name': ''});
                Navigator.of(dialogContext).pop({
                  'name': nameController.text.trim(),
                  'identification': identificationController.text.trim(),
                  'phone': phoneController.text.trim(),
                  'role': selectedRole,
                  'unit': selectedRole == 'admin' ? 'Administración general' : selectedUnit,
                  'supervisorUid': selectedRole == 'declarant' ? selectedSupervisorUid : '',
                  'campusId': selectedRole == 'admin' ? '' : selectedCampusId,
                  'campusName': selectedRole == 'admin' ? '' : (campus['name'] ?? '').toString(),
                  'active': selectedActive,
                });
              },
              child: const Text('Guardar cambios'),
            ),
          ],
        ),
      ),
    );

    nameController.dispose();
    identificationController.dispose();
    phoneController.dispose();
    emailController.dispose();
    if (result == null || !mounted) return;
    if ((result['name'] as String).isEmpty) {
      _showMessage('Digite el nombre completo.', isError: true);
      return;
    }
    if (result['role'] != 'admin' && (result['unit'] as String).trim().isEmpty) {
      _showMessage('Seleccione una unidad del catálogo.', isError: true);
      return;
    }
    final identification = (result['identification'] as String).trim();
    final phone = (result['phone'] as String).trim();
    if (result['role'] == 'declarant' && identification.isEmpty) {
      _showMessage('Digite la identificación del profesor.', isError: true);
      return;
    }
    if (result['role'] == 'declarant' && !RegExp(r'^\d{8}$').hasMatch(phone)) {
      _showMessage('El teléfono del profesor debe contener 8 dígitos.', isError: true);
      return;
    }
    if (result['role'] == 'declarant' &&
        !_hasSupervisor(
          existingProfiles,
          result['campusId'] as String,
          result['unit'] as String,
          result['supervisorUid'] as String,
        )) {
      _showMessage('Seleccione un superior jerárquico activo de la misma sede y unidad.', isError: true);
      return;
    }
    if (isCurrentUser && result['active'] != (profile['active'] == true)) {
      _showMessage('No puede desactivar su propia cuenta.', isError: true);
      return;
    }

    await _saveProfile(() async {
      await widget.repository.updateUserProfile(
        uid: uid,
        name: result['name'] as String,
        identification: identification,
        phone: phone,
        role: result['role'] as String,
        unit: result['unit'] as String,
        supervisorUid: result['supervisorUid'] as String,
        campusId: result['campusId'] as String,
        campusName: result['campusName'] as String,
        active: result['active'] as bool,
      );
    }, 'Datos actualizados.');
  }

  Future<T?> _showDialogAndWait<T>(WidgetBuilder builder) async {
    ModalRoute<dynamic>? dialogRoute;
    final result = await showDialog<T>(
      context: context,
      builder: (dialogContext) {
        dialogRoute ??= ModalRoute.of(dialogContext);
        return builder(dialogContext);
      },
    );
    if (dialogRoute != null) await dialogRoute!.completed;
    return result;
  }

  /// Solicita confirmación y retira el acceso de un perfil.
  /// Conserva la cuenta histórica para mantener firmas y auditoría.
  /// Impide eliminar la cuenta administradora que inició sesión.
  Future<void> _deleteProfile(Map<String, dynamic> profile) async {
    final uid = (profile['uid'] ?? '').toString();
    if (uid.isEmpty || uid == widget.currentUid) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar acceso de usuario'),
        content: Text('Se desactivará el acceso de ${(profile['name'] ?? 'este usuario').toString()}. Sus declaraciones, firmas e historial se conservarán.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppPalette.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Eliminar acceso'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _setProfileActive(uid, false);
  }

  /// Activa o desactiva una cuenta desde la lista administrativa.
  /// Guarda el estado en Firestore sin borrar sus referencias históricas.
  /// Actualiza la lista después de completar la operación.
  Future<void> _setProfileActive(String uid, bool active) async {
    await _saveProfile(
      () => widget.repository.setUserProfileActive(uid, active),
      active ? 'Acceso del usuario restaurado.' : 'Acceso del usuario eliminado.',
    );
  }

  /// Valida y guarda los cambios de un perfil.
  /// Comprueba la asignación de sede, unidad y superior cuando corresponde.
  /// Actualiza la información que controla los permisos del usuario.
  Future<void> _saveProfile(Future<void> Function() save, String success) async {
    setState(() => _saving = true);
    try {
      await save();
      if (!mounted) return;
      _reload();
      if (mounted) _showMessage(success);
    } catch (error) {
      if (mounted) _showMessage(
          error.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Vuelve a consultar los datos para actualizar la pantalla.
  /// Solicita al repositorio la información más reciente.
  /// Permite mostrar los cambios después de una operación.
  void _reload() {
    if (!mounted) return;
    setState(() {
      _profilesFuture = widget.repository.listUserProfiles();
      });
  }

  /// Muestra un mensaje temporal sobre el resultado de una acción.
  /// Distingue los avisos informativos de los errores.
  /// Permite comunicar lo ocurrido sin modificar el contenido del trámite.
  void _showMessage(String message, {bool isError = false}) {
    AppMessage.show(context, message, isError: isError);
  }

  /// Obtiene el nombre visible de la sede seleccionada.
  /// Relaciona el identificador interno con su denominación institucional.
  /// Devuelve el texto que se muestra en el perfil.
  String _campusName(String id, String name) {
    if (name.trim().isNotEmpty) return name.trim();
    for (final campus in _campuses) {
      if (campus['id'] == id) return (campus['name'] ?? '').toString();
    }
    return 'Sede sin asignar';
  }

  /// Convierte el rol interno en una etiqueta comprensible.
  /// Selecciona la denominación en español que corresponde al usuario.
  /// Devuelve el texto utilizado por la interfaz.
  String _roleLabel(String value) => switch (value) {
        'supervisor' => 'Superior jerárquico',
        'hr' => 'Recursos Humanos',
        'admin' || 'administrator' => 'Administrador general',
        'declarant' || 'declarante' => 'Profesor',
        _ => 'Rol desconocido',
      };

  static const List<Map<String, String>> _roleOptions = [
    {'id': 'declarant', 'name': 'Profesor'},
    {'id': 'supervisor', 'name': 'Superior jerárquico'},
    {'id': 'hr', 'name': 'Recursos Humanos'},
    {'id': 'admin', 'name': 'Administrador general'},
  ];
}
