import 'dart:io';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:path_provider/path_provider.dart';

class CsvChartScreen extends StatefulWidget {
  final String fileName;

  const CsvChartScreen({super.key, required this.fileName});

  @override
  State<CsvChartScreen> createState() => _CsvChartScreenState();
}

class _CsvChartScreenState extends State<CsvChartScreen> {
  List<FlSpot> tempSpots = [];

  @override
  void initState() {
    super.initState();
    _loadCsv();
  }

  Future<void> _loadCsv() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File("${dir.path}/${widget.fileName}");

    if (!await file.exists()) return;

    final lines = await file.readAsLines();

    int index = 0;

    for (int i = 1; i < lines.length; i++) {
      final parts = lines[i].split(";");

      if (parts.length >= 5) {
        final temp = double.tryParse(parts[3]);
        if (temp != null) {
          tempSpots.add(FlSpot(index.toDouble(), temp));
          index++;
        }
      }
    }

    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.fileName)),
      body: tempSpots.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : LineChart(
        LineChartData(
          lineBarsData: [
            LineChartBarData(
              spots: tempSpots,
              isCurved: true,
            )
          ],
        ),
      ),
    );
  }
}