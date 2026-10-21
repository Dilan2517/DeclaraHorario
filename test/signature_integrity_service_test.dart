import 'package:flutter_test/flutter_test.dart';
import 'package:declarahorario/models/declaration.dart';
import 'package:declarahorario/services/signature_integrity_service.dart';

  /// Registra las pruebas de integridad de las firmas.
void main() {
  final service = SignatureIntegrityService();

  /// Registra las pruebas de integridad de las firmas.
  Declaration sample({String state = 'BORRADOR', String observation = 'Horario docente'}) => Declaration(
        id: 'test-1', ownerUid: 'user-1', ownerName: 'Persona de prueba',
        identification: '123', phone: '8888', email: 'test@example.com',
        unit: 'Sede del Sur', period: 'Ciclo I', state: state, version: 1,
        createdAt: '2026-01-01T08:00:00', updatedAt: state == 'BORRADOR' ? '2026-01-01T08:00:00' : '2026-01-02T10:00:00',
        currentResponsible: state, supervisorUid: 'supervisor-1', observations: observation,
        appointments: const [Appointment(
          workplace: 'UCR', position: 'Docencia', expectedWeeklyHours: 3,
          validFrom: '2026-01-01', validTo: '2026-06-30',
          blocks: [ScheduleBlock(day: 'Lunes', startTime: '08:00', endTime: '11:00')],
        )],
      );

  test('la huella no cambia por cambios de estado o actualización', () {
    final first = service.hashDeclaration(sample());
    final second = service.hashDeclaration(sample(state: 'PENDIENTE_FIRMA_SUPERIOR'));
    expect(first, second);
    expect(service.verify(sample(state: 'PENDIENTE_FIRMA_SUPERIOR'), first), isTrue);
  });

  test('la huella cambia cuando se modifica el contenido firmado', () {
    final original = service.hashDeclaration(sample());
    final changed = service.hashDeclaration(sample(observation: 'Horario modificado'));
    expect(changed, isNot(original));
    expect(service.verify(sample(observation: 'Horario modificado'), original), isFalse);
  });
}
