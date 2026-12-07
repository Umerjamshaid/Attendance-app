import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/attendance_report.dart';

final _unsafePrefix = RegExp(r'^[\s\u200b-\u200f\ufeff]*[=+@\-＝＋＠－]');
String _csvCell(String s) {
  final clean = s.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ');
  return _unsafePrefix.hasMatch(clean) ? "'$clean" : clean;
}

Uint8List reportCsv(AttendanceReport report) {
  final rows = [
    [
      'Office',
      'Time zone',
      'Office day',
      'Local check-in time',
      'Employee code',
      'Employee name',
    ],
    for (final r in report.rows)
      [
        report.office,
        report.timezone,
        r.day,
        r.time,
        r.code,
        r.name,
      ].map(_csvCell).toList(),
  ];
  return utf8.encode(
    Csv(quoteMode: QuoteMode.always, addBom: true).encode(rows),
  );
}

typedef _PdfInput = ({
  AttendanceReport report,
  String range,
  ByteData latin,
  ByteData arabic,
});
Future<Uint8List> _renderPdf(_PdfInput input) async {
  final report = input.report;
  final latin = pw.Font.ttf(input.latin);
  final arabic = pw.Font.ttf(input.arabic);
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: latin, fontFallback: [arabic]),
  );
  final rtl = RegExp(r'[\u0600-\u06ff]');
  pw.Widget label(String text, double size) => pw.Text(
    text,
    textDirection: rtl.hasMatch(text)
        ? pw.TextDirection.rtl
        : pw.TextDirection.ltr,
    // Shape the whole Arabic run together instead of falling back per glyph.
    style: pw.TextStyle(
      fontSize: size,
      font: rtl.hasMatch(text) ? arabic : latin,
      fontFallback: [latin, arabic],
    ),
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      maxPages: 200,
      margin: const pw.EdgeInsets.all(36),
      footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: label('P Attendance  |  ${c.pageNumber} / ${c.pagesCount}', 9),
      ),
      build: (_) => [
        label(report.office, 20),
        pw.SizedBox(height: 6),
        label('Attendance report  |  ${input.range}', 12),
        label('${report.rows.length} check-ins  |  ${report.timezone}', 10),
        pw.SizedBox(height: 14),
        pw.TableHelper.fromTextArray(
          headers: ['Office day', 'Local check-in', 'Code', 'Employee'],
          data: [
            for (final r in report.rows)
              [r.day, r.time, r.code, label(r.name, 9)],
          ],
          border: null,
          headerAlignment: pw.Alignment.centerLeft,
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
          oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
          headerStyle: const pw.TextStyle(fontSize: 10),
          cellStyle: const pw.TextStyle(fontSize: 9),
          defaultColumnWidth: const pw.FlexColumnWidth(),
          columnWidths: const {
            1: pw.FlexColumnWidth(1.6),
            3: pw.FlexColumnWidth(1.5),
          },
        ),
      ],
    ),
  );
  return doc.save();
}

Future<Uint8List> reportPdf(AttendanceReport report, String range) async {
  final latin = await rootBundle.load('assets/fonts/OfficeInter.ttf');
  final arabic = await rootBundle.load(
    'assets/fonts/NotoNaskhArabic-Regular.ttf',
  );
  return compute(_renderPdf, (
    report: report,
    range: range,
    latin: latin,
    arabic: arabic,
  ));
}

bool get reportSaveSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

Future<bool> saveAttendanceReport(
  AttendanceReport report,
  ReportFormat format,
  DateTime start,
  DateTime end,
  bool Function() stillCurrent,
) async {
  final from = reportDay(start), to = reportDay(end);
  final bytes = format == ReportFormat.pdf
      ? await reportPdf(report, '$from to $to')
      : reportCsv(report);
  if (!stillCurrent()) return false;
  final dir = await (await getTemporaryDirectory()).createTemp(
    'attendance-export-',
  );
  final file = File('${dir.path}/attendance-${from}_$to.${format.name}');
  try {
    await file.writeAsBytes(bytes);
    if (!stillCurrent()) return false;
    return await FlutterFileDialog.saveFile(
          params: SaveFileDialogParams(
            sourceFilePath: file.path,
            localOnly: true,
            mimeTypesFilter: [
              format == ReportFormat.pdf ? 'application/pdf' : 'text/csv',
            ],
          ),
        ) !=
        null;
  } finally {
    try {
      if (await file.exists()) await file.delete();
      await dir.delete();
    } on FileSystemException {
      // Temporary storage may already have been reclaimed by the OS.
    }
  }
}
