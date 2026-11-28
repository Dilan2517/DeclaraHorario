import 'package:flutter_test/flutter_test.dart';
import 'package:declarahorario/core/status_labels.dart';

void main() {
  group('Estado de ciclo cerrado', () {
    test('muestra la etiqueta de ciclo cerrado', () {
      expect(StatusLabels.forState('CICLO_CERRADO'), 'Ciclo cerrado');
    });

    test('explica que el trámite se conserva como historial', () {
      expect(
        StatusLabels.descriptionForState('CICLO_CERRADO'),
        contains('conserva'),
      );
    });
  });
}
