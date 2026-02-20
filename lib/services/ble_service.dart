import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:csv/csv.dart';




class BleService {
  final StreamController<List<String>> _fileListController =
  StreamController.broadcast();

  Stream<List<String>> get fileListStream =>
      _fileListController.stream;
  bool _loggingEnabled = true;

  bool get isLoggingActive => _loggingEnabled;

  DateTime? _lastLoggedTime;
  Duration logInterval = const Duration(minutes: 2);

  BleService() {
    _log("BleService gestartet | Hash: $hashCode");
  }

  BluetoothDevice? connectedDevice;
  BluetoothCharacteristic? notifyCharacteristic;
  BluetoothCharacteristic? writeCharacteristic;

  StreamSubscription? _connectionSub;
  StreamSubscription? _notifySub;

  final StreamController<Map<String, dynamic>> _dataController =
  StreamController.broadcast();

  Stream<Map<String, dynamic>> get dataStream => _dataController.stream;

  final List<Map<String, dynamic>> logData = [];

  Timer? _cycleTimer;
  int _logCounter = 0;

  static const int maxLogsPerCycle = 15;
  static const Duration cycleDuration = Duration(minutes: 30);

  void _log(String msg) {
    if (kDebugMode) {
      debugPrint("[BleService] $msg");
    }
  }

  /* ================= SCAN ================= */

  Future<void> startScan() async {
    await FlutterBluePlus.startScan(timeout: const Duration(seconds: 5));
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
  }

  /* ================= CONNECT ================= */

  Future<void> connect(BluetoothDevice device) async {
    await disconnect();

    try {
      await device.connect(autoConnect: false);


      connectedDevice = device;

      _connectionSub = device.connectionState.listen((state) {
        _log("Connection State: $state");
      });

      await _discoverServices(device);

      _startLoggingCycle();

      _log("✅ Verbunden & Services bereit");
    } catch (e) {
      _log("❌ Connect Fehler: $e");
    }
  }

  /* ================= SERVICE DISCOVERY ================= */

  Future<void> _discoverServices(BluetoothDevice device) async {
    notifyCharacteristic = null;
    writeCharacteristic = null;

    final services = await device.discoverServices();

    for (var service in services) {
      for (var char in service.characteristics) {
        final uuid = char.uuid.toString().toLowerCase();

        _log("Service: ${service.uuid}");
        _log("Char: $uuid");
        _log("notify: ${char.properties.notify}");
        _log("write: ${char.properties.write}");
        _log("writeWithoutResponse: ${char.properties.writeWithoutResponse}");

        // 🔔 Notify automatisch nehmen
        if (char.properties.notify && notifyCharacteristic == null) {
          notifyCharacteristic = char;
          await char.setNotifyValue(true);

          _notifySub = char.lastValueStream.listen((value) {
            _log("RAW DATA: $value");
            if (value.length >= 3) {
              _parseSensorData(value);
            }
          });

          _log("✅ Notify aktiviert: $uuid");
        }

        // ✍ Write automatisch nehmen
        if ((char.properties.write ||
            char.properties.writeWithoutResponse) &&
            writeCharacteristic == null) {
          writeCharacteristic = char;
          _log("✅ Write aktiviert: $uuid");
        }
      }
    }

    if (notifyCharacteristic == null) {
      _log("❌ KEIN Notify gefunden");
    }

    if (writeCharacteristic == null) {
      _log("❌ KEIN Write gefunden");
    }
  }

  Future<void> setLogging(bool enable) async {
    _loggingEnabled = enable;

    if (enable) {
      _lastLoggedTime = null;
      logData.clear();
      _logCounter = 0;

      await _createNewCsvFile();

      _log("🟢 Logging gestartet");
    } else {
      _log("🔴 Logging gestoppt");
    }
  }

  Future<void> setLogInterval(int minutes) async {
    await sendCommand([0xB1, minutes]);
  }

  File? _currentFile;

  Future<void> _createNewCsvFile() async {
    final directory = await getApplicationDocumentsDirectory();

    final now = DateTime.now();
    final fileName =
        "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day
        .toString().padLeft(2, '0')}.csv";

    _currentFile = File("${directory.path}/$fileName");

    if (!await _currentFile!.exists()) {
      await _currentFile!.writeAsString(
          "timestamp,temperature,humidity\n");
    }
  }


  /* ================= LOGGING SYSTEM ================= */

  void _startLoggingCycle() {
    _cycleTimer?.cancel();
    _logCounter = 0;
    logData.clear();

    _log("🕒 Neuer 30-Minuten Zyklus gestartet");

    _cycleTimer = Timer.periodic(cycleDuration, (timer) async {
      await _saveCycleCsv();
      logData.clear();
      _logCounter = 0;
      _log("🔄 Neuer Logging Zyklus gestartet");
    });
  }

  /* ================= SENSOR ================= */

  Future<void> _parseSensorData(List<int> value) async {
    if (value.length < 3) return;

    int tempRaw = (value[0] << 8) | value[1];
    if (tempRaw > 32767) tempRaw -= 65536;

    double temp = tempRaw / 10.0;
    int hum = value[2];

    final now = DateTime.now();

    final data = {
      "timestamp": now,
      "temperature": temp,
      "humidity": hum,
    };

    // 🔹 Live Anzeige bleibt sofort
    _dataController.add(data);

    // 🔹 Nur loggen wenn aktiviert
    if (_loggingEnabled &&
        (_lastLoggedTime == null ||
            now.difference(_lastLoggedTime!) >= logInterval)) {

      _lastLoggedTime = now;

      if (_currentFile != null) {
        final line =
            "${now.toIso8601String()},$temp,$hum\n";

        await _currentFile!.writeAsString(
          line,
          mode: FileMode.append,
        );

        _log("💾 In CSV gespeichert");
      }
    }
  }


  /* ================= AUTOMATISCHER CSV SAVE ================= */

  Future<void> _saveCycleCsv() async {
    if (logData.isEmpty) {
      _log("⚠ Keine Daten zum Speichern");
      return;
    }

    final directory = await getApplicationDocumentsDirectory();

    final fileName =
        "mesh_log_${DateTime.now().toIso8601String().replaceAll(":", "-")}.csv";

    final file = File("${directory.path}/$fileName");

    List<List<dynamic>> rows = [
      ['timestamp', 'temperature', 'humidity']
    ];

    for (var e in logData) {
      rows.add([
        e['timestamp'].toString(),
        e['temperature'],
        e['humidity'],
      ]);
    }

    final csvData = const ListToCsvConverter().convert(rows);

    await file.writeAsString(csvData);

    _log("💾 30-Min CSV gespeichert: $fileName");
  }


  Future<void> requestFileList() async {
    final directory = await getApplicationDocumentsDirectory();
    final files = Directory(directory.path).listSync();

    List<String> csvFiles = [];

    for (var file in files) {
      if (file is File && file.path.endsWith(".csv")) {
        csvFiles.add(file.uri.pathSegments.last);
      }
    }

    _fileListController.add(csvFiles);
  }

  Future<void> deleteFile(String fileName) async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File("${directory.path}/$fileName");

    if (await file.exists()) {
      await file.delete();
    }

    await requestFileList();
  }


  /* ================= MANUELLER EXPORT ================= */

  Future<File> saveCsv() async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File("${directory.path}/mesh_export.csv");

    List<List<dynamic>> rows = [
      ['timestamp', 'temperature', 'humidity']
    ];

    for (var e in logData) {
      rows.add([
        e['timestamp'].toString(),
        e['temperature'],
        e['humidity'],
      ]);
    }

    final csvData = const ListToCsvConverter().convert(rows);

    _log("💾 Manueller CSV Export erstellt");
    return await file.writeAsString(csvData);
  }

  void clearLogs() {
    logData.clear();
    _logCounter = 0;
    _log("🗑 Logs gelöscht");
  }

  /* ================= WRITE ================= */

  Future<void> sendCommand(List<int> data) async {
    if (writeCharacteristic == null) {
      _log("❌ Write Characteristic fehlt");
      return;
    }

    try {
      await writeCharacteristic!.write(data, withoutResponse: false);
      _log("📤 Gesendet: $data");
    } catch (e) {
      _log("❌ Write Fehler: $e");
    }
  }

  /* ================= DISCONNECT ================= */

  Future<void> disconnect() async {
    _cycleTimer?.cancel();
    await _notifySub?.cancel();
    await _connectionSub?.cancel();

    await connectedDevice?.disconnect();

    notifyCharacteristic = null;
    writeCharacteristic = null;
    connectedDevice = null;

    _log("🔌 Getrennt");
  }
}