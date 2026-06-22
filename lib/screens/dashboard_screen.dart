import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../services/ble_service.dart';
import 'csv_files_screen.dart';
import 'package:hive/hive.dart';
import '../main.dart';
import '../l10n/generated/app_localizations.dart';
import '../services/language_service.dart';

enum GraphPeriod { hour1, hour24, week1 }

class DashboardScreen extends StatefulWidget {
  final BleService bleService;
  const DashboardScreen({super.key, required this.bleService});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  StreamSubscription? _logSub;
  StreamSubscription? _dataSub;
  StreamSubscription? _co2Sub;
  StreamSubscription? _connSub;
  StreamSubscription? _btStateSub;

  bool _autoStarted     = false;
  int  _selectedInterval = 2;

  int _retryDelay = 5;     // startet bei 5s
  int _retryCount = 0;
  bool _retryScheduled = false;

  bool   _showAlarm      = false;
  bool   _alarmDismissed = false;
  Timer? _blinkTimer;
  bool   _alarmVisible   = true;

  bool _loggingActive = false;
  bool _isBusy        = false;
  bool _btDialogShown = false;

  final List<Map<String, dynamic>> _allDataPoints = [];
  GraphPeriod _selectedPeriod = GraphPeriod.hour1;

  double? _lastTemp;
  int?    _lastHum;
  int?    _lastCo2;

  final PageController _pageController = PageController();
  int _currentPage = 0;

  bool get _isConnected => widget.bleService.isConnected;

  @override
  void initState() {
    super.initState();
    _loadCachedData();

    _btStateSub = FlutterBluePlus.adapterState.listen((state) {
      if (!mounted) return;

      if (state != BluetoothAdapterState.on) {
        if (!_btDialogShown) {
          _btDialogShown = true;
          _showBluetoothDialog();
        }
      } else {
        _btDialogShown = false;
      }
    });

    if (!_autoStarted) {
      _autoStarted = true;
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) _scheduleAutoConnect();
      });
    }

    _connSub = widget.bleService.connectionStream.listen((connected) {
      if (!mounted) return;
      setState(() {});
      if (connected) {
        _retryDelay = 30;
        _retryCount = 0;
      } else {
        // ✅ Flag zurücksetzen damit sofort reconnected wird
        _retryScheduled = false;
        _retryDelay = 5;
        _scheduleAutoConnect();
      }
    });

    _co2Sub = widget.bleService.co2Stream.listen((co2) {
      if (!mounted) return;
      setState(() {
        _lastCo2 = co2;
        if (co2 >= 800) {
          if (!_alarmDismissed) {
            _showAlarm = true;
            _startBlinking();
          }
          if (co2 >= 2000) _vibrate();
        } else {
          _showAlarm = false;
          _alarmDismissed = false;
          _stopBlinking();
        }
      });
    });

    _logSub = widget.bleService.loggingStream.listen((state) {
      if (!mounted) return;
      setState(() => _loggingActive = state);
    });

    _dataSub = widget.bleService.dataStream.listen((data) {
      if (!mounted) return;
      setState(() {
        _lastTemp = (data["temperature"] as num?)?.toDouble() ?? _lastTemp;
        _lastHum  = (data["humidity"]    as num?)?.toInt()    ?? _lastHum;
        _allDataPoints.add({
          "timestamp": DateTime.now(),
          "temp":  _lastTemp ?? 0.0,
          "humid": _lastHum  ?? 0,
          "co2":   _lastCo2  ?? 0,
        });
        if (_allDataPoints.length > 1440) _allDataPoints.removeAt(0);
      });
    });
  }

  void _scheduleAutoConnect() {
    if (_retryScheduled || !mounted) return;
    _retryScheduled = true;

    Future.delayed(Duration(seconds: _retryDelay), () {
      if (!mounted) return;
      _retryScheduled = false;

      if (_isConnected || widget.bleService.isConnecting ||
          widget.bleService.setupModeActive || _isBusy) {
        // Verbunden → zurücksetzen und nochmal planen für Watchdog
        _retryDelay = 30;  // verbunden: alle 30s prüfen
        _scheduleAutoConnect();
        return;
      }

      _retryCount++;
      _autoConnectMaster();

      // Exponential Backoff: 5 → 10 → 20 → 40 → max 120s
      _retryDelay = (_retryDelay * 2).clamp(5, 120);
      _scheduleAutoConnect();
    });
  }

  void _showBluetoothDialog() {
    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0XFF1A237E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(l10n.bluetoothRequired,
            style: const TextStyle(color: Colors.white)),
        content: Text(l10n.activateBluetooth,
            style: const TextStyle(color: Color(0xFF888888))),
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

  Future<void> _autoConnectMaster() async {
    if (widget.bleService.setupModeActive) {
      _log("⛔ Setup aktiv → AutoConnect blockiert");
      return;
    }

    if (_isBusy || _isConnected || widget.bleService.isConnecting || widget.bleService.connectedDevice != null) return;
    setState(() => _isBusy = true);
    try {
      _log("🔗 Auto-Connect → Beste Proxy suchen");
      await widget.bleService.connectToBestProxy(); // ✅ Beste Node
    } catch (e) {
      _log("❌ Auto-Connect Fehler: $e");
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _log(String m) => debugPrint("[Dashboard] $m");

  Future<void> _loadCachedData() async {
    final box = Hive.box('sensor_cache');
    final List<Map<String, dynamic>> loaded = [];
    for (var entry in box.values) {
      try {
        loaded.add({
          "timestamp": DateTime.parse(entry["timestamp"]),
          "temp":  (entry["temperature"] as num).toDouble(),
          "humid": (entry["humidity"]    as num).toInt(),
          "co2":   (entry["co2"] as num? ?? 0).toInt(),
        });
      } catch (_) {}
    }
    loaded.sort((a, b) =>
        (a["timestamp"] as DateTime).compareTo(b["timestamp"] as DateTime));
    if (loaded.length > 1440) loaded.removeRange(0, loaded.length - 1440);
    if (mounted) {
      setState(() {
        _allDataPoints.addAll(loaded);
        if (_allDataPoints.isNotEmpty) {
          _lastTemp = (_allDataPoints.last["temp"]  as num).toDouble();
          _lastHum  = (_allDataPoints.last["humid"] as num).toInt();
          _lastCo2  = (_allDataPoints.last["co2"]   as num? ?? 0).toInt();
        }
      });
    }
  }

  @override
  void dispose() {
    _retryScheduled = false;
    _dataSub?.cancel();
    _logSub?.cancel();
    _co2Sub?.cancel();
    _connSub?.cancel();
    _btStateSub?.cancel();
    _blinkTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  List<FlSpot> _getFilteredSpots(String type) {
    if (_allDataPoints.isEmpty) return [];
    final now = DateTime.now();
    DateTime limit;
    switch (_selectedPeriod) {
      case GraphPeriod.hour1:  limit = now.subtract(const Duration(hours: 1));  break;
      case GraphPeriod.hour24: limit = now.subtract(const Duration(hours: 24)); break;
      case GraphPeriod.week1:  limit = now.subtract(const Duration(days: 7));   break;
    }
    final filtered = _allDataPoints
        .where((p) => (p["timestamp"] as DateTime).isAfter(limit))
        .toList();
    if (filtered.isEmpty) return [];
    final start = filtered.first["timestamp"] as DateTime;
    return filtered.map((p) {
      final sec = (p["timestamp"] as DateTime).difference(start).inMilliseconds / 1000.0;
      double val = 0;
      if (type == "temp")  val = (p["temp"]  as num).toDouble();
      if (type == "humid") val = (p["humid"] as num).toDouble();
      if (type == "co2")   val = (p["co2"]   as num? ?? 0).toDouble();
      return FlSpot(sec, val);
    }).toList();
  }

  Future<void> _showDeviceDialog() async {
    final l10n = AppLocalizations.of(context)!;
    List<ScanResult> devices = [];
    setState(() => _isBusy = true);
    await widget.bleService.startScan(timeout: const Duration(seconds: 5));
    final sub = FlutterBluePlus.scanResults.listen((results) {
      setState(() {
        devices = results
            .where((r) => r.device.platformName.isNotEmpty)
            .toList();
      });
    });
    await Future.delayed(const Duration(seconds: 5));
    await widget.bleService.stopScan();
    await sub.cancel();
    setState(() => _isBusy = false);
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Text(l10n.selectDevice, style: TextStyle(color: Theme.of(context).textTheme.titleLarge?.color)),
        content: SizedBox(
          width: double.maxFinite,
          child: devices.isEmpty
              ? Text(l10n.noDevicesFound, style: TextStyle(color: Theme.of(context).textTheme.bodyLarge?.color))
              : ListView.builder(
            shrinkWrap: true,
            itemCount: devices.length,
            itemBuilder: (context, i) {
              final d = devices[i].device;
              return ListTile(
                leading: Icon(Icons.bluetooth, color: Theme.of(context).primaryColor),
                title: Text(d.platformName.isNotEmpty
                    ? d.platformName
                    : d.remoteId.toString(),
                    style: TextStyle(color: Theme.of(context).textTheme.bodyLarge?.color)),
                subtitle: Text(d.remoteId.toString(),
                    style: TextStyle(color: Theme.of(context).textTheme.bodySmall?.color)),
                onTap: () async {
                  Navigator.pop(context);
                  await widget.bleService.disconnect();
                  await widget.bleService.connect(d);
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel, style: TextStyle(color: Theme.of(context).primaryColor)),
          ),
        ],
      ),
    );
  }

  Future<void> _disconnect() async {
    if (_isBusy) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _isBusy = true);
    try {
      await widget.bleService.disconnect();
      _snack("🔌 ${l10n.disconnected}");
    } catch (e) {
      _snack("❌ $e");
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  // ═══════════════════════════════════════════════════════
  // HILFE-DIALOGE
  // ═══════════════════════════════════════════════════════

  void _showFaqDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        expand: false,
        builder: (_, scrollController) => Padding(
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: scrollController,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text("Häufige Fragen",
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              _faqItem(
                "Warum sehe ich keine Sensordaten?",
                "Stelle sicher, dass Bluetooth aktiviert ist und der Master-Knoten "
                    "(Standardname: 'Eurotronic') in Reichweite ist. Die App verbindet "
                    "sich automatisch.",
              ),
              _faqItem(
                "Was bedeuten die CO₂-Farben?",
                "🟢 Grün: <800 ppm (gute Luft)\n"
                    "🟡 Gelb: 800-1200 ppm (akzeptabel)\n"
                    "🟠 Orange: 1200-2000 ppm (Lüften!)\n"
                    "🔴 Rot: >2000 ppm (kritisch!)",
              ),
              _faqItem(
                "Wie füge ich neue Räume hinzu?",
                "Gehe zu 'Räume' und tippe auf den + Button. Scanne den QR-Code "
                    "vom MeshSense-Gerät und folge der Anleitung.",
              ),
              _faqItem(
                "Was ist 'Auto-Lüfter'?",
                "Wenn aktiviert, schaltet sich der Lüfter automatisch ein, wenn "
                    "CO₂ über 1200 ppm steigt, und aus wenn unter 800 ppm.",
              ),
              _faqItem(
                "Warum braucht die App Standort-Berechtigung?",
                "Android verlangt für die Bluetooth-Suche die Standort-Berechtigung. "
                    "MeshSense nutzt deinen Standort NICHT — er wird nur technisch benötigt.",
              ),
              _faqItem(
                "Wo werden meine Daten gespeichert?",
                "Alle Daten werden ausschließlich lokal auf deinem Smartphone "
                    "gespeichert. Es findet KEINE Cloud-Übertragung statt — vollständig "
                    "DSGVO-konform.",
              ),
              _faqItem(
                "Wie exportiere ich meine Daten?",
                "Im Drawer auf 'Verlaufsdaten' tippen → dort kannst du CSV-Dateien "
                    "vom Master herunterladen und teilen.",
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _faqItem(String question, String answer) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF00BCD4).withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF00BCD4).withOpacity(0.1),
        ),
      ),
      child: ExpansionTile(
        shape: const RoundedRectangleBorder(side: BorderSide.none),
        collapsedShape: const RoundedRectangleBorder(side: BorderSide.none),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        iconColor: const Color(0xFF00BCD4),
        collapsedIconColor: const Color(0xFF00BCD4),
        title: Text(
          question,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        children: [
          Text(
            answer,
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).textTheme.bodySmall?.color,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  void _showSetupGuide() {
    final steps = [
      ("📦", "Auspacken", "MeshSense-Gerät und mitgeliefertes Netzteil bereitlegen."),
      ("🔌", "Anschließen", "Master-Gerät an die Steckdose anschließen. LED leuchtet auf."),
      ("📲", "App öffnen", "MeshSense-App starten. Bluetooth muss aktiv sein."),
      ("✅", "Verbinden", "App verbindet sich automatisch mit dem Master-Knoten."),
      ("📷", "QR scannen", "Für weitere Räume: 'Räume' → '+' → QR-Code scannen."),
      ("🏠", "Konfigurieren", "Raum-Namen vergeben und gewünschte Funktionen wählen."),
      ("🎉", "Fertig", "Sensordaten erscheinen sofort. Daten werden automatisch gespeichert."),
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        expand: false,
        builder: (_, scrollController) => Padding(
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: scrollController,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text("Setup-Anleitung",
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const Text(
                "So richtest du MeshSense in 7 Schritten ein:",
                style: TextStyle(fontSize: 13, color: Colors.grey),
              ),
              const SizedBox(height: 20),
              ...steps.asMap().entries.map((entry) {
                final index = entry.key;
                final (emoji, title, desc) = entry.value;
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00BCD4).withOpacity(0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF00BCD4).withOpacity(0.15),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: Color(0xFF00BCD4),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            "${index + 1}",
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(emoji, style: const TextStyle(fontSize: 18)),
                                const SizedBox(width: 8),
                                Text(
                                  title,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              desc,
                              style: TextStyle(
                                fontSize: 13,
                                color: Theme.of(context).textTheme.bodySmall?.color,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: Theme.of(context).cardColor,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [Color(0xFF00BCD4), Color(0xFF0097A7)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF00BCD4).withOpacity(0.4),
                      blurRadius: 20,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: const Icon(Icons.sensors_rounded,
                    color: Colors.white, size: 40),
              ),
              const SizedBox(height: 16),
              const Text("MeshSense",
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const Text("Version 1.0",
                  style: TextStyle(fontSize: 14, color: Colors.grey)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF00BCD4).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  "Drahtloses BLE Mesh Smart-Home System für Raumklima-Monitoring "
                      "und Aktor-Steuerung.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, height: 1.4),
                ),
              ),
              const SizedBox(height: 20),
              _aboutItem(Icons.code_rounded, "Flutter Framework"),
              _aboutItem(Icons.bluetooth_rounded, "BLE Mesh Technology"),
              _aboutItem(Icons.security_rounded, "100% Lokal, DSGVO-konform"),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00BCD4),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text("Schließen",
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _aboutItem(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: const Color(0xFF00BCD4)),
          const SizedBox(width: 10),
          Text(text, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }

  void _confirmDisconnect() {
    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: Theme.of(context).cardColor,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.power_settings_new_rounded,
                  color: Colors.red, size: 22),
            ),
            const SizedBox(width: 12),
            Text(l10n.disconnect,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          l10n.confirmDisconnectSubtitle,
          style: const TextStyle(fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context); // Drawer schließen
              _disconnect();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text(l10n.disconnect),
          ),
        ],
      ),
    );
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg), 
        behavior: SnackBarBehavior.floating,
        backgroundColor: Theme.of(context).cardColor,
        elevation: 6,
      ),
    );
  }

  void _startBlinking() {
    if (_blinkTimer != null && _blinkTimer!.isActive) return;
    _blinkTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted) return;
      setState(() => _alarmVisible = !_alarmVisible);
    });
  }

  void _stopBlinking() { _blinkTimer?.cancel(); _alarmVisible = true; }
  void _vibrate()      { if (_alarmVisible) HapticFeedback.vibrate(); }

  Color _getCo2Color(int co2) {
    if (co2 >= 2000) return Colors.red;
    if (co2 >= 1200) return Colors.orange;
    if (co2 >= 800)  return Colors.yellow[700]!;
    return Colors.green;
  }

  String _getCo2AlarmText(int co2) {
    final l10n = AppLocalizations.of(context)!;
    if (co2 >= 2000) return l10n.immediateVentilation;
    if (co2 >= 1200) return "${l10n.badLuft}\n${l10n.pleaseVentilate}";
    if (co2 >= 800)  return "${l10n.airGetsStuffy}\n${l10n.openWindowQuestion}";
    return "✅ ${l10n.airQualityGood}";
  }

  IconData _getCo2Icon(int co2) {
    if (co2 >= 2000) return Icons.dangerous;
    if (co2 >= 1200) return Icons.warning;
    return Icons.air;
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
                  LanguageService.setLanguage(value);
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
                  LanguageService.setLanguage(value);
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
                  LanguageService.setLanguage(value);
                });
              },
            ),
          ],
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      drawer: _buildDrawer(context),
      appBar: AppBar(
        title: Text(l10n.dashboard,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true, elevation: 0,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).textTheme.titleLarge?.color,
        actions: [
          IconButton(
            icon: _isBusy
                ? const SizedBox(
                width: 20, height: 20,
                child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(
                _isConnected
                    ? Icons.bluetooth_connected
                    : Icons.bluetooth,
                color: _isConnected ? Colors.green : Colors.grey),
            onPressed: _isBusy ? null : _showDeviceDialog,
          ),
        ],
        bottom: _buildProgressIndicator(),
      ),
      body: Stack(
        children: [
          CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 8),
                child: Column(children: [
                  _buildStatusHeader(),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 140,
                    child: PageView(
                      controller: _pageController,
                      onPageChanged: (i) =>
                          setState(() => _currentPage = i),
                      children: [
                        _buildLiveCard(
                            l10n.temperature,
                            "${_lastTemp?.toStringAsFixed(1) ?? '--'}°C",
                            Icons.thermostat,
                            Colors.orange),
                        _buildLiveCard(
                            l10n.humidity,
                            "${_lastHum ?? '--'}%",
                            Icons.water_drop,
                            Colors.blue),
                        _buildLiveCard(
                            "CO₂",
                            "${_lastCo2 ?? '--'} ppm",
                            Icons.air,
                            _getCo2Color(_lastCo2 ?? 0)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(3, (i) => Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width:  _currentPage == i ? 12 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: _currentPage == i
                            ? Theme.of(context).primaryColor
                            : Colors.grey,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    )),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<GraphPeriod>(
                    segments: const [
                      ButtonSegment(
                          value: GraphPeriod.hour1,
                          label: Text("1h")),
                      ButtonSegment(
                          value: GraphPeriod.hour24,
                          label: Text("24h")),
                      ButtonSegment(
                          value: GraphPeriod.week1,
                          label: Text("7d")),
                    ],
                    selected: {_selectedPeriod},
                    onSelectionChanged: (s) =>
                        setState(() => _selectedPeriod = s.first),
                  ),
                ]),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  HistoryCard(
                      title: l10n.temperature,
                      unit: "°C",
                      type: "temp",
                      spots: _getFilteredSpots("temp"),
                      lineColor: Colors.orange,
                      threshold: 30.0,
                      thresholdLabel: l10n.hot),
                  const SizedBox(height: 16),
                  HistoryCard(
                      title: l10n.humidity,
                      unit: "%",
                      type: "humid",
                      spots: _getFilteredSpots("humid"),
                      lineColor: Colors.blue,
                      threshold: 80.0,
                      thresholdLabel: l10n.high),
                  const SizedBox(height: 16),
                  HistoryCard(
                      title: l10n.co2Level,
                      unit: "ppm",
                      type: "co2",
                      spots: _getFilteredSpots("co2"),
                      lineColor: _getCo2Color(_lastCo2 ?? 0),
                      threshold: 1200.0,
                      thresholdLabel: l10n.ventilationRequired,
                      fixedMinY: 0),
                  const SizedBox(height: 32),
                ]),
              ),
            ),
          ]),
          if (_showAlarm)
            Center(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 300),
                opacity: _alarmVisible ? 1.0 : 0.2,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 30, vertical: 20),
                  decoration: BoxDecoration(
                    color: _getCo2Color(_lastCo2 ?? 0)
                        .withOpacity(0.9),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: _getCo2Color(_lastCo2 ?? 0)
                            .withOpacity(0.6),
                        blurRadius: 20,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_getCo2Icon(_lastCo2 ?? 0),
                          color: Colors.white, size: 50),
                      const SizedBox(height: 10),
                      Text(
                        _getCo2AlarmText(_lastCo2 ?? 0),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 5),
                      Text("CO₂: ${_lastCo2 ?? '--'} ppm",
                          style:
                          const TextStyle(color: Colors.white)),
                      const SizedBox(height: 15),
                      ElevatedButton(
                        onPressed: () => setState(() {
                          _showAlarm = false;
                          _alarmDismissed = true;
                        }),
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                          Colors.white.withOpacity(0.2),
                          foregroundColor: Colors.white,
                        ),
                        child: Text(l10n.okUnderstood),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildProgressIndicator() {
    return PreferredSize(
      preferredSize: const Size.fromHeight(4),
      child: StreamBuilder<double>(
        stream: widget.bleService.progressStream,
        builder: (context, snapshot) {
          final p = snapshot.data ?? 0.0;
          if (p <= 0 || p >= 1) return const SizedBox.shrink();
          return LinearProgressIndicator(
            value: p,
            backgroundColor: Colors.transparent,
            valueColor:
            AlwaysStoppedAnimation<Color>(Theme.of(context).primaryColor),
          );
        },
      ),
    );
  }

  Widget _buildStatusHeader() {
    final l10n = AppLocalizations.of(context)!;
    final connName =
        widget.bleService.connectedDevice?.platformName ?? '';
    final mac = widget.bleService.connectedDevice?.remoteId
        .toString() ??
        '';
    final label = connName.isNotEmpty ? connName : mac;

    return Container(
      padding:
      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: (_isConnected ? Colors.green : Colors.red)
                .withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            _isConnected ? Icons.check_circle : Icons.error_outline,
            color: _isConnected ? Colors.green : Colors.red,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isConnected ? l10n.systemReady : l10n.meshOffline,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 15),
              ),
              Text(
                _isConnected
                    ? "${l10n.device}: $label"
                    : l10n.searchingProxy,
                style: TextStyle(
                  color: Theme.of(context).textTheme.bodySmall?.color,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        if (_isConnected)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 12, height: 12,
            decoration: BoxDecoration(
              color: _loggingActive ? Colors.green : Colors.grey,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: (_loggingActive ? Colors.green : Colors.grey)
                      .withOpacity(0.6),
                  blurRadius: 8,
                ),
              ],
            ),
          ),
      ]),
    );
  }

  Widget _buildLiveCard(
      String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
            color: color.withOpacity(0.1), width: 2),
        gradient: LinearGradient(
          colors: [
            color.withOpacity(0.05),
            Theme.of(context).cardColor,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 4),
          Text(label,
              style: TextStyle(
                  color: Theme.of(context).textTheme.bodySmall?.color,
                  fontSize: 12)),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(
              value,
              key: ValueKey(value),
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mac = widget.bleService.connectedDevice?.remoteId.toString() ?? '';

    return Drawer(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: Column(
          children: [
            // ─── HEADER mit Gradient ───
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF00BCD4),
                    Color(0xFF0097A7),
                  ],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.sensors_rounded,
                            color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text("MeshSense",
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold)),
                            Text("Smart Home System",
                                style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text("v1.0",
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Mini Connection-Card im Header
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: _isConnected ? Colors.greenAccent : Colors.redAccent,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: (_isConnected ? Colors.greenAccent : Colors.redAccent)
                                    .withOpacity(0.6),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isConnected ? l10n.connected : l10n.notConnected,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (_isConnected && mac.isNotEmpty)
                                Text(
                                  mac,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ─── NAVIGATION ───
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  const SizedBox(height: 8),
                  _sectionLabel(l10n.navigation),
                  _drawerTile(
                    icon: Icons.dashboard_rounded,
                    label: l10n.dashboard,
                    active: true,
                    onTap: () => Navigator.pop(context),
                  ),
                  _drawerTile(
                    icon: Icons.history_rounded,
                    label: l10n.historyData,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              CsvFilesScreen(bleService: widget.bleService),
                        ),
                      );
                    },
                  ),

                  _divider(),
                  _sectionLabel(l10n.appearance),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Theme.of(context).dividerColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(children: [
                        _themeButton(Icons.light_mode_rounded, ThemeMode.light, l10n.lightMode),
                        _themeButton(Icons.brightness_auto_rounded, ThemeMode.system, l10n.autoMode),
                        _themeButton(Icons.dark_mode_rounded, ThemeMode.dark, l10n.darkMode),
                      ]),
                    ),
                  ),

                  _divider(),
                  _sectionLabel(l10n.settings),
                  _drawerTile(
                    icon: Icons.language_rounded,
                    label: l10n.language,
                    onTap: () {
                      Navigator.pop(context);

                      Future.delayed(const Duration(milliseconds: 250), () {
                        if (mounted) {
                          _showLanguageDialog();
                        }
                      });
                    },
                  ),

                  // Logging
                  _settingTile(
                    icon: Icons.history_edu_rounded,
                    title: l10n.logging,
                    subtitle: _loggingActive ? l10n.active : l10n.inactive,
                    trailing: Switch(
                      value: _loggingActive,
                      activeColor: const Color(0xFF00BCD4),
                      onChanged: !_isConnected
                          ? null
                          : (v) => widget.bleService.setLogging(v),
                    ),
                  ),

                  // Messintervall
                  _settingTile(
                    icon: Icons.timer_outlined,
                    title: l10n.measureInterval,
                    subtitle: l10n.everyXMinutes(_selectedInterval),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00BCD4).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: DropdownButton<int>(
                        value: _selectedInterval,
                        dropdownColor: Theme.of(context).cardColor,
                        underline: const SizedBox(),
                        icon: const Icon(Icons.arrow_drop_down_rounded,
                            color: Color(0xFF00BCD4)),
                        style: const TextStyle(
                          color: Color(0xFF00BCD4),
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                        items: [1, 2, 5, 10]
                            .map((i) => DropdownMenuItem(
                            value: i,
                            child: Text("$i min")))
                            .toList(),
                        onChanged: !_isConnected
                            ? null
                            : (v) {
                          if (v != null) {
                            setState(() => _selectedInterval = v);
                            widget.bleService.setLogInterval(v);
                          }
                        },
                      ),
                    ),
                  ),

                  // Auto-Lüfter Info
                  _settingTile(
                    icon: Icons.air_rounded,
                    title: l10n.autoFan,
                    subtitle: l10n.firmwareControlled,
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF4CAF50).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(l10n.active,
                          style: const TextStyle(
                            color: Color(0xFF4CAF50),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          )),
                    ),
                  ),

                  _divider(),
                  _sectionLabel(l10n.helpInfo),

                  _drawerTile(
                    icon: Icons.help_outline_rounded,
                    label: l10n.faq,
                    onTap: () {
                      Navigator.pop(context);
                      _showFaqDialog();
                    },
                  ),
                  _drawerTile(
                    icon: Icons.menu_book_rounded,
                    label: l10n.setupGuide,
                    onTap: () {
                      Navigator.pop(context);
                      _showSetupGuide();
                    },
                  ),
                  _drawerTile(
                    icon: Icons.info_outline_rounded,
                    label: l10n.aboutApp,
                    onTap: () {
                      Navigator.pop(context);
                      _showAboutDialog();
                    },
                  ),

                  _divider(),

                  // Trennen mit Bestätigung
                  _drawerTile(
                    icon: Icons.power_settings_new_rounded,
                    label: l10n.disconnect,
                    color: Colors.red,
                    onTap: _confirmDisconnect,
                  ),

                  const SizedBox(height: 20),
                ],
              ),
            ),

            // ─── FOOTER ───
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).dividerColor.withOpacity(0.1),
                  ),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.copyright_rounded,
                      size: 12,
                      color: Theme.of(context).textTheme.bodySmall?.color),
                  const SizedBox(width: 4),
                  const Text(
                    "2026 MeshSense",
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

// ═══════════════════════════════════════════════════════
// DRAWER HELPER METHODS
// ═══════════════════════════════════════════════════════

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).textTheme.bodySmall?.color,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _divider() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Divider(
        height: 1,
        color: Theme.of(context).dividerColor.withOpacity(0.3),
      ),
    );
  }

  Widget _drawerTile({
    required IconData icon,
    required String label,
    bool active = false,
    Color? color,
    required VoidCallback onTap,
  }) {
    final tileColor = color ??
        (active
            ? const Color(0xFF00BCD4)
            : Theme.of(context).textTheme.bodyLarge?.color);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: active
                ? const Color(0xFF00BCD4).withOpacity(0.08)
                : Colors.transparent,
            border: active
                ? const Border(
              left: BorderSide(color: Color(0xFF00BCD4), width: 3),
            )
                : null,
          ),
          child: Row(
            children: [
              Icon(icon, color: tileColor, size: 22),
              const SizedBox(width: 16),
              Text(
                label,
                style: TextStyle(
                  color: tileColor,
                  fontSize: 14,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _settingTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        children: [
          Icon(icon,
              color: Theme.of(context).textTheme.bodyLarge?.color,
              size: 22),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w500)),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).textTheme.bodySmall?.color,
                  ),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }

  Widget _themeButton(IconData icon, ThemeMode mode, String label) {
    final isSelected = themeNotifier.value == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => themeNotifier.value = mode),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF00BCD4) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Icon(icon,
                  size: 20,
                  color: isSelected ? Colors.white : Colors.grey),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: isSelected ? Colors.white : Colors.grey,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────
class HistoryCard extends StatelessWidget {
  final String title, unit, type;
  final List<FlSpot> spots;
  final Color lineColor;
  final double threshold;
  final String thresholdLabel;
  final double? fixedMinY;

  const HistoryCard({
    super.key,
    required this.title,
    required this.unit,
    required this.type,
    required this.spots,
    required this.lineColor,
    required this.threshold,
    required this.thresholdLabel,
    this.fixedMinY,
  });




  @override
  Widget build(BuildContext context) {
    double minV = 0, maxV = 0, latest = 0;
    double minY = 0, maxY = 100;

    if (spots.isNotEmpty) {
      minV = spots.map((e) => e.y).reduce((a, b) => a < b ? a : b);
      maxV = spots.map((e) => e.y).reduce((a, b) => a > b ? a : b);
      latest = spots.last.y;

      double range = (maxV - minV);
      if (range < 2) range = 2; 

      minY = fixedMinY ?? (minV - range * 0.2).clamp(0, 9999);
      maxY = maxV + range * 0.2;

      if (maxY < minY + 2) maxY = minY + 10;
    }

    return Card(
      elevation: 4,
      shape:
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      color: Theme.of(context).cardColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: lineColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                "${latest.toStringAsFixed(type == 'co2' ? 0 : 1)}$unit",
                style: TextStyle(
                    color: lineColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 18),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            height: 180,
            child: LineChart(LineChartData(
              minY: minY, maxY: maxY,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (v) => FlLine(
                  color: Theme.of(context).dividerColor.withOpacity(0.1),
                  strokeWidth: 1,
                ),
              ),
              titlesData: FlTitlesData(
                show: true,
                rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false)),
                topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    getTitlesWidget: (v, m) => Text(
                      "${v.toInt()}",
                      style: TextStyle(
                          fontSize: 10,
                          color: Theme.of(context).textTheme.bodySmall?.color),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 22,
                    interval: spots.isEmpty ? 60 :
                    ((spots.last.x - spots.first.x) / 5).clamp(60, 86400),
                    getTitlesWidget: (value, meta) {
                      final minutes = (value / 60).round();
                      final text = minutes < 60
                          ? "${minutes}m"
                          : "${(minutes / 60).floor()}h${(minutes % 60) > 0 ? '${minutes % 60}m' : ''}";
                      return Text(text,
                          style: TextStyle(fontSize: 10, color: Theme.of(context).textTheme.bodySmall?.color));
                    },
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  curveSmoothness: 0.25, 
                  preventCurveOverShooting: true,
                  color: lineColor,
                  barWidth: 4,
                  isStrokeCapRound: true,
                  shadow: Shadow(
                    color: lineColor.withOpacity(0.4),
                    blurRadius: 6,
                  ),
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      colors: [
                        lineColor.withOpacity(0.4),
                        lineColor.withOpacity(0.1),
                        lineColor.withOpacity(0.0),
                      ],
                      stops: const [0.0, 0.5, 1.0],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ],
              extraLinesData: ExtraLinesData(horizontalLines: [
                HorizontalLine(
                  y: threshold,
                  color: Colors.redAccent.withOpacity(0.5),
                  strokeWidth: 2,
                  dashArray: [5, 5],
                  label: HorizontalLineLabel(
                    show: true,
                    labelResolver: (v) => thresholdLabel,
                    style: const TextStyle(
                        fontSize: 10, color: Colors.redAccent),
                  ),
                ),
              ]),
            )),
          ),
        ]),
      ),
    );
  }
}
