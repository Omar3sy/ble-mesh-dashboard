import 'dart:io';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import 'room_history_service.dart';
import '../screens/room_model.dart';

class ReportService {
  /// Generiert einen PDF-Report — User wählt Räume aus
  static Future<void> generateAndShareReport(
      BuildContext context,
      List<Room> rooms,
      ) async {
    // Räume-Auswahl Dialog zeigen
    final selectedRooms = await _showRoomSelectionDialog(context, rooms);
    if (selectedRooms == null || selectedRooms.isEmpty) return;

    // Zeitraum wählen
    final timeRange = await _showTimeRangeDialog(context);
    if (timeRange == null) return;

    // PDF generieren
    final pdf = await _buildPdf(selectedRooms, timeRange);

    final now = DateTime.now();
    final dateStr = "${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}";

    await Printing.sharePdf(
      bytes: await pdf.save(),
      filename: "meshsense_report_${dateStr.replaceAll('.', '-')}.pdf",
    );
  }

  // ─── Räume-Auswahl Dialog ───
  static Future<List<Room>?> _showRoomSelectionDialog(
      BuildContext context,
      List<Room> allRooms,
      ) async {
    final selected = <Room>{};
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return await showDialog<List<Room>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          backgroundColor: Theme.of(ctx).cardColor,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 600),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF00BCD4), Color(0xFF0097A7)],
                    ),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(20),
                      topRight: Radius.circular(20),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.picture_as_pdf_rounded,
                            color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("PDF-Bericht",
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700)),
                            Text("Räume auswählen",
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Alle/Keine
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () => setLocal(() {
                            selected.clear();
                            selected.addAll(allRooms);
                          }),
                          icon: const Icon(Icons.select_all_rounded, size: 16),
                          label: const Text("Alle"),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF00BCD4),
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () => setLocal(() => selected.clear()),
                          icon: const Icon(Icons.deselect_rounded, size: 16),
                          label: const Text("Keine"),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.grey,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),

                // Räume-Liste
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: allRooms.length,
                    itemBuilder: (_, i) {
                      final room = allRooms[i];
                      final isSelected = selected.contains(room);
                      return CheckboxListTile(
                        value: isSelected,
                        onChanged: (v) => setLocal(() {
                          if (v == true) {
                            selected.add(room);
                          } else {
                            selected.remove(room);
                          }
                        }),
                        title: Text(room.name,
                            style: TextStyle(
                              color: isDark ? Colors.white : Colors.black,
                              fontWeight: FontWeight.w500,
                            )),
                        subtitle: Text(
                          room.mac.isNotEmpty ? room.mac : "Mesh-Only",
                          style: TextStyle(
                            color: (isDark ? Colors.white : Colors.black)
                                .withOpacity(0.5),
                            fontSize: 11,
                          ),
                        ),
                        secondary: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00BCD4).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.room_rounded,
                              color: Color(0xFF00BCD4), size: 20),
                        ),
                        activeColor: const Color(0xFF00BCD4),
                      );
                    },
                  ),
                ),

                const Divider(height: 1),

                // Buttons
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(
                            "Abbrechen",
                            style: TextStyle(
                              color: (isDark ? Colors.white : Colors.black)
                                  .withOpacity(0.5),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: selected.isEmpty
                              ? null
                              : () => Navigator.pop(ctx, selected.toList()),
                          icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                          label: Text("Weiter (${selected.length})"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF00BCD4),
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Zeitraum Dialog ───
  static Future<Duration?> _showTimeRangeDialog(BuildContext context) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return await showDialog<Duration>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.access_time_rounded, color: Color(0xFF00BCD4)),
            SizedBox(width: 10),
            Text("Zeitraum wählen"),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _timeRangeOption(ctx, "Letzte Stunde", Icons.schedule_rounded,
                const Duration(hours: 1), isDark),
            _timeRangeOption(ctx, "Letzte 6 Stunden", Icons.history_rounded,
                const Duration(hours: 6), isDark),
            _timeRangeOption(ctx, "Letzte 24 Stunden", Icons.today_rounded,
                const Duration(hours: 24), isDark),
            _timeRangeOption(ctx, "Letzte 7 Tage", Icons.calendar_view_week_rounded,
                const Duration(days: 7), isDark),
          ],
        ),
      ),
    );
  }

  static Widget _timeRangeOption(
      BuildContext ctx, String label, IconData icon,
      Duration duration, bool isDark,
      ) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFF00BCD4).withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: const Color(0xFF00BCD4), size: 20),
      ),
      title: Text(label,
          style: TextStyle(
              color: isDark ? Colors.white : Colors.black,
              fontWeight: FontWeight.w500)),
      onTap: () => Navigator.pop(ctx, duration),
    );
  }

  // ─── PDF erstellen ───
  static Future<pw.Document> _buildPdf(
      List<Room> rooms,
      Duration timeRange,
      ) async {
    final pdf = pw.Document();
    final now = DateTime.now();
    final dateStr = "${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}";
    final timeStr = "${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}";

    final timeRangeLabel = timeRange.inDays >= 1
        ? "Letzte ${timeRange.inDays} ${timeRange.inDays == 1 ? 'Tag' : 'Tage'}"
        : "Letzte ${timeRange.inHours} ${timeRange.inHours == 1 ? 'Stunde' : 'Stunden'}";

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        header: (context) => pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(
                color: PdfColor.fromInt(0xFF00BCD4),
                width: 2,
              ),
            ),
          ),
          padding: const pw.EdgeInsets.only(bottom: 10),
          margin: const pw.EdgeInsets.only(bottom: 20),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text("MeshSense",
                      style: pw.TextStyle(
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromInt(0xFF00BCD4),
                      )),
                  pw.Text("Smart Home System",
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.grey,
                      )),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(dateStr, style: const pw.TextStyle(fontSize: 12)),
                  pw.Text(timeStr, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey)),
                ],
              ),
            ],
          ),
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 20),
          child: pw.Text(
            "Seite ${context.pageNumber} von ${context.pagesCount}",
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey),
          ),
        ),
        build: (context) => [
          // Titel
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              gradient: pw.LinearGradient(
                colors: [
                  PdfColor.fromInt(0xFFE0F7FA),
                  PdfColor.fromInt(0xFFB2EBF2),
                ],
              ),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  "Klima-Bericht",
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text("Zeitraum: $timeRangeLabel"),
                pw.Text("${rooms.length} ${rooms.length == 1 ? 'Raum' : 'Räume'} ausgewertet"),
              ],
            ),
          ),
          pw.SizedBox(height: 20),

          // Zusammenfassung
          pw.Text("Zusammenfassung",
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              )),
          pw.SizedBox(height: 8),
          _buildSummaryTable(rooms, timeRange),
          pw.SizedBox(height: 20),

          // Details pro Raum
          pw.Text("Detaillierte Auswertung",
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              )),
          pw.SizedBox(height: 8),

          ...rooms.map((room) => _buildRoomDetail(room, timeRange)),
        ],
      ),
    );

    return pdf;
  }

  static pw.Widget _buildSummaryTable(List<Room> rooms, Duration timeRange) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
      columnWidths: {
        0: const pw.FlexColumnWidth(2.5),
        1: const pw.FlexColumnWidth(1.5),
        2: const pw.FlexColumnWidth(1.5),
        3: const pw.FlexColumnWidth(1.5),
      },
      children: [
        // Header
        pw.TableRow(
          decoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFF00BCD4)),
          children: [
            _tableCell("Raum", isHeader: true),
            _tableCell("Ø Temp", isHeader: true),
            _tableCell("Ø Feuchte", isHeader: true),
            _tableCell("Ø CO₂", isHeader: true),
          ],
        ),
        // Daten
        ...rooms.map((room) {
          final avg = RoomHistoryService.getAverages(room.roomId, timeRange: timeRange);
          return pw.TableRow(
            children: [
              _tableCell(room.name),
              _tableCell(avg.isEmpty ? "-" : "${avg["temperature"]!.toStringAsFixed(1)}°C"),
              _tableCell(avg.isEmpty ? "-" : "${avg["humidity"]!.toStringAsFixed(0)}%"),
              _tableCell(avg.isEmpty ? "-" : "${avg["co2"]!.toStringAsFixed(0)} ppm"),
            ],
          );
        }),
      ],
    );
  }

  static pw.Widget _tableCell(String text, {bool isHeader = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(8),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: isHeader ? 10 : 10,
          fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: isHeader ? PdfColors.white : PdfColors.black,
        ),
      ),
    );
  }

  static pw.Widget _buildRoomDetail(Room room, Duration timeRange) {
    final avg = RoomHistoryService.getAverages(room.roomId, timeRange: timeRange);
    final minMax = RoomHistoryService.getMinMax(room.roomId, timeRange: timeRange);
    final samples = RoomHistoryService.getRecentSamples(room.roomId, timeRange: timeRange);

    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 16),
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          // Raum-Header
          pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 8),
            decoration: pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(
                  color: PdfColor.fromInt(0xFF00BCD4),
                  width: 1,
                ),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(room.name,
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromInt(0xFF00BCD4),
                    )),
                pw.Text(
                  room.mac.isNotEmpty ? room.mac : "Mesh-Only",
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),

          if (avg.isEmpty)
            pw.Text(
              "Keine Daten für diesen Zeitraum verfügbar",
              style: pw.TextStyle(
                fontSize: 10,
                color: PdfColors.grey,
                fontStyle: pw.FontStyle.italic,
              ),
            )
          else ...[
            // Stats Cards
            pw.Row(
              children: [
                pw.Expanded(child: _buildStatCard(
                  "Temperatur",
                  "${avg["temperature"]!.toStringAsFixed(1)}°C",
                  "Min: ${minMax["temperature"]!["min"]!.toStringAsFixed(1)}°C",
                  "Max: ${minMax["temperature"]!["max"]!.toStringAsFixed(1)}°C",
                  PdfColor.fromInt(0xFFFF9800),
                )),
                pw.SizedBox(width: 6),
                pw.Expanded(child: _buildStatCard(
                  "Feuchtigkeit",
                  "${avg["humidity"]!.toStringAsFixed(0)}%",
                  "Min: ${minMax["humidity"]!["min"]}%",
                  "Max: ${minMax["humidity"]!["max"]}%",
                  PdfColor.fromInt(0xFF2196F3),
                )),
                pw.SizedBox(width: 6),
                pw.Expanded(child: _buildStatCard(
                  "CO₂",
                  "${avg["co2"]!.toStringAsFixed(0)} ppm",
                  "Min: ${minMax["co2"]!["min"]} ppm",
                  "Max: ${minMax["co2"]!["max"]} ppm",
                  _co2PdfColor((avg["co2"] ?? 0).toInt()),
                )),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Text(
              "${samples.length} Messwerte erfasst",
              style: const pw.TextStyle(
                fontSize: 9,
                color: PdfColors.grey,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static pw.Widget _buildStatCard(
      String label, String value, String min, String max, PdfColor color,
      ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColor(color.red, color.green, color.blue, 0.08),
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: PdfColor(color.red, color.green, color.blue, 0.3), width: 0.5),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label,
              style: pw.TextStyle(
                fontSize: 9,
                color: color,
                fontWeight: pw.FontWeight.bold,
              )),
          pw.SizedBox(height: 4),
          pw.Text(value,
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              )),
          pw.SizedBox(height: 4),
          pw.Text(min, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
          pw.Text(max, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
        ],
      ),
    );
  }

  static PdfColor _co2PdfColor(int co2) {
    if (co2 >= 1200) return PdfColor.fromInt(0xFFEF5350);
    if (co2 >= 800) return PdfColor.fromInt(0xFFFF9800);
    return PdfColor.fromInt(0xFF4CAF50);
  }

  /// CSV-Export (unverändert)
  static Future<String> generateCsv(List<Room> rooms) async {
    final buffer = StringBuffer();
    buffer.writeln("Raum,Zeitstempel,Temperatur (°C),Luftfeuchtigkeit (%),CO2 (ppm)");

    for (final room in rooms) {
      final samples = RoomHistoryService.getRecentSamples(room.roomId);
      for (final s in samples) {
        buffer.writeln(
            "${room.name},${(s["timestamp"] as DateTime).toIso8601String()},"
                "${s["temperature"]},${s["humidity"]},${s["co2"]}"
        );
      }
    }

    final dir = await getApplicationDocumentsDirectory();
    final now = DateTime.now();
    final filename = "meshsense_${now.year}${now.month.toString().padLeft(2,'0')}${now.day.toString().padLeft(2,'0')}.csv";
    final file = File("${dir.path}/$filename");
    await file.writeAsString(buffer.toString());
    return file.path;
  }
}