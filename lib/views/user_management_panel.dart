import 'package:flutter/material.dart';

import '../models/app_user.dart';
import '../services/declaration_repository.dart';

/// Permite al administrador ajustar roles y asignaciones de perfiles existentes.
class UserManagementPanel extends StatefulWidget {
  const UserManagementPanel({
    super.key,
    required this.repository,
    required this.isDemo,
    required this.currentUid,
  });

  final DeclarationRepository repository;
  final bool isDemo;
  final String currentUid;

  @override
  State<UserManagementPanel> createState() => _UserManagementPanelState();
}

class _UserManagementPanelState extends State<UserManagementPanel> {
  late Future<List<Map<String, dynamic>>> _profilesFuture;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _profilesFuture = widget.repository.listUserProfiles();
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE1E7EB)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.manage_accounts_outlined, color: Color(0xFF176B68), size: 22),
            SizedBox(width: 10),
            Text('Perfiles y roles', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF1D4052))),
          ]),
          const SizedBox(height: 8),
          const Text(
            'Asigne el rol, unidad y superior de revisión a las cuentas que ya existen en Firebase Authentication.',
            style: TextStyle(fontSize: 12, color: Color(0xFF6F808B), height: 1.5),
          ),
          const SizedBox(height: 16),
          if (widget.isDemo)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(color: const Color(0xFFF0F7F6), borderRadius: BorderRadius.circular(10)),
              child: const Text(
                'En modo demostración los perfiles son simulados. Para probar cada rol, cierre sesión y selecciónelo en la pantalla de ingreso. La asignación permanente de roles está disponible al enlazar Firebase.',
                style: TextStyle(fontSize: 12, height: 1.5, color: Color(0xFF27645F)),
              ),
            )
          else
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _profilesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
                }
                if (snapshot.hasError) {
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('No se pudieron consultar los perfiles: ${snapshot.error}', style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                    Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: _reload, icon: const Icon(Icons.refresh), label: const Text('Reintentar'))),
                  ]);
                }
                final profiles = snapshot.data ?? [];
                if (profiles.isEmpty) return const Text('No hay perfiles en users/. Cree primero las cuentas en Firebase Authentication y sus documentos de perfil.');
                return Column(children: [
                  Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: _reload, icon: const Icon(Icons.refresh), label: const Text('Actualizar lista'))),
                  ...profiles.map(_profileCard),
                ]);
              },
            ),
          if (_saving) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(minHeight: 2),
          ],
        ]),
      );

  Widget _profileCard(Map<String, dynamic> profile) {
    final name = (profile['name'] ?? profile['displayName'] ?? 'Usuario sin nombre').toString();
    final email = (profile['email'] ?? '').toString();
    final role = (profile['role'] ?? 'declarant').toString();
    final unit = (profile['unit'] ?? '').toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(color: const Color(0xFFF9FBFC), borderRadius: BorderRadius.circular(11), border: Border.all(color: const Color(0xFFE3E9ED))),
      child: Row(children: [
        const CircleAvatar(backgroundColor: Color(0xFFE5F2F0), child: Icon(Icons.person_outline, color: Color(0xFF176B68))),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF244758))),
          const SizedBox(height: 3),
          Text(email.isEmpty ? 'Sin correo en el perfil' : email, style: const TextStyle(fontSize: 11, color: Color(0xFF71818B))),
          const SizedBox(height: 3),
          Text('${_roleLabel(role)} · ${unit.isEmpty ? 'Unidad sin asignar' : unit}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF176B68))),
        ])),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: _saving ? null : () => _editProfile(profile),
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: const Text('Editar'),
        ),
      ]),
    );
  }

  Future<void> _editProfile(Map<String, dynamic> profile) async {
    final uid = (profile['uid'] ?? '').toString();
    if (uid.isEmpty) return;
    String selectedRole = (profile['role'] ?? 'declarant').toString();
    if (!UserRole.values.any((role) => role.name == selectedRole)) selectedRole = 'declarant';
    final unitController = TextEditingController(text: (profile['unit'] ?? '').toString());
    final supervisorController = TextEditingController(text: (profile['supervisorUid'] ?? '').toString());
    final isCurrentUser = uid == widget.currentUid;
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Editar perfil'),
        content: SizedBox(width: 470, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('UID: $uid', style: const TextStyle(fontSize: 10.5, color: Color(0xFF71818B))),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            value: selectedRole,
            decoration: const InputDecoration(labelText: 'Rol', border: OutlineInputBorder()),
            items: UserRole.values.map((role) => DropdownMenuItem<String>(value: switch (role) { UserRole.declarant => 'declarant', UserRole.supervisor => 'supervisor', UserRole.hr => 'hr', UserRole.admin => 'admin' }, child: Text(role.label))).toList(),
            onChanged: isCurrentUser ? null : (value) => setDialogState(() => selectedRole = value ?? selectedRole),
          ),
          if (isCurrentUser) const Padding(padding: EdgeInsets.only(top: 5), child: Align(alignment: Alignment.centerLeft, child: Text('Por seguridad, no se puede cambiar el rol de la sesión actual.', style: TextStyle(fontSize: 10.5, color: Color(0xFF8B6A29)))),),
          const SizedBox(height: 12),
          TextField(controller: unitController, decoration: const InputDecoration(labelText: 'Unidad académica o administrativa', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: supervisorController, decoration: const InputDecoration(labelText: 'UID del superior asignado', hintText: 'Obligatorio para una persona declarante', border: OutlineInputBorder())),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop({
            'role': selectedRole,
            'unit': unitController.text.trim(),
            'supervisorUid': supervisorController.text.trim(),
          }), child: const Text('Guardar perfil')),
        ],
      )),
    );
    unitController.dispose();
    supervisorController.dispose();
    if (result == null || !mounted) return;
    if (result['role'] == 'declarant' && (result['supervisorUid'] ?? '').isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Asigne un UID de superior a la persona declarante.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.repository.updateUserProfile(
        uid: uid,
        role: result['role']!,
        unit: result['unit']!,
        supervisorUid: result['supervisorUid']!,
      );
      _reload();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Perfil actualizado. Los cambios de acceso aplican al iniciar sesión de nuevo.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _reload() => setState(() => _profilesFuture = widget.repository.listUserProfiles());

  String _roleLabel(String value) => switch (value) {
        'supervisor' => 'Superior jerárquico',
        'hr' => 'Administración / RR. HH.',
        'admin' => 'Administrador',
        _ => 'Persona declarante',
      };
}
