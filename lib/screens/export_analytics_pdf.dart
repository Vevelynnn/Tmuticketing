import 'dart:io';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';

Future<String> exportAnalyticsPDF({
  required Map<String, Map<String, int>> monthlyData,
  int? selectedYear,
  int? selectedMonth,
}) async {
  final pdf = pw.Document();

  final now = DateTime.now();

  // ── Filter data based on year/month ───────────────────
  final filtered = <String, Map<String, int>>{};

  monthlyData.forEach((key, value) {
    final date = DateFormat('MMMM yyyy').parse(key);

    if (selectedYear != null && date.year != selectedYear) return;
    if (selectedMonth != null && date.month != selectedMonth) return;

    filtered[key] = value;
  });

  // ── Compute totals ────────────────────────────────────
  int grandTotal = 0;
  final overall = <String, int>{};

  for (var entry in filtered.entries) {
    for (var v in entry.value.entries) {
      overall[v.key] = (overall[v.key] ?? 0) + v.value;
      grandTotal += v.value;
    }
  }

  // ── Title label ───────────────────────────────────────
  String title = 'Violation Analytics Report';

  if (selectedYear != null && selectedMonth != null) {
    title +=
        '\n${DateFormat('MMMM').format(DateTime(0, selectedMonth))} $selectedYear';
  } else if (selectedYear != null) {
    title += '\nYear $selectedYear';
  } else if (selectedMonth != null) {
    title +=
        '\nMonth: ${DateFormat('MMMM').format(DateTime(0, selectedMonth))}';
  } else {
    title += '\nAll Records';
  }

  // ── Build PDF ─────────────────────────────────────────
  pdf.addPage(
    pw.MultiPage(
      build:
          (context) => [
            pw.Text(
              title,
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 10),
            pw.Text('Generated: ${DateFormat.yMMMMd().format(now)}'),
            pw.Divider(),

            pw.Text(
              'Total Violations: $grandTotal',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),

            pw.SizedBox(height: 12),

            // ── Breakdown ───────────────────────────────
            pw.Text(
              'Violation Breakdown',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),

            pw.SizedBox(height: 8),

            ...overall.entries.map((e) {
              return pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(child: pw.Text(e.key)),
                  pw.Text('${e.value}'),
                ],
              );
            }),

            pw.SizedBox(height: 20),

            // ── Monthly Sections ────────────────────────
            ...filtered.entries.map((month) {
              return pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    month.key,
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  pw.SizedBox(height: 6),

                  ...month.value.entries.map((v) {
                    return pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [pw.Text(v.key), pw.Text('${v.value}')],
                    );
                  }),

                  pw.Divider(),
                ],
              );
            }),
          ],
    ),
  );

  // ── Save file ─────────────────────────────────────────
  final dir = await getApplicationDocumentsDirectory();

  final file = File(
    '${dir.path}/analytics_${DateTime.now().millisecondsSinceEpoch}.pdf',
  );

  await file.writeAsBytes(await pdf.save());

  return file.path;
}
