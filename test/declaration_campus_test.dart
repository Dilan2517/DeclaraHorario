import 'package:flutter_test/flutter_test.dart';
import 'package:declarahorario/models/declaration.dart';
import 'package:declarahorario/services/signature_integrity_service.dart';
  /// Registra las pruebas del identificador de sede en las declaraciones.
void main() {
  /// Registra las pruebas del identificador de sede en las declaraciones.
  Declaration makeDeclaration() => const Declaration(
        id: 'test-1',
        ownerUid: 'user-1',
        ownerName: 'Profesor de prueba',
        identification: '1-1111-1111',
        phone: '8888-0000',
        email: 'profesor@example.com',
        unit: 'Sede del Sur',
        period: 'II Ciclo 2026',
        state: 'BORRADOR',
        version: 1,
        createdAt: '2026-10-18T12:00:00Z',
        updatedAt: '2026-10-18T12:00:00Z',
        currentResponsible: 'Persona declarante',
        appointments: const [],
        observations: '',
        campusId: 'sur',
      );

  group('Campus de la declaración', () {
    test('guarda campusId al convertir a un mapa', () {
      expect(makeDeclaration().toMap()['campusId'], 'sur');
    });

    test('recupera campusId desde un mapa', () {
      final restored = Declaration.fromMap(makeDeclaration().toMap());
      expect(restored.campusId, 'sur');
    });

    test('conserva campusId al copiar la declaración', () {
      final copy = makeDeclaration().copyWith(state: 'VALIDADA');
      expect(copy.campusId, 'sur');
    });

    test('incluye campusId en la huella de integridad', () {
      final declaration = makeDeclaration();
      final otherCampus = declaration.copyWith(campusId: 'pacifico');
      final service = SignatureIntegrityService();

      expect(
        service.hashDeclaration(declaration),
        isNot(service.hashDeclaration(otherCampus)),
      );
    });
  });
}
