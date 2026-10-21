import 'package:flutter_test/flutter_test.dart';
import 'package:declarahorario/models/declaration.dart';
import 'package:declarahorario/services/validation_service.dart';

  /// Registra las pruebas de las reglas de horario y jornada.
void main() {
  final validator = ValidationService();

  /// Registra las pruebas de las reglas de horario y jornada.
  Appointment appointment({
    String workplace = 'UCR Sede del Sur',
    double expected = 6,
    List<ScheduleBlock> blocks = const [
      ScheduleBlock(day: 'Lunes', startTime: '08:00', endTime: '11:00'),
      ScheduleBlock(day: 'Lunes', startTime: '13:00', endTime: '16:00'),
    ],
  }) => Appointment(
        workplace: workplace,
        position: 'Docencia',
        expectedWeeklyHours: expected,
        validFrom: '2026-01-01',
        validTo: '2026-12-31',
        blocks: blocks,
      );

  test('acepta bloques válidos y separados por el descanso', () {
    final result = validator.validate([appointment()]);
    expect(result.errors, isEmpty);
    expect(result.totalWeeklyHours, 6);
  });

  test('detecta traslapes, incluso cuando un bloque contiene a otro', () {
    final result = validator.validate([
      appointment(blocks: const [
        ScheduleBlock(day: 'Martes', startTime: '08:00', endTime: '17:00'),
        ScheduleBlock(day: 'Martes', startTime: '09:00', endTime: '10:00'),
        ScheduleBlock(day: 'Martes', startTime: '11:00', endTime: '12:00'),
      ]),
    ]);
    expect(result.errors.where((item) => item.contains('Traslape')).length, greaterThanOrEqualTo(2));
  });

  test('rechaza bloques que empiezan antes de las 07:00', () {
    final result = validator.validate([
      appointment(blocks: const [
        ScheduleBlock(day: 'Lunes', startTime: '06:00', endTime: '07:00'),
      ]),
    ]);
    expect(result.errors.any((item) => item.contains('horario institucional de 07:00 a 20:00')), isTrue);
  });

  test('rechaza bloques que terminan después de las 20:00', () {
    final result = validator.validate([
      appointment(blocks: const [
        ScheduleBlock(day: 'Lunes', startTime: '19:00', endTime: '20:30'),
      ]),
    ]);
    expect(result.errors.any((item) => item.contains('horario institucional de 07:00 a 20:00')), isTrue);
  });

  test('rechaza bloques que invaden de 12:00 a 13:00', () {
    final result = validator.validate([
      appointment(blocks: const [
        ScheduleBlock(day: 'Miércoles', startTime: '11:30', endTime: '13:30'),
      ]),
    ]);
    expect(result.errors.any((item) => item.contains('horario excluido')), isTrue);
  });

  test('rechaza más de diez horas declaradas en un mismo día', () {
    final result = validator.validate([
      appointment(
        expected: 11,
        blocks: const [
          ScheduleBlock(day: 'Jueves', startTime: '07:00', endTime: '12:00'),
          ScheduleBlock(day: 'Jueves', startTime: '13:00', endTime: '19:00'),
        ],
      ),
    ]);
    expect(result.errors.any((item) => item.contains('máximo de 10 horas')), isTrue);
  });

  test('bloquea el caso de 07:00-12:00 y 13:00-22:00 por más de diez horas y por salir del horario institucional', () {
    final result = validator.validate([
      appointment(
        expected: 14,
        blocks: const [
          ScheduleBlock(day: 'Lunes', startTime: '07:00', endTime: '12:00'),
          ScheduleBlock(day: 'Lunes', startTime: '13:00', endTime: '22:00'),
        ],
      ),
    ]);
    expect(result.errors.any((item) => item.contains('máximo de 10 horas')), isTrue);
    expect(result.errors.any((item) => item.contains('horario institucional de 07:00 a 20:00')), isTrue);
  });

  test('reporta límites horarios y diferencia de jornada en el mismo resultado', () {
    final result = validator.validate([
      appointment(
        expected: 1,
        blocks: const [
          ScheduleBlock(day: 'Lunes', startTime: '07:00', endTime: '12:00'),
          ScheduleBlock(day: 'Lunes', startTime: '13:00', endTime: '22:00'),
        ],
      ),
    ]);
    expect(result.errors.any((item) => item.contains('máximo de 10 horas')), isTrue);
    expect(result.errors.any((item) => item.contains('jornada esperada')), isTrue);
    expect(result.errors.first.contains('horario institucional de 07:00 a 20:00'), isTrue);
  });

  test('acepta diez horas exactas en un día y rechaza más de diez', () {
    final valid = validator.validate([
      appointment(expected: 10, blocks: const [
        ScheduleBlock(day: 'Sábado', startTime: '07:00', endTime: '12:00'),
        ScheduleBlock(day: 'Sábado', startTime: '13:00', endTime: '18:00'),
      ]),
    ]);
    expect(valid.errors.where((item) => item.contains('máximo de 10 horas')), isEmpty);

    final invalid = validator.validate([
      appointment(expected: 11, blocks: const [
        ScheduleBlock(day: 'Sábado', startTime: '07:00', endTime: '12:00'),
        ScheduleBlock(day: 'Sábado', startTime: '13:00', endTime: '19:00'),
      ]),
    ]);
    expect(invalid.errors.any((item) => item.contains('máximo de 10 horas')), isTrue);
  });

  test('el máximo semanal derivado es 60 horas entre lunes y sábado', () {
    final blocks = <ScheduleBlock>[];
    for (final day in ValidationService.days) {
      blocks.add(ScheduleBlock(day: day, startTime: '07:00', endTime: '12:00'));
      blocks.add(ScheduleBlock(day: day, startTime: '13:00', endTime: '18:00'));
    }
    final valid = validator.validate([appointment(expected: 60, blocks: blocks)]);
    expect(valid.errors.where((item) => item.contains('máximo semanal posible de 60 horas')), isEmpty);
    expect(valid.totalWeeklyHours, 60);

    final overBlocks = <ScheduleBlock>[];
    for (final day in ValidationService.days) {
      overBlocks.add(ScheduleBlock(day: day, startTime: '07:00', endTime: '12:00'));
      overBlocks.add(ScheduleBlock(day: day, startTime: '13:00', endTime: '18:30'));
    }
    final invalid = validator.validate([appointment(expected: 63, blocks: overBlocks)]);
    expect(invalid.errors.any((item) => item.contains('máximo semanal posible de 60 horas')), isTrue);
  });

  test('rechaza una hora final que no sigue a la inicial', () {
    final result = validator.validate([
      appointment(blocks: const [
        ScheduleBlock(day: 'Viernes', startTime: '10:00', endTime: '10:00'),
      ]),
    ]);
    expect(result.errors.any((item) => item.contains('debe ser posterior')), isTrue);
  });

  test('rechaza exactamente el bloque excluido de 12:00 a 13:00', () {
    final result = validator.validate([
      appointment(blocks: const [
        ScheduleBlock(day: 'Lunes', startTime: '12:00', endTime: '13:00'),
      ]),
    ]);
    expect(result.errors.any((item) => item.contains('horario excluido')), isTrue);
  });

  test('informa el intervalo exacto del traslape', () {
    final result = validator.validate([
      appointment(blocks: const [
        ScheduleBlock(day: 'Lunes', startTime: '13:00', endTime: '17:00', institution: 'Institución A'),
      ]),
      appointment(
        workplace: 'Institución B',
        expected: 4,
        blocks: const [
          ScheduleBlock(day: 'Lunes', startTime: '16:00', endTime: '20:00', institution: 'Institución B'),
        ],
      ),
    ]);
    expect(result.errors.any((item) => item.contains('conflicto 16:00-17:00')), isTrue);
  });

  test('no detecta traslape si las vigencias no se cruzan', () {
    final first = Appointment(
      workplace: 'Ciclo I', position: 'Docencia', expectedWeeklyHours: 3,
      validFrom: '2026-01-01', validTo: '2026-06-30',
      blocks: const [ScheduleBlock(day: 'Lunes', startTime: '08:00', endTime: '11:00')],
    );
    final second = Appointment(
      workplace: 'Ciclo II', position: 'Docencia', expectedWeeklyHours: 3,
      validFrom: '2026-07-01', validTo: '2026-12-31',
      blocks: const [ScheduleBlock(day: 'Lunes', startTime: '08:00', endTime: '11:00')],
    );
    final result = validator.validate([first, second]);
    expect(result.errors.where((item) => item.contains('Traslape')), isEmpty);
  });

  test('no suma el máximo diario de períodos que no coinciden', () {
    final first = Appointment(
      workplace: 'Ciclo I', position: 'Docencia', expectedWeeklyHours: 8,
      validFrom: '2026-01-01', validTo: '2026-06-30',
      blocks: const [
        ScheduleBlock(day: 'Lunes', startTime: '08:00', endTime: '12:00'),
        ScheduleBlock(day: 'Lunes', startTime: '13:00', endTime: '17:00'),
      ],
    );
    final second = Appointment(
      workplace: 'Ciclo II', position: 'Docencia', expectedWeeklyHours: 8,
      validFrom: '2026-07-01', validTo: '2026-12-31',
      blocks: const [
        ScheduleBlock(day: 'Lunes', startTime: '08:00', endTime: '12:00'),
        ScheduleBlock(day: 'Lunes', startTime: '13:00', endTime: '17:00'),
      ],
    );
    final result = validator.validate([first, second]);
    expect(result.errors.any((item) => item.contains('máximo de 10 horas')), isFalse);
    expect(result.hoursPerDay['Lunes'], 8);
  });

  test('permite que un bloque termine exactamente a las 12:00', () {
    final result = validator.validate([
      appointment(blocks: const [
        ScheduleBlock(day: 'Lunes', startTime: '11:00', endTime: '12:00'),
      ]),
    ]);
    expect(result.errors.any((item) => item.contains('horario excluido')), isFalse);
  });

  test('rechaza más de diez horas sumadas entre nombramientos simultáneos', () {
    final appointments = [
      appointment(expected: 4, blocks: const [
        ScheduleBlock(day: 'Martes', startTime: '07:00', endTime: '11:00'),
      ]),
      appointment(workplace: 'Institución B', expected: 4, blocks: const [
        ScheduleBlock(day: 'Martes', startTime: '13:00', endTime: '17:00'),
      ]),
      appointment(workplace: 'Institución C', expected: 4, blocks: const [
        ScheduleBlock(day: 'Martes', startTime: '17:00', endTime: '21:00'),
      ]),
    ];
    final result = validator.validate(appointments);
    expect(result.errors.any((item) => item.contains('máximo de 10 horas')), isTrue);
  });
}
