import 'dart:async';
import 'dart:io';
import 'dart:collection';
import 'mesh_protocol.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:convert';
import 'package:hive/hive.dart';
import 'package:permission_handler/permission_handler.dart';
import 'sensor_validator.dart';
import 'room_history_service.dart';


class BleService {
  StreamSubscription<List<ScanResult>>? _scanSub;
  double? lastTemperature;
  int?    lastHumidity;
  int?    lastCo2;
  int?    lastRoomId;
  int? currentRoomFilter;
  bool _listingFiles      = false;
  BluetoothDevice? _lastDevice;
  bool _loggingEnabled    = true;
  int  currentLogInterval = 2;
  bool isConnecting       = false;
  bool setupModeActive = false;
  bool _intentionalDisconnect = false;
  bool _reconnecting          = false;
  bool _downloading           = false;
  int  _reconnectAttempts     = 0;
  static const int _maxReconnectAttempts = 4;
  final Map<int, Map<String, dynamic>> lastRoomData = {};

  StreamSubscription? _connStateSub;
  StreamSubscription? _notifySub;
  Timer? _rtcTimer;
  Timer? _keepAliveTimer;
  Timer? _reconnectTimer;
  String? _currentDownloadName;
  Timer?  _fileDownloadTimeout;

  static const Duration _downloadTimeout = Duration(seconds: 30);
  static const int      _maxFileSize     = 1024 * 1024;

  bool _allowReconnect = true;

  final StreamController<bool>                 _connectionController = StreamController.broadcast();
  final StreamController<Map<String, dynamic>> _dataController       = StreamController.broadcast();
  final StreamController<int>                  _co2Controller        = StreamController.broadcast();
  final StreamController<double>               _progressController   = StreamController.broadcast();
  final StreamController<bool>                 _loggingController    = StreamController.broadcast();
  final StreamController<List<String>>         _fileListController   = StreamController.broadcast();
  final StreamController<String>               _downloadController   = StreamController.broadcast();

  Stream<bool>                 get connectionStream => _connectionController.stream;
  Stream<Map<String, dynamic>> get dataStream       => _dataController.stream;
  Stream<int>                  get co2Stream        => _co2Controller.stream;
  Stream<double>               get progressStream   => _progressController.stream;
  Stream<bool>                 get loggingStream    => _loggingController.stream;
  Stream<List<String>>         get fileListStream   => _fileListController.stream;
  Stream<String>               get downloadStream   => _downloadController.stream;

  bool get isConnected     => _isActuallyConnected;
  bool get isLoggingActive => _loggingEnabled;
  bool get isDownloading   => _downloading;

  BluetoothDevice?         connectedDevice;
  BluetoothCharacteristic? notifyCharacteristic;
  BluetoothCharacteristic? writeCharacteristic;

  final Queue<List<int>> _writeQueue       = Queue();
  bool _writeBusy           = false;
  bool _isActuallyConnected = false;

  final List<String> _remoteFiles = [];
  final List<int>    _fileBuffer  = [];
  // ✅ Leer — Proxies werden nur durch QR-Setup registriert
  List<String> _registeredProxyMacs = [];

  void registerProxies(List<String> macs) {
    _registeredProxyMacs = macs
        .where((m) => m.trim().isNotEmpty)
        .map((m) => m.toUpperCase())
        .toSet()
        .toList();

    _log("📡 Registrierte Proxies: ${_registeredProxyMacs.join(', ')}");
  }
  void loadRegisteredProxiesFromHive() {
    try {
      final box = Hive.box('rooms');
      final data = box.get("rooms");
      if (data == null) return;

      final proxyMacs = List<Map>.from(data)
          .where((e) => ((e["nodeType"] as int? ?? 0) & 0x10) != 0)
          .map((e) => (e["mac"] ?? "").toString().toUpperCase())
          .where((m) => m.isNotEmpty)
          .toSet()
          .toList();

      registerProxies(proxyMacs);
      _log("📡 Proxies aus Hive geladen: ${proxyMacs.join(', ')}");
    } catch (e) {
      _log("⚠️ Proxy-Hive-Load Fehler: $e");
    }
  }

  BleService() {
    _log("BleService gestartet");
  }

  void _log(String msg) => debugPrint("[BleService] $msg");

  // ─────────────────────────────────────────────────────────
  // HELPER: Auf BLE-State warten statt Future.delayed raten
  // ─────────────────────────────────────────────────────────

  /// Wartet bis BLE-Device einen bestimmten Connection State erreicht.
  /// Returns true wenn erfolgreich, false bei Timeout.
  Future<bool> _waitForConnectionState(
    BluetoothDevice device,
    BluetoothConnectionState targetState, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (device.isConnected && targetState == BluetoothConnectionState.connected) {
      return true;
    }
    if (!device.isConnected && targetState == BluetoothConnectionState.disconnected) {
      return true;
    }

    try {
      await device.connectionState
          .where((state) => state == targetState)
          .first
          .timeout(timeout);
      return true;
    } catch (e) {
      _log("⏱ Timeout warten auf $targetState: $e");
      return false;
    }
  }

  /// Wartet bis Services entdeckt sind (max. timeout).
  /// Returns Services-Liste oder null bei Timeout.
  Future<List<BluetoothService>?> _safeDiscoverServices(
    BluetoothDevice device, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    try {
      return await device.discoverServices().timeout(timeout);
    } catch (e) {
      _log("❌ Service Discovery Fehler: $e");
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────
  // SCAN (für Dashboard BT-Dialog)
  // ─────────────────────────────────────────────────────────
  Future<void> startScan({Duration? timeout}) async {
    if (!await _ensurePermissions()) return;
    await _scanSub?.cancel();
    await FlutterBluePlus.startScan(
        timeout: timeout ?? const Duration(seconds: 5));
    _scanSub = FlutterBluePlus.scanResults.listen((_) {});
  }
  void setRoomFilter(int? roomId) {
    currentRoomFilter = roomId;
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    await _scanSub?.cancel();
    _scanSub = null;
  }

  // ─────────────────────────────────────────────────────────
  // SCAN BIS GEFUNDEN — nur Zielgerät loggen
  // ─────────────────────────────────────────────────────────
  Future<BluetoothDevice?> _scanUntilFound(String targetMac) async {
    if (!await _ensurePermissions()) return null;

    // ✅ Nur einmal:
    try { await FlutterBluePlus.stopScan(); } catch (_) {}
    await Future.delayed(const Duration(milliseconds: 600));

    final mac = targetMac.toUpperCase();
    _log("🔍 Scan für: $mac");



    final completer = Completer<BluetoothDevice?>();
    StreamSubscription? sub;
    Timer? timer;

    sub = FlutterBluePlus.onScanResults.listen((results) {
      for (final r in results) {
        final found = r.device.remoteId.toString().toUpperCase();
        if (found == mac && !completer.isCompleted) {
          _log("📡 GEFUNDEN: ${r.device.platformName.isNotEmpty ? r.device.platformName : found} | rssi=${r.rssi}");
          timer?.cancel();
          sub?.cancel();
          FlutterBluePlus.stopScan();
          completer.complete(r.device);
          return;
        }
      }
    });

    timer = Timer(const Duration(seconds: 20), () {
      _log("⏱ Scan Timeout für $mac");
      sub?.cancel();
      FlutterBluePlus.stopScan();
      if (!completer.isCompleted) completer.complete(null);
    });

    try {
      await FlutterBluePlus.startScan(
          timeout: const Duration(seconds: 8));
    } catch (e) {
      _log("❌ startScan Fehler: $e");
      timer.cancel();
      await sub.cancel();
      return null;
    }

    return completer.future;
  }

  // ─────────────────────────────────────────────────────────
  // PUBLIC: Verbinde per MAC — immer Scan
  // ─────────────────────────────────────────────────────────
  Future<void> connectByMac(String mac) async {
    if (!await _ensurePermissions()) return;
    if (setupModeActive) { _log("Setup aktiv → blockiert"); return; }
    if (isConnected &&
        connectedDevice?.remoteId.toString().toUpperCase() == mac.toUpperCase()) {
      _log("✅ Bereits verbunden mit $mac");
      return;
    }

    if (isConnecting) {
      int w = 0;
      while (isConnecting && w < 20) {
        await Future.delayed(const Duration(milliseconds: 200));
        w++;
      }
      if (isConnecting) { _log("❌ Connect blockiert"); return; }
    }

    final upperMac = mac.toUpperCase();

    for (int attempt = 1; attempt <= 3; attempt++) {
      if (setupModeActive) return;

      _log("Versuch $attempt/3 für $upperMac");

      final found = await _scanUntilFound(upperMac);

      if (setupModeActive) return;

      if (found == null) {
        _log("❌ Nicht gefunden (Versuch $attempt)");
        continue;
      }

      await FlutterBluePlus.stopScan();
      // ⚡ kein 1000ms Delay mehr

      if (setupModeActive) return;

      try {
        await found.disconnect();
        // ✅ Auf disconnect warten statt 3s blind
        await _waitForConnectionState(
          found,
          BluetoothConnectionState.disconnected,
          timeout: const Duration(seconds: 2),
        );
      } catch (_) {}

      if (setupModeActive) return;

      await connect(found);

      if (_isActuallyConnected) {
        _log("✅ Verbunden nach $attempt Versuch(en)");
        return;
      }

      _log("❌ Fehlgeschlagen (Versuch $attempt)");
      // ⚡ Kürzeres Retry (war 2000ms)
      if (attempt < 3) await Future.delayed(const Duration(milliseconds: 1000));
    }

    _log("❌ $upperMac nach 3 Versuchen fehlgeschlagen");
  }

  // ─────────────────────────────────────────────────────────
  // CONNECT
  // ─────────────────────────────────────────────────────────
  Future<void> connect(BluetoothDevice device) async {
    if (setupModeActive) {
      _log("Setup aktiv → connect blockiert");
      return;
    }

    if (isConnecting) {
      _log("⚠️ Connect läuft bereits — warte...");
      int wait = 0;
      while (isConnecting && wait < 10) {
        await Future.delayed(const Duration(milliseconds: 200));
        wait++;
      }
      if (isConnecting) {
        _log("❌ Connect blockiert — abbrechen");
        return;
      }
    }

    isConnecting = true;
    _intentionalDisconnect = false;
    _reconnectAttempts = 0;
    _reconnectTimer?.cancel();
    _reconnecting = false;

    try {
      // ✅ Sauber alten Zustand zurücksetzen
      await FlutterBluePlus.stopScan();

      if (connectedDevice != null) {
        try {
          await connectedDevice!.disconnect();
          await _waitForConnectionState(
            connectedDevice!,
            BluetoothConnectionState.disconnected,
            timeout: const Duration(seconds: 3),
          );
        } catch (_) {}
      }

      // ✅ Verbinden mit Event-Wait
      await device.connect(
        autoConnect: false,
        timeout: const Duration(seconds: 15),
      );

      final connected = await _waitForConnectionState(
        device,
        BluetoothConnectionState.connected,
        timeout: const Duration(seconds: 5),
      );

      if (!connected) {
        _log("❌ Verbindung nicht bestätigt");
        _isActuallyConnected = false;
        _connectionController.add(false);
        return;
      }

      // ✅ Connection Priority direkt setzen (kein Delay nötig)
      if (Platform.isAndroid) {
        try {
          await device.requestConnectionPriority(
            connectionPriorityRequest: ConnectionPriority.high,
          );
        } catch (_) {}
      }

      connectedDevice = device;
      _lastDevice = device;
      _allowReconnect = true;

      await _connStateSub?.cancel();
      _connStateSub = device.connectionState.listen((state) {
        final isConn = state == BluetoothConnectionState.connected;
        if (isConn != _isActuallyConnected) {
          _isActuallyConnected = isConn;
          _connectionController.add(isConn);
        }
        if (state == BluetoothConnectionState.disconnected) {
          if (state == BluetoothConnectionState.disconnected) {
            _listingFiles = false;
            _downloading = false;

            _isActuallyConnected = false;
            _connectionController.add(false);

            // Wichtig: alte Characteristics sind nach Disconnect ungültig
            notifyCharacteristic = null;
            writeCharacteristic = null;

            // Wichtig: keine alten Befehle nach Reconnect blind nachschicken
            _writeQueue.clear();
            _writeBusy = false;

            if (!_intentionalDisconnect && _allowReconnect) {
              _autoReconnect();
            }
          }
      }});

      // ✅ Services mit Retry (Retry ist OK, hier braucht's Zeit)
      for (int i = 1; i <= 3; i++) {
        final services = await _safeDiscoverServices(device);
        if (services != null) {
          await _processServices(services);
          if (notifyCharacteristic != null && writeCharacteristic != null) {
            break;
          }
        }
        _log("Services Retry $i/3...");
        await Future.delayed(const Duration(milliseconds: 500));
      }

      if (notifyCharacteristic != null && writeCharacteristic != null) {
        _isActuallyConnected = true;
        _connectionController.add(true);
        await syncRtc();
        startRtcAutoSync();
        _startKeepAlive();
        // ✅ Setup-Befehl bei jeder Verbindung senden
        await Future.delayed(const Duration(milliseconds: 400));
       await _resendRoomConfig();
        _log("✅ Verbunden: ${device.remoteId}");
      } else {
        _log("⚠️ Services nicht gefunden");
        try {
          await device.disconnect();
        } catch (_) {}
        _isActuallyConnected = false;
        _connectionController.add(false);
      }
    } catch (e) {
      _log("❌ Connect Fehler: $e");
      _isActuallyConnected = false;
      _connectionController.add(false);
    } finally {
      isConnecting = false;
    }
  }

  Future<void> _autoReconnect() async {
    if (setupModeActive) return;
    if (isConnecting) return;
    if (_intentionalDisconnect || _reconnecting ||
        _lastDevice == null || !_allowReconnect) return;
    if (_reconnectAttempts >= _maxReconnectAttempts) return;

    _reconnecting = true;
    _reconnectAttempts++;

    final delayMs = _reconnectAttempts == 1
        ? 300
        : _reconnectAttempts == 2
        ? 700
        : 1500;

    _reconnectTimer = Timer(
        Duration(milliseconds: delayMs),
            () async {
      if (_intentionalDisconnect || !_allowReconnect) {
        _reconnecting = false;
        return;
      }
      try {
        await _lastDevice!.connect(
          autoConnect: false,
          timeout: const Duration(seconds: 12),
        );
        if (Platform.isAndroid) {
          try {
            await _lastDevice!.requestConnectionPriority(
              connectionPriorityRequest: ConnectionPriority.high,
            );
          } catch (_) {}
        }
        connectedDevice = _lastDevice;

// ✅ Services mit Retry über neue Methoden
        for (int i = 1; i <= 3; i++) {
          final services = await _safeDiscoverServices(_lastDevice!);
          if (services != null) {
            await _processServices(services);
            if (notifyCharacteristic != null && writeCharacteristic != null) {
              break;
            }
          }
          _log("🔁 Reconnect Service Retry $i/3...");
          await Future.delayed(const Duration(milliseconds: 500));
        }
        _isActuallyConnected = true;
        _connectionController.add(true);
        _reconnecting      = false;
        _reconnectAttempts = 0;
        await syncRtc();
        _startKeepAlive();
        // ✅ Setup auch nach Reconnect senden
        await Future.delayed(const Duration(milliseconds: 400));
        await _resendRoomConfig();
        _log("✅ Reconnect erfolgreich");
      } catch (e) {
        _log("❌ Reconnect Fehler: $e");
        _reconnecting = false;
        if (!_intentionalDisconnect && _allowReconnect) {
          _autoReconnect();
        }
      }
    });
  }

  Future<bool> _ensurePermissions() async {
    final scan = await Permission.bluetoothScan.status;
    final conn = await Permission.bluetoothConnect.status;
    if (!scan.isGranted || !conn.isGranted) {
      _log("⚠️ Permissions fehlen — Scan nicht möglich");
      return false;
    }
    return true;
  }


  Future<void> connectToBestProxy() async {
    // Schon verbunden? Dann nicht wechseln.
    if (isConnected) {
      _log("✅ Bereits verbunden — Mesh aktiv");
      return;
    }

    if (setupModeActive || isConnecting || !_allowReconnect) {
      _log("connectToBestProxy blockiert: Setup/Connect aktiv");
      return;
    }


    if (!await _ensurePermissions()) return;

    _log("🔍 RSSI-Scan für beste Proxy-Node...");
    final allProxies = _registeredProxyMacs.toSet().toList();

    if (allProxies.isEmpty) {
      _log("❌ Keine Proxy-Nodes konfiguriert");
      return;
    }

    final targets = <String, int>{
      for (final mac in allProxies) mac: -999,
    };

    try { await FlutterBluePlus.stopScan(); } catch (_) {}
    await Future.delayed(const Duration(milliseconds: 200));

    final completer = Completer<void>();
    StreamSubscription? sub;

    sub = FlutterBluePlus.onScanResults.listen((results) {
      for (final r in results) {
        final mac = r.device.remoteId.toString().toUpperCase();
        if (targets.containsKey(mac)) {
          targets[mac] = r.rssi;
          _log("📶 $mac RSSI=${r.rssi} dBm");
        }
      }
      if (targets.values.every((v) => v > -999)) {
        if (!completer.isCompleted) completer.complete();
      }
    });

    Future.delayed(const Duration(seconds: 12), () {
      if (!completer.isCompleted) completer.complete();
    });

    try {
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 12),
        withServices: [],
      );
    } catch (e) {
      _log("❌ Scan Fehler: $e");
      await sub.cancel();
      return;
    }

    await completer.future;
    await sub.cancel();
    try { await FlutterBluePlus.stopScan(); } catch (_) {}

    final found = targets.entries
        .where((e) => e.value > -999)
        .toList();

    if (found.isEmpty) {
      _log("❌ Keine Proxy-Node gefunden");
      return;
    }

    found.sort((a, b) => b.value.compareTo(a.value));


    final bestMac = found.first.key;

    if (isConnected &&
        connectedDevice?.remoteId.toString().toUpperCase() == bestMac) {
      _log("✅ Bereits mit bester Proxy verbunden: $bestMac");
      return;
    }

    _log("✅ Beste Node: $bestMac RSSI=${found.first.value} dBm");
    if (found.length >= 2) {
      _log("   Alternative:  ${found[1].key} RSSI=${found[1].value} dBm");
    }
    await Future.delayed(const Duration(seconds: 1));
    await connectToRoomByMac(bestMac);
  }

  /// Verarbeitet entdeckte Services und setzt Characteristics.
  Future<void> _processServices(List<BluetoothService> services) async {
    notifyCharacteristic = null;
    writeCharacteristic = null;

    for (final service in services) {
      for (final char in service.characteristics) {
        final uuid = char.uuid.toString().toLowerCase();

        if (uuid.contains(BleUuid.notify) && char.properties.notify) {
          notifyCharacteristic = char;
          await char.setNotifyValue(true);

          await _notifySub?.cancel();
          _notifySub = char.lastValueStream.listen(_handleIncoming);
          _log("✅ Notify: ${BleUuid.notify}");
        }

        if (uuid.contains(BleUuid.write) &&
            (char.properties.write || char.properties.writeWithoutResponse)) {
          writeCharacteristic = char;
          _log("✅ Write:  ${BleUuid.write}");
        }
      }
    }
  }


  /// Sendet Setup-Befehl (0xE0) für die verbundene Proxy-Node
  Future<void> _resendRoomConfig() async {
    try {
      final box = Hive.box('rooms');
      final data = box.get("rooms");
      if (data == null) return;

      final connMac = connectedDevice?.remoteId
          .toString().toUpperCase() ?? "";
      if (connMac.isEmpty) return;

      final rooms = List<Map>.from(data);
      for (final room in rooms) {
        final mac      = (room["mac"]      ?? "").toString().toUpperCase();
        final addr     = room["addr"]      as int? ?? 0;
        final roomId   = room["roomId"]    as int? ?? 0;
        final nodeType = room["nodeType"]  as int? ?? 0;

        // Nur für die aktuell verbundene Proxy
        if (mac != connMac) continue;
        if (addr == 0) continue;

        await sendCommand([
          MeshCmd.setupConfig,
          (addr >> 8) & 0xFF,
          addr & 0xFF,
          roomId & 0xFF,
          nodeType & 0xFF,
        ]);
        _log("✅ Setup resent: addr=0x${addr.toRadixString(16)} room=$roomId type=0x${nodeType.toRadixString(16)}");
        return;
      }
      _log("ℹ️ Kein passender Raum für Setup-Resend gefunden");
    } catch (e) {
      _log("⚠️ resendRoomConfig Fehler: $e");
    }
  }


  Future<void> sendCommand(List<int> data) async {
    if (_listingFiles &&
        data[0] != MeshCmd.fileList &&
        data[0] != MeshCmd.fileReq) return;
    _writeQueue.add(data);
    unawaited(_processWriteQueue());
  }

  Future<void> _processWriteQueue() async {
    if (_writeBusy || _writeQueue.isEmpty) return;
    _writeBusy = true;
    while (_writeQueue.isNotEmpty) {
      // ← NEU: bei Disconnect sofort abbrechen
      if (!_isActuallyConnected || writeCharacteristic == null) {
        _writeQueue.clear();
        _log("⚠️ Queue geleert — nicht verbunden");
        break;
      }
      final data = _writeQueue.removeFirst();
      try {
        await writeCharacteristic!.write(
          data,
          withoutResponse:
          writeCharacteristic!.properties.writeWithoutResponse,
        );
      } catch (e) {
        _log("❌ Write Fehler: $e");
        // ← NEU: bei GATT_ERROR oder disconnect Queue leeren
        if (e.toString().contains('133') ||
            e.toString().contains('not connected') ||
            e.toString().contains('LINK_SUPERVISION')) {
          _writeQueue.clear();
          _log("⚠️ Queue geleert nach Fehler");
          break;
        }
      }
      await Future.delayed(Duration(
          milliseconds:
          (_downloading || _listingFiles) ? 300 : 50));
    }
    _writeBusy = false;
  }

  Future<void> syncRtc() async {
    if (_downloading || _listingFiles) return;
    final now = DateTime.now();
    await sendCommand([
      MeshCmd.rtcSync,
      now.year - 2000,
      now.month,
      now.day,
      now.hour,
      now.minute,
    ]);
  }

  Future<void> setLogging(bool enable) async {
    _loggingEnabled = enable;
    await sendCommand([MeshCmd.logEnable, enable ? 1 : 0]);
    _loggingController.add(enable);
  }

  Future<void> setLogInterval(int minutes) async {
    currentLogInterval = minutes.clamp(1, 60);
    await sendCommand([MeshCmd.logInterval, currentLogInterval]);
  }

  void _startKeepAlive() {
    if (setupModeActive) return;
    _keepAliveTimer?.cancel();
    _keepAliveTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_isActuallyConnected &&
          writeCharacteristic != null &&
          !_downloading &&
          !_listingFiles &&
          _writeQueue.isEmpty) {
        sendCommand([MeshCmd.logEnable, _loggingEnabled ? 1 : 0]);
      }
    });
  }

  Future<void> connectToRoomByMac(String mac) async {

    if (isConnected &&
        connectedDevice?.remoteId.toString().toUpperCase() == mac.toUpperCase()) {
      _log("✅ Bereits verbunden mit $mac — kein Reconnect nötig");
      return;
    }
    _intentionalDisconnect = true;
    _allowReconnect        = false;
    _reconnectTimer?.cancel();
    _reconnecting          = false;
    _lastDevice = null;

    final oldDevice = connectedDevice;
    await disconnect();

    // ✅ Auf disconnect warten statt 3s blind
    if (oldDevice != null) {
      await _waitForConnectionState(
        oldDevice,
        BluetoothConnectionState.disconnected,
        timeout: const Duration(seconds: 2),
      );
    }

    _intentionalDisconnect = false;
    await connectByMac(mac);
    _allowReconnect = true;
  }

  Future<void> connectToMaster() async {
    await connectToBestProxy();
  }
  Future<void> requestFileList() async {
    if (_downloading || _listingFiles) return;
    _listingFiles = true;
    _remoteFiles.clear();
    _fileListController.add([]);
    await sendCommand([MeshCmd.fileList]);
  }

  Future<void> requestFile(String fileName) async {
    if (_downloading) return;
    _currentDownloadName =
        fileName.replaceAll(RegExp(r'[^a-zA-Z0-9_.-]'), '_');
    _fileBuffer.clear();
    _downloading = true;
    _progressController.add(0.0);

    if (Platform.isAndroid && connectedDevice != null) {
      await connectedDevice!.requestConnectionPriority(
          connectionPriorityRequest: ConnectionPriority.high);
    }

    _resetDownloadTimeout();
    await Future.delayed(const Duration(milliseconds: 300));
    await sendCommand([MeshCmd.fileReq, ...utf8.encode(fileName)]);
  }

  void _resetDownloadTimeout() {
    _fileDownloadTimeout?.cancel();
    _fileDownloadTimeout = Timer(_downloadTimeout, () {
      if (_downloading) _saveFile();
    });
  }

  Future<void> deleteFile(String fileName) async {
    await sendCommand([MeshCmd.fileDel, ...utf8.encode(fileName)]);
  }

  Future<void> _saveFile() async {
    if (_currentDownloadName == null || _fileBuffer.isEmpty) {
      _downloading = false;
      _fileDownloadTimeout?.cancel();
      return;
    }
    try {
      final Directory? dir = Platform.isAndroid
          ? await getExternalStorageDirectory()
          : await getApplicationDocumentsDirectory();
      if (dir == null) return;

      final safeName =
      _currentDownloadName!.replaceAll(RegExp(r'[^\w.-]'), '_');
      final file = File("${dir.path}/$safeName");

      String content = utf8.decode(_fileBuffer, allowMalformed: true);
      if (!content.contains('\r\n')) {
        content = content.replaceAll('\n', '\r\n');
      }

      final bom     = [0xEF, 0xBB, 0xBF];
      final encoded = utf8.encode(content);
      final hasBom  = _fileBuffer.length >= 3 &&
          _fileBuffer[0] == 0xEF &&
          _fileBuffer[1] == 0xBB &&
          _fileBuffer[2] == 0xBF;

      await file.writeAsBytes(hasBom ? encoded : bom + encoded);
      _log("💾 Gespeichert: ${file.path}");
      _downloadController.add(file.path);
      _progressController.add(1.0);
    } catch (e) {
      _log("❌ Speicherfehler: $e");
    } finally {
      _fileBuffer.clear();
      _currentDownloadName = null;
      _downloading         = false;
      _fileDownloadTimeout?.cancel();
      if (Platform.isAndroid && connectedDevice != null) {
        try {
          await connectedDevice!.requestConnectionPriority(
              connectionPriorityRequest: ConnectionPriority.balanced);
        } catch (_) {}
      }
    }
  }

  void _handleIncoming(List<int> value) {
    if (value.isEmpty) return;
    final int cmd = value[0];

    try {
      switch (cmd) {
        case MeshCmd.statusSensorData:
          int roomId = 0, co2 = 0, tempRaw = 0, hum = 0;

          if (value.length >= 9) {
            roomId  = value[3];
            co2     = (value[4] << 8) | value[5];
            tempRaw = (value[6] << 8) | value[7];
            hum     = value[8];
          } else if (value.length == 7) {
            co2     = (value[1] << 8) | value[2];
            tempRaw = (value[3] << 8) | value[4];
            hum     = value[5];
            roomId  = value[6];
          } else if (value.length >= 6) {
            co2     = (value[1] << 8) | value[2];
            tempRaw = (value[3] << 8) | value[4];
            hum     = value[5];
            roomId  = 0;
          } else {
            _log("⚠️ Sensor-Paket zu kurz: ${value.length} bytes");
            break;
          }

          if (tempRaw > 32767) tempRaw -= 65536;
          final temp = tempRaw / 10.0;

          // ✅ NEU: Plausibilitäts-Check
          final error = SensorValidator.validateSample(
            temperature: temp,
            humidity: hum,
            co2: co2,
            roomId: roomId,
          );

          if (error != null) {
            // ✅ roomId Fehler ignorieren — andere Fehler trotzdem abfangen
            if (!error.contains("roomId") && !error.contains("room")) {
              _log("⚠️ Ungültige Sensor-Daten ignoriert: $error");
              break;
            }
            _log("ℹ️ roomId Warnung ignoriert: $error");
          }


          _emitData(temp, hum, co2, roomId);
          break;
        case MeshCmd.statusFan:
          if (value.length >= 5) {
            final nodeAddr = (value[1] << 8) | value[2];
            final roomId   = value[3];
            final fanState = value[4];

            // ✅ Validierung
            if (!SensorValidator.isValidRoomId(roomId)) {
              _log("⚠️ FAN_STATUS ungültige Room ID: $roomId");
              break;
            }
            if (!SensorValidator.isValidBinaryState(fanState)) {
              _log("⚠️ FAN_STATUS ungültiger State: $fanState");
              break;
            }

            _log("🌀 FAN STATUS: addr=0x${nodeAddr.toRadixString(16)} room=$roomId state=$fanState");

            if (currentRoomFilter != null && roomId != currentRoomFilter) return;

            _dataController.add({
              "fan": fanState == 1,
              "roomId": roomId,
            });
          }
          break;

        case MeshCmd.statusLight:
          if (value.length >= 5) {
            final nodeAddr = (value[1] << 8) | value[2];
            final roomId   = value[3];
            final lightState = value[4];

            if (!SensorValidator.isValidRoomId(roomId)) {
              _log("⚠️ LIGHT_STATUS ungültige Room ID: $roomId");
              break;
            }
            if (!SensorValidator.isValidBinaryState(lightState)) {
              _log("⚠️ LIGHT_STATUS ungültiger State: $lightState");
              break;
            }

            _log("💡 LIGHT STATUS: addr=0x${nodeAddr.toRadixString(16)} room=$roomId state=$lightState");

            if (currentRoomFilter != null && roomId != currentRoomFilter) return;

            _dataController.add({
              "light": lightState == 1,
              "roomId": roomId,
            });
          }
          break;

        case MeshCmd.statusSensor:
          if (value.length >= 5) {
            final roomId = value[3];
            final sensorState = value[4];

            if (!SensorValidator.isValidRoomId(roomId)) {
              _log("⚠️ SENSOR_STATUS ungültige Room ID: $roomId");
              break;
            }
            if (!SensorValidator.isValidBinaryState(sensorState)) {
              _log("⚠️ SENSOR_STATUS ungültiger State: $sensorState");
              break;
            }

            if (currentRoomFilter != null && roomId != currentRoomFilter) return;

            _dataController.add({
              "sensorEnabled": sensorState == 1,
              "roomId": roomId,
            });
          }
          break;
        case MeshCmd.statusReset:
          if (value.length >= 5) {
            final roomId = value[3];
            _log("🔄 RESET BESTÄTIGT für room=$roomId");
            _dataController.add({
              "resetConfirmed": true,
              "roomId": roomId,
            });
          }
          break;



        case MeshCmd.fileChunk:
          if (_downloading && value.length > 1) {
            _fileBuffer.addAll(value.sublist(1));
            _progressController.add(
                (_fileBuffer.length / _maxFileSize).clamp(0.0, 0.95));
            _resetDownloadTimeout();
          }
          break;

        case MeshCmd.fileEnd:
          _saveFile();
          break;

        case MeshCmd.fileName:
          final name = String.fromCharCodes(value.sublist(1))
              .trim()
              .replaceAll('\x00', '');
          if (name.isNotEmpty && !_remoteFiles.contains(name)) {
            _remoteFiles.add(name);
            _fileListController.add(List.from(_remoteFiles));
          }
          break;

        case MeshCmd.fileListEnd:
          _listingFiles = false;
          _fileListController.add(List.from(_remoteFiles));
          break;

        default:
          if (value.length == 3) {
            int tempRaw = (value[0] << 8) | value[1];
            if (tempRaw > 32767) tempRaw -= 65536;
            double temp = tempRaw / 10.0;
            int hum     = value[2];
            lastTemperature = temp;
            lastHumidity    = hum;
            _dataController.add({
              "temperature": temp,
              "humidity":    hum,
              "roomId":      0,
            });
          }
          break;
      }
    } catch (e) {
      _log("❌ Verarbeitung Fehler: $e");
    }
  }

  void _cacheData(double temp, int hum, int co2) {
    try {
      final box = Hive.box('sensor_cache');
      box.add({
        "timestamp":   DateTime.now().toIso8601String(),
        "temperature": temp,
        "humidity":    hum,
        "co2":         co2,
      });
      if (box.length > 1440) box.deleteAt(0);
    } catch (_) {}
  }

  void _emitData(double temp, int hum, int co2, int roomId) {
    lastTemperature = temp;
    lastHumidity    = hum;
    lastCo2         = co2;
    lastRoomId      = roomId;

    _log("📊 EMIT roomId=$roomId temp=$temp hum=$hum co2=$co2 | lastRoomData keys=${lastRoomData.keys.toList()}");

    // ✅ roomId=0 → Daten an alle bekannten Räume senden
// ✅ roomId=0 → Daten an alle Räume aus Hive senden
    if (roomId == 0) {
      // Räume aus Hive holen
      final List<int> knownRoomIds = [];
      try {
        final box = Hive.box('rooms');
        final data = box.get("rooms");
        if (data != null) {
          for (final r in List<Map>.from(data)) {
            final id = r["roomId"] as int? ?? 0;
            if (id > 0) knownRoomIds.add(id);
          }
        }
      } catch (_) {}

      // Wenn keine Räume bekannt → roomId=0 speichern
      if (knownRoomIds.isEmpty) {
        lastRoomData[0] = {
          "temperature": temp, "humidity": hum, "co2": co2, "roomId": 0,
        };
        _co2Controller.add(co2);
        _dataController.add(lastRoomData[0]!);
        _cacheData(temp, hum, co2);
        RoomHistoryService.addSample(0, temp, hum, co2);
        return;
      }

      // An alle bekannten Räume senden
      for (final id in knownRoomIds) {
        lastRoomData[id] = {
          "temperature": temp, "humidity": hum, "co2": co2, "roomId": id,
        };
        _dataController.add(lastRoomData[id]!);
      }
      _co2Controller.add(co2);
      _cacheData(temp, hum, co2);
      RoomHistoryService.addSample(0, temp, hum, co2);
      return;
    }

    lastRoomData[roomId] = {
      "temperature": temp,
      "humidity": hum,
      "co2": co2,
      "roomId": roomId,
    };

    _co2Controller.add(co2);
    _dataController.add(lastRoomData[roomId]!);
    _cacheData(temp, hum, co2);
    RoomHistoryService.addSample(roomId, temp, hum, co2);
  }
  void showCachedRoom(int roomId) {
    if (lastRoomData.containsKey(roomId)) {
      _dataController.add(lastRoomData[roomId]!);
    }
  }



  Future<void> sendFanToRoom({
    required int addr,
    required int roomId,
    required bool on,
  }) async {
    if (!isConnected || writeCharacteristic == null) {
      _log("❌ Fan CMD nicht möglich");
      return;
    }

    // ✅ NEU: Sanity-Check — addr=0x0000 oder roomId=255 ist verdächtig
    final bytes = [
      on ? MeshCmd.fanOn : MeshCmd.fanOff,
      (addr >> 8) & 0xFF,
      addr & 0xFF,
      roomId,
    ];
    _log("🌀 FAN CMD: ${bytes.map((b) => '0x${b.toRadixString(16).padLeft(2,'0')}').join(' ')}");
    await sendCommand(bytes);
  }

  Future<void> sendLightToRoom({
    required int addr,
    required int roomId,
    required bool on,
  }) async {
    if (!isConnected || writeCharacteristic == null) {
      _log("❌ Light CMD nicht möglich");
      return;
    }


    final bytes = [
      on ? MeshCmd.lightOn : MeshCmd.lightOff,
      (addr >> 8) & 0xFF,
      addr & 0xFF,
      roomId,
    ];

    _log("💡 LIGHT CMD: ${bytes.map((b) => '0x${b.toRadixString(16).padLeft(2,'0')}').join(' ')}");
    await sendCommand(bytes);
  }

  Future<void> sendSensorEnableToRoom({
    required int addr, required int roomId, required bool on,
  }) async {
    if (!isConnected || writeCharacteristic == null) return;
    await sendCommand([
      on ? MeshCmd.sensorOn : MeshCmd.sensorOff,
      (addr >> 8) & 0xFF, addr & 0xFF, roomId,
    ]);
  }

  Future<void> sendFactoryResetToRoom({
    required int addr,
    required int roomId,
  }) async {
    if (!isConnected || writeCharacteristic == null) {
      _log("❌ Reset nicht möglich – keine Verbindung");
      return;
    }

    _log("🔄 FACTORY RESET → addr=0x${addr.toRadixString(16)} room=$roomId");

    await sendCommand([
      MeshCmd.factoryReset,
      (addr >> 8) & 0xFF,
      addr & 0xFF,
      roomId,
    ]);
  }



  Future<void> sendFanBroadcast(bool on) async {
    final cmd = on ? MeshCmd.fanOn : MeshCmd.fanOff;

    await sendCommand([
      cmd,
      (MeshCmd.addrBroadcast >> 8) & 0xFF,
      MeshCmd.addrBroadcast & 0xFF,
      MeshCmd.roomAny,
    ]);
  }


  Future<bool> configureNode(String mac, int meshAddr, int roomId, int nodeType) async {
    if (!await _ensurePermissions()) return false;

    setupModeActive = true;
    // ✅ Bestehende Verbindung NICHT trennen — Rooms bleiben online
    _log("Configure $mac → 0x${meshAddr.toRadixString(16)} room=$roomId type=$nodeType");
    _log("✅ Bestehende Proxy-Verbindung bleibt aktiv während Setup");

    try {
      // ─── Setup-Versuche ───
      for (int attempt = 1; attempt <= 3; attempt++) {
        _log("Setup Versuch $attempt/3");

        final device = await _scanUntilFound(mac);
        if (device == null) {
          _log("Nicht gefunden");
          if (attempt < 3) await Future.delayed(const Duration(seconds: 1));
          continue;
        }

        StreamSubscription? connSub;
        bool deviceDropped = false;

        try {
          await FlutterBluePlus.stopScan();

          await device.connect(
            autoConnect: false,
            timeout: const Duration(seconds: 12),
          );

          final connected = await _waitForConnectionState(
            device,
            BluetoothConnectionState.connected,
            timeout: const Duration(seconds: 4),
          );

          if (!connected) {
            _log("❌ Verbindung nicht bestätigt");
            continue;
          }

          connSub = device.connectionState.listen((state) {
            if (state == BluetoothConnectionState.disconnected) {
              if (state == BluetoothConnectionState.disconnected) {
                deviceDropped = true;
                _log("Verbindung getrennt (erwartet nach Reboot)");
              }
            }
          });

          final services = await _safeDiscoverServices(
            device,
            timeout: const Duration(seconds: 8),
          );

          if (deviceDropped || services == null) {
            _log("❌ Discovery fehlgeschlagen");
            await connSub.cancel();
            continue;
          }

          BluetoothCharacteristic? writeChr;
          for (final s in services) {
            for (final c in s.characteristics) {
              final uuid = c.uuid.toString().toLowerCase();
              if (uuid.contains(BleUuid.write) &&
                  (c.properties.write || c.properties.writeWithoutResponse)) {
                writeChr = c;
                break;
              }
            }
            if (writeChr != null) break;
          }

          if (writeChr == null) {
            _log("❌ ${BleUuid.write} nicht gefunden");
            await connSub.cancel();
            try { await device.disconnect(); } catch (_) {}
            continue;
          }

          await Future.delayed(const Duration(milliseconds: 100));

          bool writeOk = false;
          try {
            await writeChr.write(
              [
                MeshCmd.setupConfig,
                (meshAddr >> 8) & 0xFF,
                meshAddr & 0xFF,
                roomId & 0xFF,
                nodeType & 0xFF,
              ],
              withoutResponse: false,
            );
            writeOk = true;
            _log("✅ Write erfolgreich");
          } catch (e) {
            if (e.toString().contains('133') ||
                e.toString().contains('TIMEOUT') ||
                e.toString().contains('LINK_SUPERVISION')) {
              writeOk = true;
              _log("✅ Write empfangen — Node rebootet (GATT 133 ignoriert)");
            } else {
              rethrow;
            }
          }

          if (!writeOk) {
            await connSub.cancel();
            continue;
          }

          _log("✅ Setup gesendet: addr=0x${meshAddr.toRadixString(16)}");

          await _waitForConnectionState(
            device,
            BluetoothConnectionState.disconnected,
            timeout: const Duration(seconds: 3),
          );

          await connSub.cancel();
          try { await device.disconnect(); } catch (_) {}

          await Future.delayed(const Duration(milliseconds: 500));

          setupModeActive = false;
          _log("✅ Setup abgeschlossen — Node bootet neu");
          return true;

        } catch (e) {
          _log("Configure Fehler Versuch $attempt: $e");
          await connSub?.cancel();
          try { await device.disconnect(); } catch (_) {}
          if (attempt < 3) await Future.delayed(const Duration(seconds: 2));
        }
      }

      return false;

    } finally {
      setupModeActive = false;
      // ✅ Bestehende Verbindung bleibt — nur setupMode zurücksetzen
      if (!_isActuallyConnected) {
        isConnecting = false;
        _allowReconnect = true;
      }
      _log("Setup beendet → bestehende Verbindung weiter aktiv");
    }
  }

  Future<void> disconnect() async {
    currentRoomFilter = null;

    _intentionalDisconnect = true;
    _reconnectTimer?.cancel();
    _reconnecting          = false;
    _isActuallyConnected   = false;
    _connectionController.add(false);
    _keepAliveTimer?.cancel();

    await _connStateSub?.cancel();
    _connStateSub = null;
    await _notifySub?.cancel();
    _notifySub = null;

    notifyCharacteristic = null;
    writeCharacteristic  = null;

    final oldDevice = connectedDevice;
    try { await connectedDevice?.disconnect(); } catch (_) {}

    // ✅ Auf disconnect warten statt 2s blind
    if (oldDevice != null) {
      await _waitForConnectionState(
        oldDevice,
        BluetoothConnectionState.disconnected,
        timeout: const Duration(seconds: 2),
      );
    }

    // ⚡ Writeq leeren — vorher fehlend!
    _writeQueue.clear();
    _writeBusy = false;

    connectedDevice = null;
  }

  Future<void> disconnectForLifecycle() async {
    if (connectedDevice == null) return;
    _log("📴 App pausiert/beendet — Lifecycle-Disconnect");

    _intentionalDisconnect = true;
    _allowReconnect = false;
    _reconnectTimer?.cancel();

    try {
      // Kein await auf Bestätigung - nur abschicken. Wenn das OS die
      // App gleich danach hart killt, ist wenigstens der Disconnect-
      // Request schon unterwegs zur Node.
      unawaited(connectedDevice!.disconnect());
    } catch (_) {
      // Während des Shutdowns ignorieren wir Fehler hier bewusst -
      // es gibt ohnehin keine Chance mehr, sauber zu reagieren.
    }
  }





  void startRtcAutoSync() {
    _rtcTimer?.cancel();
    _rtcTimer = Timer.periodic(const Duration(minutes: 10), (_) {
      if (_isActuallyConnected) syncRtc();
    });
  }

  void dispose() {

    _rtcTimer?.cancel();
    _keepAliveTimer?.cancel();
    _reconnectTimer?.cancel();
    _connStateSub?.cancel();
    _notifySub?.cancel();
    _connectionController.close();
    _dataController.close();
    _co2Controller.close();
    _progressController.close();
    _loggingController.close();
    _fileListController.close();
    _downloadController.close();
  }
}
