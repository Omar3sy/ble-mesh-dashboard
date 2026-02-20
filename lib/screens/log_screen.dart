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
  List<String> _files = [];
  StreamSubscription? _fileSub;

  // Optional: Zeigt gerade Download/Löschen pro Datei
  final Set<String> _busyFiles = {};

  bool _loading = true;

  @override
  void initState() {
    super.initState();

    _fileSub = widget.bleService.fileListStream.listen((files) {
      if (!mounted) return;
      setState(() {
        _files = files;
        _loading = false;
      });
    });

    widget.bleService.requestFileList();
  }

  @override
  void dispose() {
    _fileSub?.cancel();
    super.dispose();
  }

  Future<File> _localCsvFile(String fileName) async {
    final dir = await getApplicationDocumentsDirectory();
    return File("${dir.path}/$fileName");
  }

  Future<void> _downloadIfNeeded(String fileName) async {
    final local = await _localCsvFile(fileName);
    if (await local.exists()) return;

    // Master -> Handy Download starten
    // Diese Funktion MUSS in BleService existieren (siehe unten)
    await widget.bleService.requestFile(fileName);
  }

  Future<void> _openFile(String fileName) async {
    setState(() => _busyFiles.add(fileName));
    try {
      await _downloadIfNeeded(fileName);

      final local = await _localCsvFile(fileName);
      if (!await local.exists()) {
        _snack("❌ Datei nicht geladen: $fileName");
        return;
      }

      await OpenFilex.open(local.path);
    } catch (e) {
      _snack("❌ Öffnen fehlgeschlagen: $e");
    } finally {
      if (mounted) setState(() => _busyFiles.remove(fileName));
    }
  }

  Future<void> _shareFile(String fileName) async {
    setState(() => _busyFiles.add(fileName));
    try {
      await _downloadIfNeeded(fileName);

      final local = await _localCsvFile(fileName);
      if (!await local.exists()) {
        _snack("❌ Datei nicht geladen: $fileName");
        return;
      }

      await Share.shareXFiles(
        [XFile(local.path)],
        text: "Mesh Log Datei: $fileName",
      );
    } catch (e) {
      _snack("❌ Teilen fehlgeschlagen: $e");
    } finally {
      if (mounted) setState(() => _busyFiles.remove(fileName));
    }
  }

  Future<void> _deleteFile(String fileName) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Datei löschen?"),
        content: Text("Willst du '$fileName' wirklich löschen?\n\n"
            "Das löscht die Datei auf der SD-Karte (Master)."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Abbrechen"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Löschen"),
          ),
        ],
      ),
    );

    if (ok != true) return;

    setState(() => _busyFiles.add(fileName));
    try {
      // SD-Datei löschen (Master)
      // Diese Funktion MUSS in BleService existieren (siehe unten)
      await widget.bleService.deleteFile(fileName);

      // Optional: lokale Kopie auch löschen
      final local = await _localCsvFile(fileName);
      if (await local.exists()) {
        await local.delete();
      }

      // Liste neu holen oder lokal entfernen
      setState(() {
        _files.remove(fileName);
      });

      _snack("🗑 Gelöscht: $fileName");
    } catch (e) {
      _snack("❌ Löschen fehlgeschlagen: $e");
    } finally {
      if (mounted) setState(() => _busyFiles.remove(fileName));
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Tägliche CSV Dateien"),
        actions: [
          IconButton(
            tooltip: "Aktualisieren",
            onPressed: () {
              setState(() => _loading = true);
              widget.bleService.requestFileList();
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _files.isEmpty
          ? const Center(child: Text("Keine Dateien auf SD gefunden"))
          : ListView.builder(
        itemCount: _files.length,
        itemBuilder: (context, index) {
          final fileName = _files[index];
          final busy = _busyFiles.contains(fileName);

          return Card(
            margin: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 6),
            child: ListTile(
              leading: const Icon(Icons.insert_drive_file),
              title: Text(fileName),
              subtitle: busy
                  ? const Text("Bitte warten…")
                  : const Text("Tippen: öffnen | Long-Press: löschen"),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (busy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else ...[
                    IconButton(
                      tooltip: "Öffnen",
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () => _openFile(fileName),
                    ),
                    IconButton(
                      tooltip: "Teilen",
                      icon: const Icon(Icons.share),
                      onPressed: () => _shareFile(fileName),
                    ),
                    IconButton(
                      tooltip: "Löschen",
                      icon: const Icon(Icons.delete, color: Colors.red),
                      onPressed: () => _deleteFile(fileName),
                    ),
                  ],
                ],
              ),
              onTap: () => _openFile(fileName),
              onLongPress: () => _deleteFile(fileName),
            ),
          );
        },
      ),
    );
  }
}
