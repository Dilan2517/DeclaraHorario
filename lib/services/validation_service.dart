import '../models/declaration.dart';

/// Resultado de la validación de horarios y jornada.
class ValidationResult {
  const ValidationResult({
    required this.errors,
    required this.warnings,
    required this.hoursPerDay,
    required this.totalWeeklyHours,
  });

  final List<String> errors;
  final List<String> warnings;
  final Map<String, double> hoursPerDay;
  final double totalWeeklyHours;

  bool get isValid => errors.isEmpty;
}

/// Aplica las reglas de horario definidas para DeclaraHorario.
class ValidationService {
  static const List<String> days = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
  ];

  /// Valida horas, fechas de vigencia, traslapes, descanso y máximos diarios.
  ValidationResult validate(List<Appointment> appointments) {
    final errors = <String>[];
    final warnings = <String>[];
    final byDay = <String, List<_Interval>>{};

    for (final appointment in appointments) {
      if (appointment.workplace.trim().isEmpty) {
        errors.add('Cada nombramiento debe indicar el lugar de trabajo.');
      }
      if (appointment.position.trim().isEmpty) {
        errors.add('Cada nombramiento debe indicar el cargo o categoría.');
      }
      if (appointment.expectedWeeklyHours < 0 || appointment.expectedWeeklyHours > 60) {
        errors.add('La jornada esperada debe estar entre 0 y 60 horas semanales.');
      }

      final startDate = _parseDate(appointment.validFrom);
      final endDate = _parseDate(appointment.validTo);
      if (appointment.validFrom.trim().isEmpty || appointment.validTo.trim().isEmpty) {
        errors.add('El nombramiento de ${appointment.workplace} debe indicar fecha inicial y final.');
      } else if (startDate == null || endDate == null) {
        errors.add('La vigencia del nombramiento de ${appointment.workplace} contiene una fecha inválida.');
      } else if (endDate.isBefore(startDate)) {
        errors.add('La fecha final del nombramiento debe ser igual o posterior a la inicial.');
      }

      if (appointment.blocks.isEmpty) {
        errors.add('El nombramiento de ${appointment.workplace} debe tener al menos un bloque horario.');
      }

      var appointmentMinutes = 0;
      for (final block in appointment.blocks) {
        if (!days.contains(block.day)) {
          errors.add('El día ${block.day} no es válido.');
          continue;
        }
        final start = _toMinutes(block.startTime);
        final end = _toMinutes(block.endTime);
        if (start == null || end == null) {
          errors.add('Hay una hora inválida el ${block.day}.');
          continue;
        }
        if (end <= start) {
          errors.add('El fin (${block.endTime}) debe ser posterior al inicio (${block.startTime}) el ${block.day}.');
          continue;
        }
        // El bloque se rechaza si cualquier parte toca el intervalo excluido.
        if (start < 13 * 60 && end > 12 * 60) {
          errors.add('El bloque ${block.startTime}-${block.endTime} del ${block.day} invade el horario excluido de 12:00 a 13:00.');
        }
        byDay.putIfAbsent(block.day, () => []).add(_Interval(
          start: start,
          end: end,
          label: block.institution.isEmpty ? appointment.workplace : block.institution,
          validFrom: startDate,
          validTo: endDate,
        ));
        appointmentMinutes += end - start;
      }

      final actual = appointmentMinutes / 60;
      if ((actual - appointment.expectedWeeklyHours).abs() > 0.01) {
        warnings.add('${appointment.workplace}: se declararon ${actual.toStringAsFixed(1)} h y la jornada esperada es ${appointment.expectedWeeklyHours.toStringAsFixed(1)} h semanales.');
      }
    }

    for (final entry in byDay.entries) {
      final intervals = entry.value..sort((a, b) => a.start.compareTo(b.start));
      for (var index = 0; index < intervals.length; index++) {
        final current = intervals[index];
        for (var otherIndex = index + 1; otherIndex < intervals.length; otherIndex++) {
          final other = intervals[otherIndex];
          if (other.start >= current.end) break;
          if (_validityOverlaps(current, other) && other.start < current.end && current.start < other.end) {
            final conflictStart = current.start > other.start ? current.start : other.start;
            final conflictEnd = current.end < other.end ? current.end : other.end;
            errors.add('Traslape el ${entry.key}: conflicto ${_fromMinutes(conflictStart)}-${_fromMinutes(conflictEnd)} entre ${current.label} (${_fromMinutes(current.start)}-${_fromMinutes(current.end)}) y ${other.label} (${_fromMinutes(other.start)}-${_fromMinutes(other.end)}).');
          }
        }
      }
    }

    // Calcula el total semanal máximo para nombramientos vigentes al mismo tiempo.
    final allIntervals = byDay.values.expand((items) => items).toList();
    final weeklyCandidateDates = <DateTime>{};
    for (final interval in allIntervals) {
      if (interval.validFrom != null) weeklyCandidateDates.add(interval.validFrom!);
      if (interval.validTo != null) {
        weeklyCandidateDates.add(interval.validTo!);
        weeklyCandidateDates.add(interval.validTo!.add(const Duration(days: 1)));
      }
    }
    if (weeklyCandidateDates.isEmpty) weeklyCandidateDates.add(DateTime(2000, 1, 1));
    var totalWeeklyMinutes = 0;
    for (final date in weeklyCandidateDates) {
      var activeMinutes = 0;
      for (final interval in allIntervals) {
        final startsBefore = interval.validFrom == null || !date.isBefore(interval.validFrom!);
        final endsAfter = interval.validTo == null || !date.isAfter(interval.validTo!);
        if (startsBefore && endsAfter) activeMinutes += interval.end - interval.start;
      }
      if (activeMinutes > totalWeeklyMinutes) totalWeeklyMinutes = activeMinutes;
    }

    final hoursPerDay = <String, double>{};
    for (final day in days) {
      final intervals = byDay[day] ?? const <_Interval>[];
      final candidateDates = <DateTime>{};
      for (final interval in intervals) {
        if (interval.validFrom != null) candidateDates.add(interval.validFrom!);
        if (interval.validTo != null) {
          candidateDates.add(interval.validTo!);
          candidateDates.add(interval.validTo!.add(const Duration(days: 1)));
        }
      }
      // Si no hay fechas, se usa una fecha de referencia para horarios sin vigencia.
      if (candidateDates.isEmpty) candidateDates.add(DateTime(2000, 1, 1));
      var maximumMinutes = 0;
      for (final date in candidateDates) {
        var activeMinutes = 0;
        for (final interval in intervals) {
          final startsBefore = interval.validFrom == null || !date.isBefore(interval.validFrom!);
          final endsAfter = interval.validTo == null || !date.isAfter(interval.validTo!);
          if (startsBefore && endsAfter) activeMinutes += interval.end - interval.start;
        }
        if (activeMinutes > maximumMinutes) maximumMinutes = activeMinutes;
      }
      hoursPerDay[day] = maximumMinutes / 60;
      if (maximumMinutes > 10 * 60) {
        errors.add('$day supera el máximo de 10 horas declaradas (${(maximumMinutes / 60).toStringAsFixed(1)} h).');
      }
    }

    return ValidationResult(
      errors: errors.toSet().toList(),
      warnings: warnings.toSet().toList(),
      hoursPerDay: hoursPerDay,
      totalWeeklyHours: totalWeeklyMinutes / 60,
    );
  }

  DateTime? _parseDate(String value) => value.trim().isEmpty ? null : DateTime.tryParse(value);

  bool _validityOverlaps(_Interval first, _Interval second) {
    // Fechas vacías o inválidas no deben usarse para ocultar un conflicto.
    if (first.validFrom == null || first.validTo == null || second.validFrom == null || second.validTo == null) return true;
    return !first.validTo!.isBefore(second.validFrom!) && !second.validTo!.isBefore(first.validFrom!);
  }

  /// Convierte una hora en formato HH:mm a minutos desde medianoche.
  int? _toMinutes(String value) {
    final parts = value.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null || hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
  }

  /// Convierte minutos desde medianoche a HH:mm.
  String _fromMinutes(int value) {
    final hour = (value ~/ 60).toString().padLeft(2, '0');
    final minute = (value % 60).toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}

class _Interval {
  const _Interval({required this.start, required this.end, required this.label, required this.validFrom, required this.validTo});
  final int start;
  final int end;
  final String label;
  final DateTime? validFrom;
  final DateTime? validTo;
}
