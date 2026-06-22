import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../services/ble_service.dart';

class CsvFilesScreen extends StatefulWidget {
  final BleService bleService;

  const CsvFilesScreen({super.key, required this.bleService});

  @override
  State<CsvFilesScreen> createState() => _CsvFilesScreenState();
}

class _CsvFilesScreenState extends State<CsvFilesScreen> {

  DateTime? _selectedDate;
  List<String> _files = [];
  StreamSubscription? _fileSub;
  bool _loading = true;
  double _downloadProgress = 0.0;

  /* ===================== DATE HELPERS ===================== */

  String _formatToFileName(DateTime date) {
    final yy = (date.year % 100).toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');
    return "L$yy$mm$dd.CSV";
  }

  String _todayFileName() => _formatToFileName(DateTime.now());

  /* ===================== INIT ===================== */

  @override
  void initState() {
    super.initState();
    widget.bleService.requestFileList(); // 🔥 WICHTIG


    _fileSub = widget.bleService.fileListStream.listen((files) {
      if (!mounted) return;
      // Nur updaten wenn kein Download läuft
      if (!widget.bleService.isDownloading) {
        final today = _todayFileName();
        files.sort((a, b) {
          if (a == today) return -1;
          if (b == today) return 1;
          return b.compareTo(a);
        });
        setState(() {
          _files = files;
          _loading = false;
        });
      }
    });

    widget.bleService.requestFileList();

  }

  @override
  void dispose() {
    _fileSub?.cancel();
    super.dispose();
  }

  /* ===================== DATE PICKER ===================== */

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
    );

    if (picked == null) return;

    setState(() => _selectedDate = picked);

    final fileName = _formatToFileName(picked);

    if (_files.contains(fileName)) {
      _openFile(fileName);
    } else {
      _snack("Keine Datei fuer dieses Datum");
    }
  }

  /* ===================== FILE HELPERS ===================== */

  Future<File> _localCsvFile(String fileName) async {
    final dir = await getExternalStorageDirectory();
    return File("${dir!.path}/$fileName");
  }

  Future<bool> _ensureDownloaded(String fileName) async {
    setState(() {
      _loading = true;
      _downloadProgress = 0.0;
    });

    final completer = Completer<bool>();
    late StreamSubscription downloadSub;
    late StreamSubscription progressSub;

    progressSub = widget.bleService.progressStream.listen((p) {
      if (mounted) {
        setState(() => _downloadProgress = p);
      }
    });

    downloadSub = widget.bleService.downloadStream.listen((name) {
      final cleanReceived = name.replaceAll(RegExp(r'[^a-zA-Z0-9.]'), '');
      final cleanExpected = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9.]'), '');
      if (cleanReceived == cleanExpected && !completer.isCompleted) {
        completer.complete(true);
      }
    });

    try {
      await widget.bleService.requestFile(fileName);
      return await completer.future.timeout(const Duration(seconds: 130));
    } on TimeoutException {
      _snack("Timeout — Datei eventuell unvollstaendig");
      return false;
    } finally {
      await downloadSub.cancel();
      await progressSub.cancel();
      if (mounted) setState(() => _loading = false);
    }
  }

  /* ===================== OPEN FILE ===================== */

  Future<void> _openFile(String fileName) async {
    final success = await _ensureDownloaded(fileName);

    if (success) {
      final file = await _localCsvFile(fileName);
      final result = await OpenFilex.open(file.path);

      if (result.type != ResultType.done) {
        _snack("Konnte Datei nicht oeffnen: ${result.message}");
        _shareFile(fileName);
      }
    }
  }

  /* ===================== SHARE ===================== */

  Future<void> _shareFile(String fileName) async {
    final success = await _ensureDownloaded(fileName);

    if (success) {
      final file = await _localCsvFile(fileName);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: "Wetterdaten Log: $fileName",
      );
    } else {
      _snack("Datei konnte nicht zum Teilen geladen werden");
    }
  }

  /* ===================== DELETE ===================== */

  Future<void> _deleteFile(String fileName) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Datei loeschen?"),
        content: Text("Willst du '$fileName' wirklich vom Sensor-Node loeschen?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Abbrechen"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Loeschen", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (ok != true) return;

    await widget.bleService.deleteFile(fileName);
    _snack("Delete Request fuer $fileName gesendet");
  }

  /* ===================== SNACK ===================== */

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  /* ===================== UI ===================== */

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Taegliche CSV Dateien"),
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range),
            onPressed: _pickDate,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() => _loading = true);
              widget.bleService.requestFileList();
            },
          ),
        ],
      ),
      body: _loading
          ? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(
              value: _downloadProgress > 0 ? _downloadProgress : null,
            ),
            const SizedBox(height: 16),
            Text(
              _downloadProgress > 0
                  ? "Download: ${(_downloadProgress * 100).toInt()}%"
                  : "Kommuniziere mit Gateway...",
            ),
          ],
        ),
      )
          : _files.isEmpty
          ? const Center(child: Text("Keine CSV Dateien gefunden"))
          : Column(
        children: [
          if (_selectedDate != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                "Datum: ${_selectedDate!.day}.${_selectedDate!.month}.${_selectedDate!.year}",
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          Expanded(
            child: ListView.builder(
              itemCount: _files.length,
              itemBuilder: (context, index) {
                final fileName = _files[index];

                return Card(
                  margin: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  child: ListTile(
                    leading: const Icon(
                        Icons.insert_drive_file,
                        color: Colors.blue),
                    title: Text(fileName,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold)),
                    subtitle: const Text(
                        "Tippen zum Oeffnen / Teilen"),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.share,
                              color: Colors.green),
                          onPressed: () => _shareFile(fileName),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete,
                              color: Colors.red),
                          onPressed: () => _deleteFile(fileName),
                        ),
                      ],
                    ),
                    onTap: () => _openFile(fileName),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}