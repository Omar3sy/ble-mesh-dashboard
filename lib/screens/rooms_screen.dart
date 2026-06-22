import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:hive/hive.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../l10n/generated/app_localizations.dart';
import '../services/ble_service.dart';
import '../services/language_service.dart';
import '../services/room_history_service.dart';
import '../services/report_service.dart';
import '../widgets/sparkline.dart';
import 'room_detail_screen.dart';
import 'room_compare_screen.dart';
import 'room_model.dart';

// ═══════════════════════════════════════════════════════
// RESULT-KLASSE FÜR NODE-SETUP DIALOG
// ═══════════════════════════════════════════════════════
class _NodeSetupResult {
  final String name;
  final int nodeType;
  const _NodeSetupResult({required this.name, required this.nodeType});
}

class RoomsScreen extends StatefulWidget {
  final BleService bleService;
  const RoomsScreen({super.key, required this.bleService});

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  StreamSubscription? _connSub;
  StreamSubscription? _dataSub;
  StreamSubscription? _btStateSub;
  Timer? _refreshTimer;
  bool _isBusy = false;
  bool _btDialogShown = false;
  List<Room> rooms = [];
  Map<int, Map<String, dynamic>> allRooms = {};

  // Stoßlüftungs-Timer pro Raum (roomId → Timer)
  final Map<int, Timer?> _ventTimers = {};
  final Map<int, int> _ventSecondsLeft = {};

  @override
  void initState() {
    super.initState();
    loadRooms();
    // ✅ Bestehende Daten sofort laden
    if (widget.bleService.lastRoomData.isNotEmpty) {
      allRooms.addAll(widget.bleService.lastRoomData);
    }

    _btStateSub = FlutterBluePlus.adapterState.listen((state) {
      if (!mounted) return;
      if (state != BluetoothAdapterState.on && !_btDialogShown) {
        _btDialogShown = true;
        _showBluetoothDialog();
      } else {
        _btDialogShown = false;
      }
    });

    widget.bleService.setRoomFilter(null);

    _connSub = widget.bleService.connectionStream.listen((_) {
      if (mounted) setState(() {});
    });

    _dataSub = widget.bleService.dataStream.listen((data) {
      final int roomId = (data["roomId"] as num?)?.toInt() ?? 0;
      debugPrint("[RoomsScreen] 📦 Data roomId=$roomId temp=${data['temperature']} | rooms=${rooms.map((r) => 'id=${r.roomId}').toList()} | allRooms keys=${allRooms.keys.toList()}");

      if (!mounted) return;
      debugPrint("[RoomsScreen] 📦 Data roomId=$roomId data=$data");
      setState(() {
        final old = allRooms[roomId] ?? <String, dynamic>{};
        allRooms[roomId] = {
          ...old,
          ...data,
          "roomId": roomId,
          "lastSeen": DateTime.now(),
        };
      });
    });

    _refreshTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) setState(() {});
    });
  }

  void _updateProxyList() {
    final proxyMacs = rooms
        .where((r) => r.isProxy && r.mac.isNotEmpty)
        .map((r) => r.mac)
        .toList();
    widget.bleService.registerProxies(proxyMacs);
  }

  @override
  void dispose() {
    _connSub?.cancel();
    _dataSub?.cancel();
    _btStateSub?.cancel();
    _refreshTimer?.cancel();
    for (final t in _ventTimers.values) t?.cancel();
    super.dispose();
  }

  void _showBluetoothDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(AppLocalizations.of(context)!.bluetoothRequired,
            style: TextStyle(color: isDark ? Colors.white : Colors.black)),
        content: Text(
          AppLocalizations.of(context)!.activateBluetooth,
          style: TextStyle(color: isDark ? const Color(0xFF888888) : Colors.black54),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _btDialogShown = false;
            },
            child: const Text("OK", style: TextStyle(color: Color(0xFF00BCD4))),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // LADEN / SPEICHERN — leer beim ersten Start
  // ═══════════════════════════════════════════════════════
  void loadRooms() {
    try {
      final box = Hive.box('rooms');
      final data = box.get("rooms");

      if (data != null && data is List && data.isNotEmpty) {
        rooms = List<Map>.from(data)
            .map((e) => Room.fromMap(Map<String, dynamic>.from(e)))
            .toList();
        _log("✅ ${rooms.length} Räume geladen");
      } else {
        // Wirklich erster Start — noch nie gespeichert
        rooms = [];
        _log("ℹ️ Erster Start — keine Räume");
        // ✅ KEIN saveRooms() hier — nichts überschreiben!
      }
    } catch (e) {
      _log("❌ loadRooms Fehler: $e");
      rooms = [];
    }

    _updateProxyList();
    if (mounted) setState(() {});
  }

  void _log(String msg) => debugPrint("[RoomsScreen] $msg");

  void saveRooms({bool allowEmpty = false}) {
    if (rooms.isEmpty && !allowEmpty) {
      _log("⚠️ saveRooms übersprungen — keine Räume");
      _updateProxyList();
      return;
    }

    Hive.box('rooms').put("rooms", rooms.map((r) => r.toMap()).toList());
    _updateProxyList();
    _log("💾 ${rooms.length} Räume gespeichert");
  }

  // ═══════════════════════════════════════════════════════
  // HILFSFUNKTIONEN
  // ═══════════════════════════════════════════════════════
  String _connectedMac() =>
      widget.bleService.connectedDevice?.remoteId.toString().toUpperCase() ?? '';

  String _connectedName() =>
      widget.bleService.connectedDevice?.platformName ?? '';

  bool _isRoomConnected(Room room) {
    if (!widget.bleService.isConnected) return false;

    // Direkt verbundene Proxy-Node
    if (room.isProxy && room.mac.isNotEmpty) {
      if (_connectedMac() == room.mac.toUpperCase()) return true;
    }

    // Raum hat kürzlich Daten empfangen (max. 90s)
    final lastSeen = allRooms[room.roomId]?["lastSeen"];
    if (lastSeen is DateTime) {
      return DateTime.now().difference(lastSeen).inSeconds < 90;
    }

    // Keine aktuellen Daten — aber Mesh-Verbindung besteht
    return widget.bleService.isConnected;
  }

  IconData _roomIcon(String name) {
    final n = name.toLowerCase();
    if (n.contains("wohnzimmer")) return Icons.weekend_rounded;
    if (n.contains("küche")) return Icons.kitchen_rounded;
    if (n.contains("schlafzimmer")) return Icons.bed_rounded;
    if (n.contains("bad") || n.contains("badezimmer")) return Icons.bathtub_rounded;
    if (n.contains("flur")) return Icons.door_front_door_rounded;
    if (n.contains("büro") || n.contains("arbeit")) return Icons.computer_rounded;
    if (n.contains("keller")) return Icons.foundation_rounded;
    if (n.contains("garten")) return Icons.grass_rounded;
    return Icons.meeting_room_rounded;
  }

  Color _co2Color(int co2) {
    if (co2 >= 1200) return Colors.red;
    if (co2 >= 800) return Colors.orange;
    return const Color(0xFF4CAF50);
  }

  bool _hasWarning(Room room) {
    final co2 = (allRooms[room.roomId]?["co2"] as num?)?.toInt() ?? 0;
    return co2 >= 1200;
  }

  // ═══════════════════════════════════════════════════════
  // NAVIGATION ZUM RAUM-DETAIL
  // ═══════════════════════════════════════════════════════
  Future<void> _openRoom(Room room) async {
    if (_isBusy) return;
    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
      _snack(AppLocalizations.of(context)!.bluetoothOff);
      return;
    }
    if (!widget.bleService.isConnected) {
      setState(() => _isBusy = true);
      try {
        await widget.bleService.connectToBestProxy();
      } catch (_) {
        _snack(AppLocalizations.of(context)!.noProxyFound);
      } finally {
        if (mounted) setState(() => _isBusy = false);
      }
      if (!widget.bleService.isConnected) {
        _snack(AppLocalizations.of(context)!.pleaseConnectFirst);
        return;
      }
    }
    widget.bleService.setRoomFilter(room.roomId);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RoomDetailScreen(
          bleService: widget.bleService,
          roomName: room.name,
          bleName: room.isProxy ? "PROXY / MESH" : "MESH",
          isMaster: room.isMaster,
          roomId: room.roomId,
          addr: room.addr,
          nodeType: room.nodeType,
        ),
      ),
    ).then((_) => widget.bleService.setRoomFilter(null));
  }

  // ═══════════════════════════════════════════════════════
  // LÜFTER / LICHT SCHALTEN
  // ═══════════════════════════════════════════════════════
  Future<void> _toggleFan(Room room) async {
    if (!widget.bleService.isConnected) {
      _snack(AppLocalizations.of(context)!.notConnected);
      return;
    }

    final currentlyOn = allRooms[room.roomId]?["fan"] == true;
    final targetState = !currentlyOn;

    debugPrint("[RoomsScreen] SEND FAN room=${room.name} "
        "addr=0x${room.addr.toRadixString(16).padLeft(4, '0')} "
        "roomId=${room.roomId} target=$targetState");

    // UI sofort ändern, damit der nächste Klick korrekt AUS senden kann
    setState(() {
      allRooms[room.roomId] ??= {};
      allRooms[room.roomId]!["fan"] = targetState;
    });

    try {
      await widget.bleService.sendFanToRoom(
        addr: room.addr,
        roomId: room.roomId,
        on: targetState,
      );
    } catch (e) {
      // Bei Fehler UI zurücksetzen
      if (mounted) {
        setState(() {
          allRooms[room.roomId] ??= {};
          allRooms[room.roomId]!["fan"] = currentlyOn;
        });
        _snack(AppLocalizations.of(context)!.fanToggleFailed);
      }
    }
  }

  Future<void> _toggleLight(Room room) async {
    if (!widget.bleService.isConnected) {
      _snack(AppLocalizations.of(context)!.notConnected);
      return;
    }

    final currentlyOn = allRooms[room.roomId]?["light"] == true;
    final targetState = !currentlyOn;

    debugPrint("[RoomsScreen] SEND LIGHT room=${room.name} "
        "addr=0x${room.addr.toRadixString(16).padLeft(4, '0')} "
        "roomId=${room.roomId} target=$targetState");

    // UI sofort ändern, damit der nächste Klick korrekt AUS senden kann
    setState(() {
      allRooms[room.roomId] ??= {};
      allRooms[room.roomId]!["light"] = targetState;
    });

    try {
      await widget.bleService.sendLightToRoom(
        addr: room.addr,
        roomId: room.roomId,
        on: targetState,
      );
    } catch (e) {
      // Bei Fehler UI zurücksetzen
      if (mounted) {
        setState(() {
          allRooms[room.roomId] ??= {};
          allRooms[room.roomId]!["light"] = currentlyOn;
        });
        _snack(AppLocalizations.of(context)!.lightToggleFailed);
      }
    }
  }

  // ═══════════════════════════════════════════════════════
  // STOßLÜFTUNG — Toggle (gleicher Button ein/aus)
  // ═══════════════════════════════════════════════════════
  // Welche Minuten läuft gerade für diesen Raum?
  int _activeVentMinutes(int roomId) {
    final s = _ventSecondsLeft[roomId] ?? 0;
    if (s <= 0) return 0;
    if (s > 20 * 60) return 30;    // > 1200s → 30min gestartet
    if (s > 10 * 60) return 20;    // > 600s  → 20min gestartet
    return 10;                      // ≤ 600s  → 10min gestartet
  }
  void _toggleVentilation(Room room, int minutes) {
    final roomId = room.roomId;
    final currentActive = _activeVentMinutes(roomId);

    // ✅ Gleicher Button nochmal → STOPPEN
    if (_ventTimers[roomId] != null && (minutes == 0 || currentActive == minutes)) {
      _ventTimers[roomId]?.cancel();
      _ventTimers[roomId] = null;
      _ventSecondsLeft[roomId] = 0;
      widget.bleService.sendFanToRoom(addr: room.addr, roomId: roomId, on: false);
      setState(() {
        allRooms[roomId] ??= {};
        allRooms[roomId]!["fan"] = false;
      });
      _snack(AppLocalizations.of(context)!.ventilationStopped);
      return;
    }

    // Anderen laufenden Timer stoppen bevor neuer startet
    if (_ventTimers[roomId] != null) {
      _ventTimers[roomId]?.cancel();
      _ventTimers[roomId] = null;
    }

    // Timer starten
    final totalSeconds = minutes * 60;
    setState(() {
      _ventSecondsLeft[roomId] = totalSeconds;
      allRooms[roomId] ??= {};
      allRooms[roomId]!["fan"] = true;
    });
    widget.bleService.sendFanToRoom(addr: room.addr, roomId: roomId, on: true);

    _ventTimers[roomId] = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) { t.cancel(); return; }
      setState(() {
        _ventSecondsLeft[roomId] = (_ventSecondsLeft[roomId] ?? 1) - 1;
        if (_ventSecondsLeft[roomId]! <= 0) {
          t.cancel();
          _ventTimers[roomId] = null;
          _ventSecondsLeft[roomId] = 0;
          allRooms[roomId]!["fan"] = false;
          widget.bleService.sendFanToRoom(addr: room.addr, roomId: roomId, on: false);
          _snack(AppLocalizations.of(context)!.ventilationFinished(room.name));
        }
      });
    });
    _snack(AppLocalizations.of(context)!.ventilationStarted(minutes));
  }

  String _ventCountdown(int roomId) {
    final s = _ventSecondsLeft[roomId] ?? 0;
    if (s <= 0) return "";
    final m = s ~/ 60;
    final sec = s % 60;
    return "${m}:${sec.toString().padLeft(2, '0')}";
  }

  // Stoßlüftungs-Sheet wird nicht mehr benötigt — alles inline auf der Karte


  // ═══════════════════════════════════════════════════════
  // NODE SETUP DIALOG (Proxy UND normale Nodes)
  // ═══════════════════════════════════════════════════════



  Future<_NodeSetupResult?> _showNodeSetupDialog(String mac, bool isProxy, int qrCap) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nameCtrl = TextEditingController();
// ✅ Proxy-Nodes haben immer Sensor (empfangen Mesh-Daten)
    bool hasSensor = (qrCap & Room.typeSensor) != 0 || isProxy;
    bool hasFan    = (qrCap & Room.typeFan)    != 0;
    bool hasLight  = (qrCap & Room.typeLight)  != 0;

    return await showDialog<_NodeSetupResult>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {

// ✅ nodeType immer neu berechnen wenn State sich ändert
          int nodeType = hasSensor ? Room.typeSensor : 0;
          if (isProxy)   nodeType |= Room.typeProxy;
          if (hasFan)    nodeType |= Room.typeFan;
          if (hasLight)  nodeType |= Room.typeLight;


          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00BCD4).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isProxy ? Icons.bluetooth_rounded : Icons.sensors_rounded,
                    color: const Color(0xFF00BCD4),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isProxy
                            ? AppLocalizations.of(context)!.setupNode
                            : AppLocalizations.of(context)!.newRoom,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        mac,
                        style: const TextStyle(
                          color: Color(0xFF00BCD4),
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Name
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    style: TextStyle(color: isDark ? Colors.white : Colors.black),
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context)!.roomName,
                      hintText: AppLocalizations.of(context)!.roomNameHint,
                      hintStyle: TextStyle(
                          color: (isDark ? Colors.white : Colors.black).withOpacity(0.3)),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF252525) : Colors.grey[100],
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  Text(AppLocalizations.of(context)!.equipment,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      )),
                  const SizedBox(height: 10),

                  // Sensor Toggle
                  _capabilityTile(
                    isDark: isDark,
                    icon: Icons.thermostat_rounded,
                    title: AppLocalizations.of(context)!.sensor,
                    subtitle: AppLocalizations.of(context)!.sensorDescription,
                    color: const Color(0xFF00BCD4),
                    value: hasSensor,
                    onChanged: (v) => setLocal(() => hasSensor = v),
                  ),
                  const SizedBox(height: 8),

                  // Lüfter Toggle
                  _capabilityTile(
                    isDark: isDark,
                    icon: Icons.air_rounded,
                    title: AppLocalizations.of(context)!.fan,
                    subtitle: "GPIO PA4 → Relais",
                    color: const Color(0xFF4CAF50),
                    value: hasFan,
                    onChanged: (v) => setLocal(() => hasFan = v),
                  ),
                  const SizedBox(height: 8),

                  // Licht Toggle
                  _capabilityTile(
                    isDark: isDark,
                    icon: Icons.lightbulb_rounded,
                    title: AppLocalizations.of(context)!.light,
                    subtitle: "GPIO PA5 → Relais",
                    color: const Color(0xFFFFC107),
                    value: hasLight,
                    onChanged: (v) => setLocal(() => hasLight = v),
                  ),
                  const SizedBox(height: 16),

                  // Zusammenfassung
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withOpacity(0.05)
                          : Colors.black.withOpacity(0.04),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(AppLocalizations.of(context)!.nodeTypeLabel,
                            style: TextStyle(
                              color: (isDark ? Colors.white : Colors.black).withOpacity(0.5),
                              fontSize: 11,
                            )),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (isProxy) _typeBadge("Proxy", const Color(0xFF00BCD4)),
                            if (hasSensor) _typeBadge(AppLocalizations.of(context)!.sensor, const Color(0xFF00BCD4)),
                            if (hasFan) _typeBadge(AppLocalizations.of(context)!.fan, const Color(0xFF4CAF50)),
                            if (hasLight) _typeBadge(AppLocalizations.of(context)!.light, const Color(0xFFFFC107)),
                            if (!isProxy && !hasSensor && !hasFan && !hasLight)
                              _typeBadge(AppLocalizations.of(context)!.meshOnly, Colors.grey),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(AppLocalizations.of(context)!.cancel,
                    style: TextStyle(
                      color: (isDark ? Colors.white : Colors.black).withOpacity(0.4),
                    )),
              ),
              ElevatedButton(
                onPressed: () {
                  if (nameCtrl.text.trim().isEmpty) return;
                  Navigator.pop(
                    ctx,
                    _NodeSetupResult(
                      name: nameCtrl.text.trim(),
                      nodeType: nodeType,
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00BCD4),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: Text(AppLocalizations.of(context)!.setup,
                    style: const TextStyle(
                        color: Colors.black, fontWeight: FontWeight.w600)),
              ),
            ],
          );
        },
      ),
    );
  }

  // Helper Widgets
  Widget _capabilityTile({
    required bool isDark,
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: value
              ? color.withOpacity(0.1)
              : (isDark
              ? Colors.white.withOpacity(0.04)
              : Colors.black.withOpacity(0.03)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: value
                ? color.withOpacity(0.4)
                : (isDark ? Colors.white12 : Colors.black12),
            width: value ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: value
                    ? color.withOpacity(0.15)
                    : (isDark
                    ? Colors.white.withOpacity(0.05)
                    : Colors.black.withOpacity(0.05)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: value ? color : Colors.grey, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      )),
                  Text(subtitle,
                      style: TextStyle(
                        color: (isDark ? Colors.white : Colors.black).withOpacity(0.45),
                        fontSize: 11,
                      )),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeColor: color,
            ),
          ],
        ),
      ),
    );
  }

  Widget _typeBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(label,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          )),
    );
  }
  Map<String, String> _parseMeshQr(String raw) {
    final cleaned = raw.trim().replaceAll('\n', '').replaceAll('\r', '');
    final Map<String, String> data = {};
    for (final part in cleaned.split('|')) {
      final idx = part.indexOf('=');
      if (idx <= 0) continue;
      final key = part.substring(0, idx).trim().toUpperCase();
      final value = part.substring(idx + 1).trim();
      data[key] = value;
    }
    return data;
  }

  String _normalizeMac(String raw) {
    var mac = raw.trim().toUpperCase().replaceAll('-', ':');
    final compact = mac.replaceAll(':', '');
    if (compact.length == 12 && RegExp(r'^[0-9A-F]{12}$').hasMatch(compact)) {
      mac = [
        compact.substring(0, 2),
        compact.substring(2, 4),
        compact.substring(4, 6),
        compact.substring(6, 8),
        compact.substring(8, 10),
        compact.substring(10, 12),
      ].join(':');
    }
    return mac;
  }
  // ═══════════════════════════════════════════════════════
  // QR SCAN & NODE SETUP
  // ═══════════════════════════════════════════════════════


  Future<String?> _showNameDialog(String mac, bool isProxy) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nameCtrl = TextEditingController();

    return await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          AppLocalizations.of(context)!.nameRoom,
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          style: TextStyle(color: isDark ? Colors.white : Colors.black),
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.roomName,
            hintText: AppLocalizations.of(context)!.roomNameHint,
            hintStyle: TextStyle(
                color: (isDark ? Colors.white : Colors.black).withOpacity(0.3)),
            filled: true,
            fillColor: isDark ? const Color(0xFF252525) : Colors.grey[100],
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocalizations.of(context)!.cancel,
                style: TextStyle(
                    color: (isDark ? Colors.white : Colors.black).withOpacity(0.4))),
          ),
          ElevatedButton(
            onPressed: () {
              if (nameCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, nameCtrl.text.trim());
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00BCD4),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(AppLocalizations.of(context)!.next,
                style: const TextStyle(
                    color: Colors.black, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  void _showLanguageDialog() {
    final l10n = AppLocalizations.of(context)!;
    final current = LanguageService.getCurrentLanguageCode();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.language),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<String?>(
              title: Text(l10n.systemLanguage),
              value: null,
              groupValue: current,
              onChanged: (value) {
                Navigator.of(ctx).pop();
                Future.delayed(const Duration(milliseconds: 300), () {
                  if (mounted) LanguageService.setLanguage(value);
                });
              },
            ),
            RadioListTile<String?>(
              title: Text(l10n.german),
              value: 'de',
              groupValue: current,
              onChanged: (value) {
                Navigator.of(ctx).pop();
                Future.delayed(const Duration(milliseconds: 300), () {
                  if (mounted) LanguageService.setLanguage(value);
                });
              },
            ),
            RadioListTile<String?>(
              title: Text(l10n.english),
              value: 'en',
              groupValue: current,
              onChanged: (value) {
                Navigator.of(ctx).pop();
                Future.delayed(const Duration(milliseconds: 300), () {
                  if (mounted) LanguageService.setLanguage(value);
                });
              },
            ),
          ],
        ),
      ),
    );
  }




  Future<void> _setupByQr() async {
    final String? qrResult = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const _QrScannerScreen()),
    );
    if (qrResult == null || !mounted) return;

    final rawQr = qrResult.trim();

    if (!rawQr.startsWith('MESHNODE|')) {
      _snack(AppLocalizations.of(context)!.invalidQrCode);
      return;
    }

    debugPrint("[QR] RAW = $rawQr");

    final qr = _parseMeshQr(rawQr);

    final String mac = _normalizeMac(qr["MAC"] ?? "");
    final String role = (qr["ROLE"] ?? "NODE").trim().toUpperCase();

    int qrCap = 0x07;
    final capRaw = (qr["CAP"] ?? "0x07").trim().toUpperCase().replaceAll("0X", "");
    qrCap = int.tryParse(capRaw, radix: 16) ?? 0x07;

    int? qrAddr;
    final addrRaw = qr["ADDR"];
    if (addrRaw != null && addrRaw.trim().isNotEmpty) {
      final a = addrRaw.trim().toUpperCase().replaceAll("0X", "");
      qrAddr = int.tryParse(a, radix: 16);
    }

    final macRegex = RegExp(r'^([0-9A-F]{2}:){5}[0-9A-F]{2}$');
    if (!macRegex.hasMatch(mac)) {
      _snack(AppLocalizations.of(context)!.invalidMacAddress);
      return;
    }

    // Bereits vorhanden?
    if (rooms.any((r) => r.mac.toUpperCase() == mac)) {
      _snack(AppLocalizations.of(context)!.nodeAlreadyAdded);
      return;
    }

    final bool isProxy = role == "PROXY" || (qrCap & Room.typeProxy) != 0;

    // Dialog öffnen — User kann Toggles noch ändern
    final result = await _showNodeSetupDialog(mac, isProxy, qrCap);
    if (result == null || !mounted) return;

    // Nächste freie Adresse — QR-ADDR wird absichtlich ignoriert
    // Nächste freie Adresse — QR-ADDR wird absichtlich ignoriert
    final usedAddrs = rooms
        .map((r) => r.addr)
        .where((a) => a > 0)
        .toSet();

/*
 * Reservierte Adressen:
 * 0x0000 = ungültig
 * 0x0001 = erste Proxy/Master/Küche
 * 0x0002 = vorhandene Sensorquelle / darf NICHT für Flur benutzt werden
 * 0x0003 = zweite Proxy/Wohnzimmer
 * 0xFFFF = Broadcast
 */
    final reservedAddrs = <int>{
      0x0000,
      0x0002,
      0xFFFF,
    };

    int nextAddr;

    if (isProxy) {
      // Erste Proxy bekommt immer 0x0001
      if (!usedAddrs.contains(0x0001)) {
        nextAddr = 0x0001;
      } else {
        // Weitere Proxy-Nodes ab 0x0003
        nextAddr = 0x0003;
        while (reservedAddrs.contains(nextAddr) || usedAddrs.contains(nextAddr)) {
          nextAddr++;
        }
      }
    } else {
      // Normale Nodes/Reapter/Aktoren ab 0x0004
      // 0x0002 bleibt für die Sensorquelle reserviert
      // 0x0003 bleibt für zweite Proxy reserviert
      nextAddr = 0x0004;
      while (reservedAddrs.contains(nextAddr) || usedAddrs.contains(nextAddr)) {
        nextAddr++;
      }
    }

    debugPrint(
        "[QR] MAC=$mac ROLE=$role CAP=0x${qrCap.toRadixString(16)} "
            "ADDR=0x${nextAddr.toRadixString(16).padLeft(4, '0')} "
            "QR_ADDR_IGNORED=${qrAddr == null ? 'none' : '0x${qrAddr.toRadixString(16).padLeft(4, '0')}'}"
    );

    debugPrint("[QR] MAC=$mac ROLE=$role CAP=0x${qrCap.toRadixString(16)} ADDR=0x${nextAddr.toRadixString(16).padLeft(4, '0')}");

    // ✅ RoomId ab 1 (0 = reserviert für unbekannte Pakete)
    final usedRoomIds = rooms.map((r) => r.roomId).toSet();
    int nextRoomId = 1;
    while (usedRoomIds.contains(nextRoomId)) nextRoomId++;

    setState(() => _isBusy = true);
    _snack(AppLocalizations.of(context)!.connectingToNode);

    final ok = await widget.bleService.configureNode(
      mac,
      nextAddr,
      nextRoomId,
      result.nodeType,
    );

    if (!mounted) return;
    setState(() => _isBusy = false);

    if (ok) {
      final newRoom = Room(
        name: result.name,
        roomId: nextRoomId,
        addr: nextAddr,
        mac: mac,
        meshOnly: !isProxy,
        nodeType: result.nodeType,
        protectedProxy: false,
      );

      setState(() => rooms.add(newRoom));
      saveRooms();
      _snack(AppLocalizations.of(context)!.roomAdded(result.name));

      await Future.delayed(const Duration(milliseconds: 500));
      if (mounted && !widget.bleService.isConnected) {
        await widget.bleService.connectToBestProxy();
      }
      widget.bleService.showCachedRoom(nextRoomId);

    } else {
      _snack(AppLocalizations.of(context)!.connectionFailed);
    }
  }

  // ═══════════════════════════════════════════════════════
  // ADD OPTIONS BOTTOM SHEET
  // ═══════════════════════════════════════════════════════
  void _showAddOptions() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: (isDark ? Colors.white : Colors.black).withOpacity(0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF00BCD4).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.qr_code_scanner_rounded,
                    color: Color(0xFF00BCD4), size: 20),
              ),
              title: Text(AppLocalizations.of(context)!.scanQrCode,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black,
                    fontWeight: FontWeight.w500,
                  )),
              subtitle: Text(AppLocalizations.of(context)!.scanNodeSticker,
                  style: const TextStyle(color: Color(0xFF888888), fontSize: 12)),
              onTap: () {
                Navigator.pop(context);
                _setupByQr();
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (isDark ? Colors.white : Colors.black).withOpacity(0.05),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.add_rounded,
                    color: isDark ? Colors.grey[500] : Colors.grey[600],
                    size: 20),
              ),
              title: Text(AppLocalizations.of(context)!.addRoomManually,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black)),
              onTap: () {
                Navigator.pop(context);
                _addRoomManually();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _addRoomManually() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(AppLocalizations.of(context)!.newRoom,
            style: TextStyle(
                color: isDark ? Colors.white : Colors.black,
                fontWeight: FontWeight.w600)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: TextStyle(color: isDark ? Colors.white : Colors.black),
          decoration: InputDecoration(
            hintText: AppLocalizations.of(context)!.roomName,
            hintStyle: TextStyle(
                color: (isDark ? Colors.white : Colors.black).withOpacity(0.3)),
            filled: true,
            fillColor: isDark ? const Color(0xFF252525) : Colors.grey[100],
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.cancel,
                style: TextStyle(
                    color: (isDark ? Colors.white : Colors.black).withOpacity(0.4))),
          ),
          ElevatedButton(
            onPressed: () {
              if (ctrl.text.trim().isEmpty) return;
              final usedIds = rooms.map((r) => r.roomId).toSet();
              int nextId = 0;
              while (usedIds.contains(nextId)) nextId++;
              setState(() {
                rooms.add(Room(
                  name: ctrl.text.trim(),
                  roomId: nextId,
                  addr: 0x0000,
                  mac: "",
                  meshOnly: true,
                  nodeType: Room.typeSensor,
                ));
              });
              saveRooms();
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00BCD4),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(AppLocalizations.of(context)!.add,
                style: const TextStyle(
                    color: Colors.black, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // RAUM-MENÜ (3-Punkte)
  // ═══════════════════════════════════════════════════════
  void _showRoomMenu(Room room) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: (isDark ? Colors.white : Colors.black).withOpacity(0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Row(
                children: [
                  Icon(_roomIcon(room.name), color: const Color(0xFF00BCD4)),
                  const SizedBox(width: 10),
                  Text(room.name,
                      style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                          fontSize: 18,
                          fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _menuTile(Icons.bar_chart_rounded, AppLocalizations.of(context)!.openDetails, Colors.cyan,
                    () { Navigator.pop(context); _openRoom(room); }),
            _menuTile(Icons.edit_rounded, AppLocalizations.of(context)!.rename, Colors.blue,
                    () { Navigator.pop(context); _renameRoom(room); }),
            const Divider(),
            _menuTile(Icons.delete_outline_rounded, AppLocalizations.of(context)!.deleteRoom, Colors.red,
                    () { Navigator.pop(context); _deleteRoom(room); }),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _menuTile(IconData icon, String label, Color color, VoidCallback onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8)),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(label,
          style: TextStyle(
              color: color == Colors.red
                  ? Colors.red
                  : (isDark ? Colors.white : Colors.black),
              fontWeight: FontWeight.w500)),
      onTap: onTap,
    );
  }

  void _renameRoom(Room room) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ctrl = TextEditingController(text: room.name);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(AppLocalizations.of(context)!.rename,
            style: TextStyle(
                color: isDark ? Colors.white : Colors.black,
                fontWeight: FontWeight.w600)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: TextStyle(color: isDark ? Colors.white : Colors.black),
          decoration: InputDecoration(
            filled: true,
            fillColor: isDark ? const Color(0xFF252525) : Colors.grey[100],
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.cancel,
                style: TextStyle(
                    color: (isDark ? Colors.white : Colors.black).withOpacity(0.4))),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() => room.name = ctrl.text.trim());
              saveRooms();
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00BCD4),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(AppLocalizations.of(context)!.save,
                style: const TextStyle(
                    color: Colors.black, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteRoom(Room room) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(AppLocalizations.of(context)!.deleteRoomQuestion),
        content: Text(AppLocalizations.of(context)!.deleteRoomConfirmText(room.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF5350),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppLocalizations.of(context)!.delete),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _isBusy = true);
    try {
      if (widget.bleService.isConnected && room.mac.isNotEmpty) {
        await widget.bleService.sendFactoryResetToRoom(
          addr: room.addr,
          roomId: room.roomId,
        );
        await Future.delayed(const Duration(seconds: 2));
      }
      setState(() => rooms.removeWhere((r) => r.roomId == room.roomId));
      saveRooms();
      _snack(AppLocalizations.of(context)!.roomDeleted(room.name));
    } catch (e) {
      _snack(AppLocalizations.of(context)!.errorWithDetail(e.toString()));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  // ═══════════════════════════════════════════════════════
  // EXPORT
  // ═══════════════════════════════════════════════════════
  Future<void> _exportReport() async {
    setState(() => _isBusy = true);
    try {
      await ReportService.generateAndShareReport(context, rooms);
    } catch (e) {
      _snack(AppLocalizations.of(context)!.errorWithDetail(e.toString()));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _openCompareScreen() {
    if (rooms.length < 2) {
      _snack(AppLocalizations.of(context)!.needTwoRoomsToCompare);
      return;
    }
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => RoomCompareScreen(rooms: rooms)));
  }

  void _snack(String msg) {
    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg,
          style: TextStyle(color: isDark ? Colors.white : Colors.black)),
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      duration: const Duration(seconds: 3),
    ));
  }

  // ═══════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final connName = _connectedName();
    final connMac = _connectedMac();
    final display = connName.isNotEmpty ? connName : connMac;
    final connectedCount = rooms.where(_isRoomConnected).length;
    final warningCount = rooms.where(_hasWarning).length;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: CustomScrollView(
        slivers: [
          // ─── APP BAR ───
          SliverAppBar(
            backgroundColor: theme.scaffoldBackgroundColor,
            elevation: 0,
            pinned: true,
            expandedHeight: 110,
            iconTheme:
            IconThemeData(color: isDark ? Colors.white : Colors.black),
            flexibleSpace: FlexibleSpaceBar(
              background: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 16, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(AppLocalizations.of(context)!.rooms,
                                style: TextStyle(
                                    color: isDark ? Colors.white : Colors.black,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Row(children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: widget.bleService.isConnected
                                      ? const Color(0xFF00BCD4)
                                      : (isDark
                                      ? Colors.grey[800]
                                      : Colors.grey[400]),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  widget.bleService.isConnected
                                      ? display
                                      : AppLocalizations.of(context)!.notConnected,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: widget.bleService.isConnected
                                        ? const Color(0xFF00BCD4)
                                        : (isDark
                                        ? Colors.grey[600]
                                        : Colors.grey[500]),
                                  ),
                                ),
                              ),
                            ]),
                          ],
                        ),
                      ),
                      _appBarAction(Icons.compare_arrows_rounded,
                          AppLocalizations.of(context)!.compare, _openCompareScreen),
                      _appBarAction(Icons.picture_as_pdf_rounded,
                          AppLocalizations.of(context)!.report, _exportReport),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ─── STATS ───
          if (rooms.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00BCD4).withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: const Color(0xFF00BCD4).withOpacity(0.2)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                          child: _statBox(Icons.meeting_room_rounded,
                              "${rooms.length}", AppLocalizations.of(context)!.rooms, const Color(0xFF00BCD4))),
                      _statDivider(),
                      Expanded(
                          child: _statBox(Icons.bolt_rounded,
                              "$connectedCount", AppLocalizations.of(context)!.connected, const Color(0xFF4CAF50))),
                      _statDivider(),
                      Expanded(
                          child: _statBox(
                              warningCount > 0
                                  ? Icons.warning_rounded
                                  : Icons.check_circle_rounded,
                              "$warningCount",
                              AppLocalizations.of(context)!.alarms  ,                            warningCount > 0
                                  ? Colors.orange
                                  : const Color(0xFF4CAF50))),
                    ],
                  ),
                ),
              ),
            ),

          // ─── LEER-ZUSTAND ───
          if (rooms.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00BCD4).withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.add_home_rounded,
                          color: Color(0xFF00BCD4), size: 48),
                    ),
                    const SizedBox(height: 20),
                    Text(AppLocalizations.of(context)!.noRoomsYet,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        )),
                    const SizedBox(height: 8),
                    Text(AppLocalizations.of(context)!.scanQrHint,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.5),
                          fontSize: 14,
                          height: 1.5,
                        )),
                    const SizedBox(height: 32),
                    ElevatedButton.icon(
                      onPressed: _setupByQr,
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
                      label: Text(AppLocalizations.of(context)!.scanQrCode,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00BCD4),
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ─── RAUM-KARTEN ───
          if (rooms.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                      (context, index) => _buildRoomCard(rooms[index]),
                  childCount: rooms.length,
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: rooms.isEmpty
          ? null
          : FloatingActionButton.extended(
        onPressed: _showAddOptions,
        backgroundColor: const Color(0xFF00BCD4),
        foregroundColor: Colors.black,
        elevation: 4,
        icon: const Icon(Icons.add_rounded, size: 24),
        label: Text(AppLocalizations.of(context)!.add,
            style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // RAUM-KARTE
  // ═══════════════════════════════════════════════════════
  Widget _buildRoomCard(Room room) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final connected = _isRoomConnected(room);
    final roomData = allRooms[room.roomId];
    final temp = (roomData?["temperature"] as num?)?.toStringAsFixed(1);
    final hum = roomData?["humidity"] as int?;
    final co2 = roomData?["co2"] as int?;
    final hasWarning = _hasWarning(room);

    final hasFan = (room.nodeType & Room.typeFan) != 0;
    final hasLight = (room.nodeType & Room.typeLight) != 0;

// Proxy empfängt immer Mesh-Daten → immer Sensor anzeigen
    // Normale Nodes nur wenn Sensor-Bit gesetzt
    final hasSensor = room.isProxy
        || (room.nodeType & Room.typeSensor) != 0;

    debugPrint(
        "[RoomCard] ${room.name} "
            "addr=0x${room.addr.toRadixString(16).padLeft(4, '0')} "
            "roomId=${room.roomId} "
            "nodeType=0x${room.nodeType.toRadixString(16)} "
            "isProxy=${room.isProxy} "
            "hasSensor=$hasSensor "
            "roomData=$roomData"
    );    final isProxy = room.isProxy;

    final fanOn = roomData?["fan"] == true;
    final lightOn = roomData?["light"] == true;
    final ventRunning = _ventTimers[room.roomId] != null;

    // Farbe
    Color accent = Colors.grey;
    if (connected) {
      if (isProxy) accent = const Color(0xFF00BCD4);
      else if (hasFan || hasLight) accent = const Color(0xFF4CAF50);
      else accent = const Color(0xFF9C27B0);
    }

    // Sparkline
    final samples = RoomHistoryService.getRecentSamples(
      room.roomId,
      timeRange: const Duration(hours: 24),
    );
    final co2Spark =
    samples.map((s) => (s["co2"] as int).toDouble()).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: hasWarning
              ? Colors.orange.withOpacity(0.4)
              : connected
              ? accent.withOpacity(0.4)
              : (isDark
              ? Colors.white10
              : Colors.black.withOpacity(0.06)),
          width: (hasWarning || connected) ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: connected
                ? accent.withOpacity(0.1)
                : Colors.black.withOpacity(0.04),
            blurRadius: connected ? 18 : 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          onTap: () => _openRoom(room),
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ─── HEADER ───
                Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: connected
                            ? accent.withOpacity(0.15)
                            : (isDark
                            ? Colors.white.withOpacity(0.05)
                            : Colors.grey[100]),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(_roomIcon(room.name),
                          color: connected ? accent : Colors.grey, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Flexible(
                              child: Text(room.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: connected
                                        ? (isDark
                                        ? Colors.white
                                        : Colors.black87)
                                        : Colors.grey,
                                  )),
                            ),
                            if (hasWarning) ...[
                              const SizedBox(width: 6),
                              _badge("CO₂", Colors.orange),
                            ],
                            if (isProxy) ...[
                              const SizedBox(width: 6),
                              _badge("BLE", const Color(0xFF00BCD4)),
                            ],
                          ]),
                          const SizedBox(height: 2),
                          // Fähigkeits-Icons
                          Row(
                            children: [
                              if (hasSensor)
                                _miniIcon(Icons.sensors_rounded,
                                    const Color(0xFF00BCD4)),
                              if (hasFan)
                                _miniIcon(Icons.air_rounded,
                                    const Color(0xFF4CAF50)),
                              if (hasLight)
                                _miniIcon(Icons.lightbulb_rounded,
                                    const Color(0xFFFFC107)),
                              const SizedBox(width: 4),
                              Text(
                                connected
                                    ? AppLocalizations.of(context)!.connected
                                    : AppLocalizations.of(context)!.tapToConnect,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: connected ? accent : Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _showRoomMenu(room),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.05),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.more_vert_rounded,
                            size: 18,
                            color: isDark ? Colors.white : Colors.black),
                      ),
                    ),
                  ],
                ),

                // ─── SENSOR CHIPS ───
                if (roomData != null && hasSensor) ...[
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (temp != null)
                      _SensorChip(
                          icon: Icons.thermostat_rounded,
                          value: "$temp°C",
                          color: const Color(0xFFFFB74D)),
                    if (hum != null)
                      _SensorChip(
                          icon: Icons.water_drop_rounded,
                          value: "$hum%",
                          color: const Color(0xFF64B5F6)),
                    if (co2 != null)
                      _SensorChip(
                          icon: Icons.air_rounded,
                          value: "$co2 ppm",
                          color: _co2Color(co2)),
                  ]),
                ],

                // ─── SPARKLINE ───
                if (co2Spark.length >= 2) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: (isDark ? Colors.white : Colors.black)
                          .withOpacity(0.03),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(children: [
                      Icon(Icons.timeline_rounded,
                          size: 12,
                          color: (isDark ? Colors.white : Colors.black)
                              .withOpacity(0.4)),
                      const SizedBox(width: 6),
                      Text(AppLocalizations.of(context)!.co2Last24h,
                          style: TextStyle(
                            fontSize: 10,
                            color: (isDark ? Colors.white : Colors.black)
                                .withOpacity(0.5),
                            fontWeight: FontWeight.w600,
                          )),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Sparkline(
                          data: co2Spark,
                          color: _co2Color(co2 ?? 0),
                          height: 28,
                        ),
                      ),
                    ]),
                  ),
                ],

                // ─── STEUERUNG — inline auf der Karte ───
                if (connected && (hasFan || hasLight)) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withOpacity(0.03)
                          : Colors.black.withOpacity(0.02),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [

                        // ── LICHT ROW ──
                        if (hasLight) ...[
                          Row(children: [
                            Icon(
                              lightOn
                                  ? Icons.lightbulb_rounded
                                  : Icons.lightbulb_outline_rounded,
                              size: 16,
                              color: lightOn
                                  ? const Color(0xFFFFC107)
                                  : Colors.grey,
                            ),
                            const SizedBox(width: 8),
                            Text(AppLocalizations.of(context)!.light,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? Colors.white : Colors.black,
                                )),
                            const Spacer(),
                            // Licht Toggle-Button
                            GestureDetector(
                              onTap: () => _toggleLight(room),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(
                                  color: lightOn
                                      ? const Color(0xFFFFC107).withOpacity(0.15)
                                      : (isDark
                                      ? Colors.white.withOpacity(0.06)
                                      : Colors.black.withOpacity(0.05)),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: lightOn
                                        ? const Color(0xFFFFC107).withOpacity(0.5)
                                        : (isDark
                                        ? Colors.white12
                                        : Colors.black12),
                                    width: lightOn ? 1.5 : 1,
                                  ),
                                ),
                                child: Text(
                                  lightOn
                                      ? AppLocalizations.of(context)!.on
                                      : AppLocalizations.of(context)!.off,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: lightOn
                                        ? const Color(0xFFFFC107)
                                        : Colors.grey,
                                  ),
                                ),
                              ),
                            ),
                          ]),
                          if (hasFan) ...[
                            const SizedBox(height: 10),
                            Divider(
                              height: 1,
                              color: (isDark ? Colors.white : Colors.black)
                                  .withOpacity(0.06),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],

                        // ── LÜFTER ROW ──
                        if (hasFan) ...[
                          Row(children: [
                            Icon(
                              Icons.air_rounded,
                              size: 16,
                              color: fanOn
                                  ? const Color(0xFF4CAF50)
                                  : Colors.grey,
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(AppLocalizations.of(context)!.fan,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? Colors.white : Colors.black,
                                    )),
                                if (ventRunning)
                                  Text(
                                    AppLocalizations.of(context)!.ventilationCountdown(_ventCountdown(room.roomId)),
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: Color(0xFF00BCD4),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                              ],
                            ),
                            const Spacer(),
                            // Lüfter Toggle-Button
                            GestureDetector(
                              onTap: () => _toggleFan(room),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(
                                  color: fanOn
                                      ? const Color(0xFF4CAF50).withOpacity(0.15)
                                      : (isDark
                                      ? Colors.white.withOpacity(0.06)
                                      : Colors.black.withOpacity(0.05)),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: fanOn
                                        ? const Color(0xFF4CAF50).withOpacity(0.5)
                                        : (isDark
                                        ? Colors.white12
                                        : Colors.black12),
                                    width: fanOn ? 1.5 : 1,
                                  ),
                                ),
                                child: Text(
                                  fanOn
                                      ? AppLocalizations.of(context)!.on
                                      : AppLocalizations.of(context)!.off,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: fanOn
                                        ? const Color(0xFF4CAF50)
                                        : Colors.grey,
                                  ),
                                ),
                              ),
                            ),
                          ]),

                          // ── STOßLÜFTUNG 10 / 20 / 30 Min ──
                          const SizedBox(height: 10),
                          Row(children: [
                            Icon(
                              Icons.timer_rounded,
                              size: 13,
                              color: (isDark ? Colors.white : Colors.black)
                                  .withOpacity(0.4),
                            ),
                            const SizedBox(width: 6),
                            Text(AppLocalizations.of(context)!.ventilationTitle,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: (isDark ? Colors.white : Colors.black)
                                      .withOpacity(0.5),
                                  fontWeight: FontWeight.w500,
                                )),
                            const SizedBox(width: 10),
                            ...([10, 20, 30]).map((min) {
                              final isActive = ventRunning &&
                                  ((_ventSecondsLeft[room.roomId] ?? 0) >
                                      (min - 10) * 60 &&
                                      (_ventSecondsLeft[room.roomId] ?? 0) <=
                                          min * 60);
                              // Welcher Timer läuft gerade?
                              final activeMin = ventRunning
                                  ? _activeVentMinutes(room.roomId)
                                  : 0;
                              final thisActive = ventRunning && activeMin == min;

                              return Padding(
                                padding: EdgeInsets.only(right: min == 30 ? 0 : 6),
                                child: GestureDetector(
                                  onTap: () => _toggleVentilation(room, min),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: thisActive
                                          ? const Color(0xFF00BCD4)
                                          .withOpacity(0.2)
                                          : (isDark
                                          ? Colors.white.withOpacity(0.06)
                                          : Colors.black.withOpacity(0.04)),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: thisActive
                                            ? const Color(0xFF00BCD4)
                                            .withOpacity(0.6)
                                            : (isDark
                                            ? Colors.white12
                                            : Colors.black12),
                                        width: thisActive ? 1.5 : 1,
                                      ),
                                    ),
                                    child: Text(
                                      "${min}m",
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: thisActive
                                            ? const Color(0xFF00BCD4)
                                            : (isDark
                                            ? Colors.white60
                                            : Colors.black45),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ]),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── CONTROL BUTTONS ───
  Widget _controlButton({
    required IconData icon,
    required String label,
    required bool isOn,
    required Color color,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
        decoration: BoxDecoration(
          color: isOn
              ? color.withOpacity(0.15)
              : (isDark
              ? Colors.white.withOpacity(0.04)
              : Colors.black.withOpacity(0.03)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isOn
                ? color.withOpacity(0.4)
                : (isDark ? Colors.white12 : Colors.black12),
            width: isOn ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: isOn ? color : Colors.grey, size: 16),
            const SizedBox(width: 5),
            Flexible(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isOn ? color : Colors.grey,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  )),
            ),
          ],
        ),
      ),
    );
  }

  Widget _iconControlButton({
    required IconData icon,
    required bool isOn,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: isOn
                ? color.withOpacity(0.15)
                : (isDark
                ? Colors.white.withOpacity(0.04)
                : Colors.black.withOpacity(0.03)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isOn
                  ? color.withOpacity(0.4)
                  : (isDark ? Colors.white12 : Colors.black12),
              width: isOn ? 1.5 : 1,
            ),
          ),
          child: Icon(icon, color: isOn ? color : Colors.grey, size: 18),
        ),
      ),
    );
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(label,
          style: TextStyle(
            fontSize: 9,
            color: color,
            fontWeight: FontWeight.w700,
          )),
    );
  }

  Widget _miniIcon(IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Icon(icon, size: 12, color: color.withOpacity(0.7)),
    );
  }

  Widget _appBarAction(IconData icon, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF00BCD4).withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: const Color(0xFF00BCD4).withOpacity(0.2)),
          ),
          child: Icon(icon, color: const Color(0xFF00BCD4), size: 20),
        ),
      ),
    );
  }

  Widget _statBox(IconData icon, String value, String label, Color color) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            )),
        Text(label,
            style: TextStyle(
              color: (isDark ? Colors.white : Colors.black).withOpacity(0.5),
              fontSize: 11,
            )),
      ],
    );
  }

  Widget _statDivider() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 1,
      height: 40,
      color: (isDark ? Colors.white : Colors.black).withOpacity(0.08),
    );
  }
}

// ═══════════════════════════════════════════════════════
// SENSOR CHIP
// ═══════════════════════════════════════════════════════
class _SensorChip extends StatelessWidget {
  final IconData icon;
  final String value;
  final Color color;
  const _SensorChip(
      {required this.icon, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Text(value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            )),
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════
// QR SCANNER
// ═══════════════════════════════════════════════════════
class _QrScannerScreen extends StatefulWidget {
  const _QrScannerScreen();
  @override
  State<_QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<_QrScannerScreen> {
  bool _scanned = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(AppLocalizations.of(context)!.scanQrCode),
      ),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: (capture) {
              if (_scanned) return;
              final barcode = capture.barcodes.firstOrNull;
              if (barcode?.rawValue == null) return;
              _scanned = true;
              Navigator.pop(context, barcode!.rawValue);
            },
          ),
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                border: Border.all(
                    color: const Color(0xFF00BCD4), width: 3),
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Text(AppLocalizations.of(context)!.scanNodeSticker,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 14)),
          ),
        ],
      ),
    );
  }
}