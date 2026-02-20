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

  Future<void> _openFile(String fileName) async {
    final file = await _localCsvFile(fileName);

    if (!await file.exists()) {
      _snack("❌ Datei existiert nicht");
      return;
    }

    await OpenFilex.open(file.path);
  }

  Future<void> _shareFile(String fileName) async {
    final file = await _localCsvFile(fileName);

    if (!await file.exists()) {
      _snack("❌ Datei existiert nicht");
      return;
    }

    await Share.shareXFiles(
      [XFile(file.path)],
      text: "CSV Log Datei: $fileName",
    );
  }

  Future<void> _deleteFile(String fileName) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Datei löschen?"),
        content: Text("Willst du '$fileName' wirklich löschen?"),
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

    await widget.bleService.deleteFile(fileName);

    setState(() {
      _files.remove(fileName);
    });

    _snack("🗑 Gelöscht: $fileName");
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Tägliche CSV Dateien"),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() => _loading = true);
              widget.bleService.requestFileList();
            },
          )
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _files.isEmpty
          ? const Center(child: Text("Keine CSV Dateien gefunden"))
          : ListView.builder(
        itemCount: _files.length,
        itemBuilder: (context, index) {
          final fileName = _files[index];

          return Card(
            margin: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 6),
            child: ListTile(
              leading: const Icon(Icons.insert_drive_file),
              title: Text(fileName),
              subtitle: const Text(
                  "Tippen: öffnen | Teilen oder Löschen rechts"),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.open_in_new),
                    onPressed: () => _openFile(fileName),
                  ),
                  IconButton(
                    icon: const Icon(Icons.share),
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
    );
  }
}