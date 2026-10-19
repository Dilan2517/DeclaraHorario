import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/declaration.dart';

/// Genera la representación imprimible de la declaración jurada.
class PdfService {
  /// Abre el cuadro de impresión del navegador para guardar el PDF.
  Future<void> printDeclaration(Declaration declaration) async {
    final bytes = await generateBytes(declaration);
    await Printing.layoutPdf(
      onLayout: (format) async => bytes,
      name: 'DeclaraHorario-v${declaration.version}-${declaration.id}.pdf',
    );
  }

  /// Crea el archivo PDF con datos personales, nombramientos, horarios y firmas.
  Future<Uint8List> generateBytes(Declaration declaration) async {
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(34),
        build: (context) => [
          pw.Text(
            'UNIVERSIDAD DE COSTA RICA',
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          pw.SizedBox(height: 3),
          pw.Text('DECLARACIÓN JURADA DE HORARIO Y JORNADA DE TRABAJO',
              style: pw.TextStyle(
                fontSize: 15,
                fontWeight: pw.FontWeight.bold,
              )),
          pw.SizedBox(height: 8),
          pw.Text('Período: ${declaration.period}    Versión: ${declaration.version}'),
          pw.Text('Estado: ${declaration.state}'),
          pw.Divider(),
          _sectionTitle('1. Datos de la persona declarante'),
          _line('Nombre completo', declaration.ownerName),
          _line('Identificación', declaration.identification),
          _line('Teléfono', declaration.phone),
          _line('Correo', declaration.email),
          _line('Unidad', declaration.unit),
          pw.SizedBox(height: 10),
          _sectionTitle('2. Nombramientos y horarios'),
          ...declaration.appointments.asMap().entries.map((entry) {
            final appointment = entry.value;
            return pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 9),
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    '${entry.key + 1}. ${appointment.workplace}${appointment.isExternal ? ' (otra institución)' : ''}',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                  _line('Cargo o categoría', appointment.position),
                  _line('Jornada esperada', '${appointment.expectedWeeklyHours} horas semanales'),
                  _line('Vigencia', '${appointment.validFrom} al ${appointment.validTo}'),
                  pw.SizedBox(height: 4),
                  pw.TableHelper.fromTextArray(
                    headers: const ['Día', 'Inicio', 'Fin', 'Institución'],
                    data: appointment.blocks
                        .map((block) => [
                              block.day,
                              block.startTime,
                              block.endTime,
                              block.institution.isEmpty
                                  ? appointment.workplace
                                  : block.institution,
                            ])
                        .toList(),
                    headerStyle: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 8,
                    ),
                    cellStyle: const pw.TextStyle(fontSize: 8),
                    cellPadding: const pw.EdgeInsets.all(4),
                    border: pw.TableBorder.all(color: PdfColors.grey300),
                  ),
                ],
              ),
            );
          }),
          pw.SizedBox(height: 5),
          _sectionTitle('3. Observaciones'),
          pw.Text(declaration.observations.isEmpty
              ? 'Sin observaciones.'
              : declaration.observations),
          if (declaration.returnObservation.isNotEmpty) ...[
            pw.SizedBox(height: 6),
            _line('Última devolución', declaration.returnObservation),
          ],
          pw.SizedBox(height: 10),
          _sectionTitle('4. Declaración bajo juramento'),
          pw.Text(
            'Declaro bajo juramento que la información consignada en este documento es verdadera y completa. Comprendo que esta firma interna registra mi confirmación dentro del sistema y no sustituye una firma digital certificada.',
            textAlign: pw.TextAlign.justify,
          ),
          pw.SizedBox(height: 9),
          _sectionTitle('5. Firmas registradas'),
          if (declaration.signatures.isEmpty)
            pw.Text('No hay firmas registradas en la versión actual.')
          else
            ...declaration.signatures.map((signature) => pw.Container(
                  margin: const pw.EdgeInsets.only(bottom: 7),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _line(
                        signature.kind == 'declarant'
                            ? 'Persona declarante'
                            : 'Superior jerárquico',
                        signature.name,
                      ),
                      _line('Fecha y hora', signature.dateTime),
                      _line('Versión firmada', signature.version.toString()),
                      _line('Identificador', signature.signatureId),
                      _line('Huella SHA-256', signature.hash),
                      pw.Divider(color: PdfColors.grey300),
                    ],
                  ),
                )),
          pw.SizedBox(height: 12),
          pw.Text(
            'Documento generado por DeclaraHorario. La firma registrada corresponde a una confirmación interna del sistema.',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ],
      ),
    );
    return document.save();
  }

  pw.Widget _sectionTitle(String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Text(
          value,
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
        ),
      );

  pw.Widget _line(String label, String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 2),
        child: pw.RichText(
          text: pw.TextSpan(children: [
            pw.TextSpan(
              text: '$label: ',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            pw.TextSpan(text: value.isEmpty ? 'No indicado' : value),
          ]),
        ),
      );
}
