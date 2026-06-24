import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../l10n/generated/app_localizations.dart';
import '../services/ble_service.dart';
import '../services/mesh_protocol.dart';
import '../services/room_history_service.dart';
import '../services/schedule_service.dart';
import 'schedule_section.dart';

import 'package:flutter/services.dart';

class RoomDetailScreen extends StatefulWidget {
  final BleService bleService;
  final String roomName;
  final String bleName;
  final bool isMaster;
  final int roomId;
  final int addr;
  final int nodeType;

  const RoomDetailScreen({
    super.key,
    required this.bleService,
    required this.roomName,
    required this.bleName,
    required this.isMaster,
    required this.roomId,
    required this.addr,
    this.nodeType = 0x07,
  });

  @override
  State<RoomDetailScreen> createState() => _RoomDetailScreenState();
}

enum ChartPeriod { hour1, hour24, week1 }
enum ChartMetric { temperature, humidity, co2 }

class _RoomDetailScreenState extends State<RoomDetailScreen>
    with TickerProviderStateMixin {
  StreamSubscription? _dataSub;
  StreamSubscription? _connSub;
  StreamSubscription? _btStateSub;

  late AnimationController _gaugeCtrl;
  late Animation<double> _gaugeAnim;
  late AnimationController _pulseCtrl;

  // Sensordaten
  double? _temp;
  int? _hum;
  int? _co2;

  // Aktor-States
  bool _fanOn = false;
  bool _lcdOn = false;
  bool _lightOn = false;
  bool _sensorOn = true;

  bool _btDialogShown = false;

  // Chart
  ChartPeriod _chartPeriod = ChartPeriod.hour1;
  ChartMetric _chartMetric = ChartMetric.co2;

  // Stoßlüftungs-Timer
  Timer? _ventTimer;
  int _ventRemainingSec = 0;
  late final ScheduleService _scheduleService;

  // Capabilities aus Bitmaske
  bool get _showSensorData => true;
  bool get _hasSensorControl => (widget.nodeType & 0x01) != 0;
  bool get _hasFan           => (widget.nodeType & 0x02) != 0;
  bool get _hasLight         => (widget.nodeType & 0x04) != 0;
  bool get _hasAnyControl => _hasFan || _hasLight || _hasSensorControl;

  @override
  void initState() {
    super.initState();
    _scheduleService = ScheduleService(widget.bleService);   // ← NEU

    if (widget.isMaster) _lcdOn = true;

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

    final expectedId = widget.roomId;
    widget.bleService.setRoomFilter(expectedId);

    final cached = widget.bleService.lastRoomData[expectedId];
    if (cached != null) {
      setState(() {
        _temp = (cached["temperature"] as num?)?.toDouble();
        _hum = (cached["humidity"] as num?)?.toInt();
        _co2 = (cached["co2"] as num?)?.toInt();
      });
    }

    _gaugeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _gaugeAnim = CurvedAnimation(parent: _gaugeCtrl, curve: Curves.easeOutCubic);

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();

    _dataSub = widget.bleService.dataStream.listen((data) {
      if (!mounted) return;
      final roomId = (data["roomId"] as num?)?.toInt() ?? 0;
      if (roomId != expectedId) return;
      final oldCo2 = _co2;
      setState(() {
        _temp = (data["temperature"] as num?)?.toDouble() ?? _temp;
        _hum = (data["humidity"] as num?)?.toInt() ?? _hum;
        _co2 = (data["co2"] as num?)?.toInt() ?? _co2;
        if (data.containsKey("fan")) {
          _fanOn = data["fan"] as bool;
        }
        if (data.containsKey("light")) {
          _lightOn = data["light"] as bool;
        }
        if (data.containsKey("sensorEnabled")) {
          _sensorOn = data["sensorEnabled"] as bool;
        }
      });
      if (oldCo2 != _co2 && _co2 != null) _gaugeCtrl.forward(from: 0);
    });

    _connSub = widget.bleService.connectionStream.listen((_) {
      if (mounted) setState(() {});
    });

    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) _gaugeCtrl.forward();
    });
  }

  @override
  void dispose() {
    widget.bleService.setRoomFilter(null);
    _dataSub?.cancel();
    _connSub?.cancel();
    _btStateSub?.cancel();
    _gaugeCtrl.dispose();
    _pulseCtrl.dispose();
    _ventTimer?.cancel();
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════
  // ACTIONS
  // ═══════════════════════════════════════════════════════

  Future<void> _toggleFan(bool on) async {
    if (!widget.bleService.isConnected) return;

    // ✅ SOFORT State ändern — kein Warten auf BLE
    setState(() {
      _fanOn = on;
    });

    // BLE-Befehl im Hintergrund (kein await blockiert UI)
    try {
      await widget.bleService.sendFanToRoom(
        addr: widget.addr,
        roomId: widget.roomId,
        on: on,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _fanOn = !on);
        _showSnack(AppLocalizations.of(context).fanToggleFailed);
      }
    }
  }

  Future<void> _toggleLight(bool on) async {
    if (!widget.bleService.isConnected) return;

    setState(() => _lightOn = on);

    try {
      await widget.bleService.sendLightToRoom(
        addr: widget.addr,
        roomId: widget.roomId,
        on: on,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _lightOn = !on);
        _showSnack(AppLocalizations.of(context).lightToggleFailed);
      }
    }
  }

  Future<void> _toggleSensor(bool on) async {
    if (!widget.bleService.isConnected) return;

    setState(() => _sensorOn = on);

    try {
      await widget.bleService.sendSensorEnableToRoom(
        addr: widget.addr,
        roomId: widget.roomId,
        on: on,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _sensorOn = !on);
        _showSnack(AppLocalizations.of(context).errorWithDetail(AppLocalizations.of(context).sensor));
      }
    }
  }

  // Stoßlüftungs-Timer
  Future<void> _startVentilation(int minutes) async {
    if (!_hasFan) return;

    // Lüfter einschalten
    await _toggleFan(true);

    // Timer starten
    _ventTimer?.cancel();
    setState(() => _ventRemainingSec = minutes * 60);

    _ventTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _ventRemainingSec--);

      if (_ventRemainingSec <= 0) {
        timer.cancel();
        await _toggleFan(false);
        if (mounted) {
          setState(() => _ventRemainingSec = 0);
          _showSnack(AppLocalizations.of(context).ventilationFinished(widget.roomName));
        }
      }
    });

    _showSnack(AppLocalizations.of(context).ventilationStarted(minutes));
  }

  void _cancelVentilation() {
    _ventTimer?.cancel();
    setState(() => _ventRemainingSec = 0);
    _toggleFan(false);
    _showSnack(AppLocalizations.of(context).ventilationStopped);
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ));
  }

  // ═══════════════════════════════════════════════════════
  // STEUERUNGS-BOTTOM-SHEET
  // ═══════════════════════════════════════════════════════

  void _showControlSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (sheetContext, sheetSetState) {
          // Sub-Setstate für das Sheet
          // Wir nutzen den Parent-State für die echten Daten
          return DraggableScrollableSheet(
            initialChildSize: 0.7,
            maxChildSize: 0.95,
            minChildSize: 0.4,
            expand: false,
            snap: true,
            snapSizes: const [0.4, 0.7, 0.95],
            builder: (_, scrollController) =>
                _buildControlSheetContent(scrollController, sheetSetState),
          );
        },
      ),
    );
  }

  Widget _buildControlSheetContent(
      ScrollController scrollController,
      StateSetter sheetSetState,
      ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final connected = widget.bleService.isConnected;

    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          // Drag-Handle
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.withOpacity(0.4),
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00BCD4).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.tune_rounded,
                      color: Color(0xFF00BCD4), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(AppLocalizations.of(context).control,
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          )),
                      Text(widget.roomName,
                          style: TextStyle(
                            color: (isDark ? Colors.white : Colors.black)
                                .withOpacity(0.5),
                            fontSize: 13,
                          )),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          Expanded(
            child: ListView(
              controller: scrollController,
              padding: const EdgeInsets.all(20),
              physics: const ClampingScrollPhysics(),
              children: [
                // Stoßlüftungs-Timer (nur wenn Lüfter da)
                if (_hasFan) ...[
                  _buildVentilationCard(),
                  const SizedBox(height: 16),
                ],

                // Lüfter (nur wenn vorhanden)
                if (_hasFan) ...[
                  _buildControlCard(
                    icon: Icons.air_rounded,
                    title: AppLocalizations.of(context).fan,
                    subtitle: _fanOn
                        ? AppLocalizations.of(context).running
                        : AppLocalizations.of(context).firmwareControlled,
                    isOn: _fanOn,
                    connected: connected,
                    onToggle: (v) async {
                      await _toggleFan(v);
                      sheetSetState(() {});
                    },
                    color: const Color(0xFF4CAF50),
                  ),
                  const SizedBox(height: 12),
                ],

                // Licht (nur wenn vorhanden)
                if (_hasLight) ...[
                  _buildControlCard(
                    icon: Icons.lightbulb_rounded,
                    title: AppLocalizations.of(context).light,
                    subtitle: _lightOn ? AppLocalizations.of(context).on : AppLocalizations.of(context).off,
                    isOn: _lightOn,
                    connected: connected,
                    onToggle: (v) async {
                      await _toggleLight(v);
                      sheetSetState(() {});
                    },
                    color: const Color(0xFFFFC107),
                  ),
                  const SizedBox(height: 12),
                ],

                // Sensor (nur wenn vorhanden)
                if (_hasSensorControl) ...[
                  _buildControlCard(
                    icon: Icons.sensors_rounded,
                    title: AppLocalizations.of(context).sensor,
                    subtitle: _sensorOn
                        ? AppLocalizations.of(context).active
                        : AppLocalizations.of(context).inactive,
                    isOn: _sensorOn,
                    connected: connected,
                    onToggle: (v) async {
                      await _toggleSensor(v);
                      sheetSetState(() {});
                    },
                    color: const Color(0xFF00BCD4),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_hasFan || _hasLight) ...[
                  ScheduleSection(
                    scheduleService: _scheduleService,
                    addr: widget.addr,
                    roomId: widget.roomId,
                    hasLight: _hasLight,
                    hasFan: _hasFan,
                  ),
                  const SizedBox(height: 12),
                ],

                // Wenn keine Controls verfügbar
                if (!_hasFan && !_hasLight && !_hasSensorControl)
                  Container(
                    padding: const EdgeInsets.all(40),
                    alignment: Alignment.center,
                    child: Column(
                      children: [
                        Icon(Icons.info_outline_rounded,
                            size: 48, color: Colors.grey),
                        const SizedBox(height: 12),
                        Text(AppLocalizations.of(context).noControlAvailable,
                            style: TextStyle(
                              color: Colors.grey,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            )),
                        const SizedBox(height: 4),
                        Text(AppLocalizations.of(context).onlySensorFunctions,
                            style: TextStyle(
                              color: Colors.grey.withOpacity(0.7),
                              fontSize: 12,
                            )),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVentilationCard() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = _ventRemainingSec > 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: isActive
            ? LinearGradient(
          colors: [
            const Color(0xFF00BCD4).withOpacity(0.15),
            const Color(0xFF00BCD4).withOpacity(0.05),
          ],
        )
            : null,
        color: isActive ? null : theme.cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isActive
              ? const Color(0xFF00BCD4).withOpacity(0.4)
              : (isDark ? Colors.white10 : Colors.black.withOpacity(0.05)),
          width: isActive ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF00BCD4).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.timer_rounded,
                    color: Color(0xFF00BCD4), size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(AppLocalizations.of(context).ventilationTitle,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              if (isActive)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00BCD4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _formatRemainingTime(_ventRemainingSec),
                    style: const TextStyle(
                      color: Colors.black,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isActive
                ? AppLocalizations.of(context).ventilationDescriptionActive
                : AppLocalizations.of(context).ventilationDescriptionInactive,
            style: TextStyle(
              fontSize: 12,
              color: (isDark ? Colors.white : Colors.black).withOpacity(0.6),
            ),
          ),
          const SizedBox(height: 14),
          if (isActive)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _cancelVentilation,
                icon: const Icon(Icons.stop_rounded, size: 18),
                label: Text(AppLocalizations.of(context).cancel),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF5350),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            )
          else
            Row(
              children: [
                Expanded(child: _ventButton(10, "10 Min")),
                const SizedBox(width: 8),
                Expanded(child: _ventButton(20, "20 Min")),
                const SizedBox(width: 8),
                Expanded(child: _ventButton(30, "30 Min")),
              ],
            ),
        ],
      ),
    );
  }

  Widget _ventButton(int minutes, String label) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ElevatedButton(
      onPressed: widget.bleService.isConnected
          ? () => _startVentilation(minutes)
          : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF00BCD4).withOpacity(0.15),
        foregroundColor: const Color(0xFF00BCD4),
        disabledBackgroundColor:
        (isDark ? Colors.white : Colors.black).withOpacity(0.05),
        elevation: 0,
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: Text(label,
          style: const TextStyle(fontWeight: FontWeight.w600)),
    );
  }

  String _formatRemainingTime(int sec) {
    final m = (sec / 60).floor();
    final s = sec % 60;
    return "${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}";
  }

  Widget _buildControlCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isOn,
    required bool connected,
    required Function(bool) onToggle,
    required Color color,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        // Einziger Trigger für den Toggle. Der Switch unten ist
        // rein visuell (kein eigener onChanged) damit ein Tap
        // direkt auf den Switch nicht zusätzlich auslöst.
        onTap: connected
            ? () {
          HapticFeedback.lightImpact();
          onToggle(!isOn);
        }
            : null,
        borderRadius: BorderRadius.circular(24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: isOn
                ? LinearGradient(
              colors: [color.withOpacity(0.2), color.withOpacity(0.05)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            )
                : null,
            color: isOn ? null : theme.cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isOn
                  ? color.withOpacity(0.5)
                  : (isDark ? Colors.white10 : Colors.black.withOpacity(0.05)),
              width: isOn ? 2 : 1,
            ),
            boxShadow: isOn
                ? [
              BoxShadow(
                color: color.withOpacity(0.15),
                blurRadius: 15,
                offset: const Offset(0, 8),
              ),
            ]
                : null,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: isOn ? color : Colors.grey.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: isOn
                      ? [
                    BoxShadow(
                      color: color.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ]
                      : null,
                ),
                child: Icon(
                  isOn ? Icons.power_settings_new_rounded : icon,
                  // isDark-bewusst statt hartem Colors.black, damit
                  // das Icon bei jeder Akzentfarbe und in beiden
                  // Modi lesbar bleibt.
                  color: isOn
                      ? (isDark ? Colors.black87 : Colors.black)
                      : Colors.grey,
                  size: 26,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: (isDark ? Colors.white : Colors.black)
                            .withOpacity(0.5),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              // Rein visueller Status-Indikator. IgnorePointer
              // verhindert, dass der Switch selbst Touch-Events
              // abfängt — alle Taps gehen an den InkWell der Kachel.
              IgnorePointer(
                child: Switch.adaptive(
                  value: isOn,
                  onChanged: null,
                  activeColor: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // HILFSFUNKTIONEN
  // ═══════════════════════════════════════════════════════

  Color _co2Color(int? co2) {
    if (co2 == null) return Colors.grey;
    if (co2 >= 2000) return const Color(0xFFEF5350);
    if (co2 >= 1200) return const Color(0xFFFF9800);
    if (co2 >= 800) return const Color(0xFFFFC107);
    return const Color(0xFF4CAF50);
  }

  String _co2QualityTitle(int? co2) {
    if (co2 == null) return AppLocalizations.of(context).noData;
    if (co2 >= 2000) return AppLocalizations.of(context).critical;
    if (co2 >= 1200) return AppLocalizations.of(context).poor;
    if (co2 >= 800) return AppLocalizations.of(context).moderate;
    return AppLocalizations.of(context).good;
  }

  String _co2QualitySub(int? co2) {
    if (co2 == null) return AppLocalizations.of(context).waitingForData;
    if (co2 >= 2000) return AppLocalizations.of(context).immediateVentilation;
    if (co2 >= 1200) return AppLocalizations.of(context).windowOpenRecommended;
    if (co2 >= 800) return AppLocalizations.of(context).pleaseVentilate;
    return AppLocalizations.of(context).allValuesGreen;
  }

  double _co2Fraction(int? co2) {
    if (co2 == null) return 0;
    return (co2 / 2000).clamp(0.0, 1.0);
  }

  String _tempStatus(double? t) {
    if (t == null) return "--";
    if (t > 28) return AppLocalizations.of(context).warm;
    if (t < 18) return AppLocalizations.of(context).cold;
    return AppLocalizations.of(context).comfort;
  }

  Color _tempStatusColor(double? t) {
    if (t == null) return Colors.grey;
    if (t > 28) return const Color(0xFFFF9800);
    if (t < 18) return const Color(0xFF64B5F6);
    return const Color(0xFF4CAF50);
  }

  String _humStatus(int? h) {
    if (h == null) return "--";
    if (h > 70) return AppLocalizations.of(context).tooHumid;
    if (h < 30) return AppLocalizations.of(context).tooDry;
    return AppLocalizations.of(context).optimal;
  }

  Color _humStatusColor(int? h) {
    if (h == null) return Colors.grey;
    if (h > 70 || h < 30) return const Color(0xFFFF9800);
    return const Color(0xFF2196F3);
  }

  void _showBluetoothDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(AppLocalizations.of(context).bluetoothRequired,
            style: TextStyle(color: isDark ? Colors.white : Colors.black)),
        content: Text(
          AppLocalizations.of(context).activateBluetooth,
          style: TextStyle(
              color: (isDark ? Colors.white : Colors.black).withOpacity(0.5)),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _btDialogShown = false;
            },
            child: Text(AppLocalizations.of(context).okUnderstood,
                style: const TextStyle(color: Color(0xFF00BCD4))),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // CHART DATA
  // ═══════════════════════════════════════════════════════

  List<FlSpot> _getChartSpots() {
    Duration range;
    switch (_chartPeriod) {
      case ChartPeriod.hour1:
        range = const Duration(hours: 1);
        break;
      case ChartPeriod.hour24:
        range = const Duration(hours: 24);
        break;
      case ChartPeriod.week1:
        range = const Duration(days: 7);
        break;
    }

    final samples = RoomHistoryService.getRecentSamples(
      widget.roomId,
      timeRange: range,
    );

    if (samples.isEmpty) return [];

    final start = samples.first["timestamp"] as DateTime;
    return samples.map((s) {
      final sec = (s["timestamp"] as DateTime)
          .difference(start)
          .inMilliseconds /
          1000.0;
      double val = 0;
      switch (_chartMetric) {
        case ChartMetric.temperature:
          val = (s["temperature"] as num).toDouble();
          break;
        case ChartMetric.humidity:
          val = (s["humidity"] as num).toDouble();
          break;
        case ChartMetric.co2:
          val = (s["co2"] as num).toDouble();
          break;
      }
      return FlSpot(sec, val);
    }).toList();
  }

  Color _chartColor() {
    switch (_chartMetric) {
      case ChartMetric.temperature:
        return const Color(0xFFFF9800);
      case ChartMetric.humidity:
        return const Color(0xFF2196F3);
      case ChartMetric.co2:
        return _co2Color(_co2);
    }
  }

  String _chartUnit() {
    switch (_chartMetric) {
      case ChartMetric.temperature:
        return "°C";
      case ChartMetric.humidity:
        return "%";
      case ChartMetric.co2:
        return "ppm";
    }
  }

  // ═══════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final connected = widget.bleService.isConnected;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        leading: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(
            margin: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.cardColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05)),
            ),
            child: Icon(Icons.arrow_back_ios_new_rounded,
                color: isDark ? Colors.white : Colors.black, size: 18),
          ),
        ),
        title: Text(widget.roomName,
            style: TextStyle(
                color: isDark ? Colors.white : Colors.black,
                fontSize: 20,
                fontWeight: FontWeight.w700)),
        centerTitle: false,
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: connected
                  ? const Color(0xFF4CAF50).withOpacity(0.1)
                  : theme.cardColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: connected
                    ? const Color(0xFF4CAF50).withOpacity(0.3)
                    : (isDark ? Colors.white10 : Colors.black.withOpacity(0.05)),
              ),
            ),
            child: Row(children: [
              AnimatedBuilder(
                animation: _pulseCtrl,
                builder: (_, __) => Container(
                  width: 6 + (connected ? _pulseCtrl.value * 2 : 0),
                  height: 6 + (connected ? _pulseCtrl.value * 2 : 0),
                  decoration: BoxDecoration(
                    color: connected
                        ? const Color(0xFF4CAF50)
                        : Colors.grey,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                connected ? l10n.connected : l10n.disconnected,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: connected ? const Color(0xFF4CAF50) : Colors.grey,
                ),
              ),
            ]),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_showSensorData) ...[
              if (_sensorOn) ...[
                // ─── LIVE CHIPS ───
                Row(children: [
                  _LiveChip(
                    icon: Icons.thermostat_rounded,
                    value: "${_temp?.toStringAsFixed(1) ?? '--'}°",
                    label: l10n.temperature,
                    color: const Color(0xFFFFB74D),
                  ),
                  const SizedBox(width: 8),
                  _LiveChip(
                    icon: Icons.water_drop_rounded,
                    value: "${_hum ?? '--'}%",
                    label: l10n.humidity,
                    color: const Color(0xFF64B5F6),
                  ),
                  const SizedBox(width: 8),
                  _LiveChip(
                    icon: Icons.air_rounded,
                    value: "${_co2 ?? '--'}",
                    label: "ppm CO₂",
                    color: _co2Color(_co2),
                  ),
                ]),

                const SizedBox(height: 12),

                // ─── QUALITY BANNER ───
                _QualityBanner(
                  co2: _co2,
                  title: _co2QualityTitle(_co2),
                  subtitle: _co2QualitySub(_co2),
                  color: _co2Color(_co2),
                ),

                const SizedBox(height: 12),

                // ─── CO2 GAUGE ───
                _Co2GaugeCard(
                  co2: _co2,
                  fraction: _co2Fraction(_co2),
                  animation: _gaugeAnim,
                  color: _co2Color(_co2),
                ),

                const SizedBox(height: 12),

                // ─── DETAIL CARDS ───
                Row(children: [
                  Expanded(child: _DetailCard(
                    icon: Icons.thermostat_rounded,
                    iconBg: const Color(0xFFFF9800).withOpacity(0.1),
                    iconColor: const Color(0xFFFFB74D),
                    value: "${_temp?.toStringAsFixed(1) ?? '--'}°C",
                    label: l10n.temperature,
                    statusLabel: _tempStatus(_temp),
                    statusColor: _tempStatusColor(_temp),
                    barFraction: ((_temp ?? 0) / 40).clamp(0.0, 1.0),
                    barColor: const Color(0xFFFF9800),
                  )),
                  const SizedBox(width: 10),
                  Expanded(child: _DetailCard(
                    icon: Icons.water_drop_rounded,
                    iconBg: const Color(0xFF2196F3).withOpacity(0.1),
                    iconColor: const Color(0xFF64B5F6),
                    value: "${_hum ?? '--'}%",
                    label: l10n.humidity,
                    statusLabel: _humStatus(_hum),
                    statusColor: _humStatusColor(_hum),
                    barFraction: ((_hum ?? 0) / 100).clamp(0.0, 1.0),
                    barColor: const Color(0xFF2196F3),
                  )),
                ]),

                const SizedBox(height: 12),

                // ─── CHART SECTION ───
                _buildChartSection(),
              ] else
                _buildSensorDisabledBanner(),
            ],

            // ─── Aktive Stoßlüftung Hinweis ───
            if (_ventRemainingSec > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF00BCD4).withOpacity(0.15),
                      const Color(0xFF00BCD4).withOpacity(0.05),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF00BCD4).withOpacity(0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.timer_rounded,
                        color: Color(0xFF00BCD4), size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.ventilationActive,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              )),
                          Text(
                            l10n.fanStillRunning(_formatRemainingTime(_ventRemainingSec)),
                            style: TextStyle(
                              color: (isDark ? Colors.white : Colors.black)
                                  .withOpacity(0.6),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _cancelVentilation,
                      child: Text(l10n.stop,
                          style: const TextStyle(color: Color(0xFFEF5350))),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),

      // ═══════════════════════════════════════════════════
      // FAB für Steuerung (nur wenn Controls verfügbar)
      // ═══════════════════════════════════════════════════
      floatingActionButton: _hasAnyControl
          ? Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF00BCD4).withOpacity(0.3),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: FloatingActionButton.extended(
          onPressed: () {
            HapticFeedback.mediumImpact();
            _showControlSheet();
          },
          backgroundColor: const Color(0xFF00BCD4),
          foregroundColor: Colors.black,
          elevation: 0,
          icon: const Icon(Icons.tune_rounded),
          label: Text(
            l10n.control,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ),
      )
          : null,
    );
  }

  Widget _buildSensorDisabledBanner() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05)),
      ),
      child: Row(children: [
        Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
            color: Colors.grey.withOpacity(0.1),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.sensors_off_rounded,
              color: Colors.grey, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppLocalizations.of(context).sensorDisabled,
                style: TextStyle(
                    color: isDark ? Colors.white : Colors.black,
                    fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(AppLocalizations.of(context).noDataReceived,
                style: TextStyle(
                    color: (isDark ? Colors.white : Colors.black).withOpacity(0.5),
                    fontSize: 12)),
          ],
        )),
      ]),
    );
  }

  Widget _buildChartSection() {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final spots = _getChartSpots();
    final color = _chartColor();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l10n.history,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  )),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  "${spots.length} ${l10n.points}",
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Metric-Auswahl
          SegmentedButton<ChartMetric>(
            segments: [
              ButtonSegment(
                value: ChartMetric.temperature,
                icon: Icon(Icons.thermostat_rounded, size: 14),
                label: Text(l10n.temperature),
              ),
              ButtonSegment(
                value: ChartMetric.humidity,
                icon: Icon(Icons.water_drop_rounded, size: 14),
                label: Text(l10n.humidity),
              ),
              ButtonSegment(
                value: ChartMetric.co2,
                icon: Icon(Icons.air_rounded, size: 14),
                label: Text(l10n.co2Level),
              ),
            ],
            selected: {_chartMetric},
            onSelectionChanged: (v) => setState(() => _chartMetric = v.first),
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              textStyle: WidgetStateProperty.all(
                const TextStyle(fontSize: 11),
              ),
            ),
          ),
          const SizedBox(height: 8),

          // Period-Auswahl
          SegmentedButton<ChartPeriod>(
            segments: [
              ButtonSegment(value: ChartPeriod.hour1, label: Text("1h")),
              ButtonSegment(value: ChartPeriod.hour24, label: Text("24h")),
              ButtonSegment(value: ChartPeriod.week1, label: Text("7d")),
            ],
            selected: {_chartPeriod},
            onSelectionChanged: (v) => setState(() => _chartPeriod = v.first),
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              textStyle: WidgetStateProperty.all(
                const TextStyle(fontSize: 11),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Chart
          SizedBox(
            height: 200,
            child: spots.length < 2
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.show_chart_rounded,
                      color: Colors.grey.withOpacity(0.4), size: 48),
                  const SizedBox(height: 8),
                  Text(l10n.gatheringData,
                      style: TextStyle(
                        color: Colors.grey.withOpacity(0.6),
                        fontSize: 12,
                      )),
                ],
              ),
            )
                : LineChart(LineChartData(
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (v) => FlLine(
                  color: (isDark ? Colors.white : Colors.black)
                      .withOpacity(0.05),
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
                      "${v.toInt()}${_chartUnit()}",
                      style: TextStyle(
                        fontSize: 9,
                        color: (isDark ? Colors.white : Colors.black)
                            .withOpacity(0.4),
                      ),
                    ),
                  ),
                ),
                bottomTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false)),
              ),
              borderData: FlBorderData(show: false),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  curveSmoothness: 0.25,
                  color: color,
                  barWidth: 3,
                  isStrokeCapRound: true,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      colors: [
                        color.withOpacity(0.3),
                        color.withOpacity(0.0),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ],
            )),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
// HILFS-WIDGETS
// ═══════════════════════════════════════════════════════════

class _LiveChip extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;
  const _LiveChip({
    required this.icon, required this.value,
    required this.label, required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05)),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 10,
                offset: const Offset(0, 4))
          ],
        ),
        child: Column(children: [
          Container(
            width: 32, height: 32,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(height: 8),
          Text(value,
              style: TextStyle(
                  color: isDark ? Colors.white : Colors.black,
                  fontSize: 17,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(
                color: isDark ? Colors.grey[600] : Colors.grey[500],
                fontSize: 10,
              ),
              textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}

class _QualityBanner extends StatelessWidget {
  final int? co2;
  final String title;
  final String subtitle;
  final Color color;
  const _QualityBanner({
    required this.co2, required this.title,
    required this.subtitle, required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final now = TimeOfDay.now();
    final timeStr =
        "${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}";

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.25), width: 1.5),
      ),
      child: Row(children: [
        Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            co2 == null
                ? Icons.sensors_off_rounded
                : co2! >= 1200
                ? Icons.warning_amber_rounded
                : co2! >= 800
                ? Icons.info_outline_rounded
                : Icons.check_circle_outline_rounded,
            color: color, size: 22,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: TextStyle(
                    color: color, fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(subtitle,
                style: TextStyle(
                    color: color.withOpacity(0.65), fontSize: 12)),
          ],
        )),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(timeStr,
              style: TextStyle(
                  color: color.withOpacity(0.8),
                  fontSize: 11,
                  fontWeight: FontWeight.w500)),
        ),
      ]),
    );
  }
}

class _Co2GaugeCard extends StatelessWidget {
  final int? co2;
  final double fraction;
  final Animation<double> animation;
  final Color color;
  const _Co2GaugeCard({
    required this.co2, required this.fraction,
    required this.animation, required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05)),
      ),
      child: Column(children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(l10n.co2Level,
                style: TextStyle(
                    color: isDark ? Colors.white : Colors.black,
                    fontSize: 14,
                    fontWeight: FontWeight.w600)),
            Text(
              "${((fraction) * 100).toStringAsFixed(0)}% ${l10n.ofLimit}",
              style: TextStyle(
                  color: isDark ? Colors.grey[600] : Colors.grey[500],
                  fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 20),
        AnimatedBuilder(
          animation: animation,
          builder: (_, __) => SizedBox(
            height: 100,
            child: CustomPaint(
              painter: _ArcPainter(
                  fraction: fraction * animation.value,
                  color: color,
                  isDark: isDark),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        "${co2 ?? '--'}",
                        style: TextStyle(
                            color: isDark ? Colors.white : Colors.black,
                            fontSize: 32,
                            fontWeight: FontWeight.w600),
                      ),
                      Text("ppm",
                          style: TextStyle(
                              color: isDark ? Colors.grey[600] : Colors.grey[500],
                              fontSize: 12)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(flex: 4, child: _ZoneBar(color: const Color(0xFF4CAF50), label: l10n.good)),
          const SizedBox(width: 4),
          Expanded(flex: 3, child: _ZoneBar(color: const Color(0xFFFFC107), label: l10n.moderate)),
          const SizedBox(width: 4),
          Expanded(flex: 2, child: _ZoneBar(color: const Color(0xFFFF5722), label: l10n.poor)),
          const SizedBox(width: 4),
          Expanded(flex: 2, child: _ZoneBar(color: const Color(0xFFB71C1C), label: l10n.critical)),
        ]),
      ]),
    );
  }
}

class _ZoneBar extends StatelessWidget {
  final Color color;
  final String label;
  const _ZoneBar({required this.color, required this.label});
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
          height: 4,
          decoration: BoxDecoration(
              color: color, borderRadius: BorderRadius.circular(2))),
      const SizedBox(height: 5),
      Text(label,
          style: TextStyle(
              color: isDark ? Colors.grey[700] : Colors.grey[400], fontSize: 9)),
    ]);
  }
}

class _ArcPainter extends CustomPainter {
  final double fraction;
  final Color color;
  final bool isDark;
  _ArcPainter({required this.fraction, required this.color, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height - 10;
    final r = size.width * 0.44;

    final bgPaint = Paint()
      ..color = isDark
          ? Colors.white.withOpacity(0.05)
          : Colors.black.withOpacity(0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round;

    final fgPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r),
      math.pi, math.pi, false, bgPaint,
    );
    if (fraction > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: r),
        math.pi, math.pi * fraction, false, fgPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.fraction != fraction || old.color != color || old.isDark != isDark;
}

class _DetailCard extends StatelessWidget {
  final IconData icon;
  final Color iconBg, iconColor;
  final String value, label, statusLabel;
  final Color statusColor;
  final double barFraction;
  final Color barColor;

  const _DetailCard({
    required this.icon, required this.iconBg, required this.iconColor,
    required this.value, required this.label,
    required this.statusLabel, required this.statusColor,
    required this.barFraction, required this.barColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(
                  color: iconBg, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: iconColor, size: 16),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(statusLabel,
                  style: TextStyle(
                      color: statusColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w600)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(value,
            style: TextStyle(
                color: isDark ? Colors.white : Colors.black,
                fontSize: 26,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(label,
            style: TextStyle(
                color: isDark ? Colors.grey[700] : Colors.grey[500],
                fontSize: 11)),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: barFraction,
            minHeight: 3,
            backgroundColor:
            isDark ? Colors.white10 : Colors.black.withOpacity(0.05),
            valueColor: AlwaysStoppedAnimation(barColor),
          ),
        ),
      ]),
    );
  }
}
