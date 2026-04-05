import 'dart:io';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:intl/intl.dart';

Future<String> exportAnalyticsPDF({
  required Map<String, Map<String, int>> monthlyData,
  int? selectedYear,
  int? selectedMonth,
}) async {
  final pdf = pw.Document();

  pdf.addPage(
    pw.MultiPage(
      build: (context) {
        List<pw.Widget> widgets = [];

        widgets.add(
          pw.Text(
            "TMU Violation Analytics Report",
            style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
          ),
        );

        widgets.add(pw.SizedBox(height: 10));

        if (selectedYear != null) {
          widgets.add(pw.Text("Year: $selectedYear"));
        }

        if (selectedMonth != null) {
          widgets.add(
            pw.Text(
              "Month: ${DateFormat.MMMM().format(DateTime(0, selectedMonth))}",
            ),
          );
        }

        widgets.add(pw.SizedBox(height: 20));

        monthlyData.forEach((month, violations) {
          int total = violations.values.fold(0, (a, b) => a + b);

          widgets.add(
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  month,
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),

                pw.SizedBox(height: 8),

                ...violations.entries.map(
                  (v) => pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [pw.Text(v.key), pw.Text(v.value.toString())],
                  ),
                ),

                pw.Divider(),

                pw.Text(
                  "Total Violations: $total",
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),

                pw.SizedBox(height: 20),
              ],
            ),
          );
        });

        return widgets;
      },
    ),
  );

  if (await Permission.storage.request().isDenied) {
    throw Exception("Storage permission denied");
  }

  final directory = await getApplicationDocumentsDirectory();

  final fileName = "tmu_analytics_${DateTime.now().millisecondsSinceEpoch}.pdf";

  final file = File("${directory.path}/$fileName");

  await file.writeAsBytes(await pdf.save());

  return file.path;
}
