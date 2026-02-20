import 'dart:async';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../services/ble_service.dart';
//import 'log_screen.dart';
import 'csv_files_screen.dart';
bool _lcdEnabled = false;



class DashboardScreen extends StatefulWidget {
  final BleService bleService;
  const DashboardScreen({super.key, required this.bleService});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _loggingEnabled = false;
  int _selectedInterval = 2;
  StreamSubscription? _dataSub;

  final List<FlSpot> _tempSpots = [];
  final List<FlSpot> _humSpots = [];

  double _x = 0;

  double? _lastTemp;
  int? _lastHum;

  bool _isBusy = false;

  static const int _maxPoints = 60;

  bool get _isConnected => widget.bleService.connectedDevice != null;

  @override
  void initState() {
    super.initState();

    _dataSub = widget.bleService.dataStream.listen((data) {
      final t = (data["temperature"] as num?)?.toDouble();
      final h = (data["humidity"] as num?)?.toInt();

      if (t == null || h == null) return;

      if (!mounted) return;
      setState(() {
        _lastTemp = t;
        _lastHum = h;

        _tempSpots.add(FlSpot(_x, t));
        _humSpots.add(FlSpot(_x, h.toDouble()));
        _x += 1;

        if (_tempSpots.length > _maxPoints) _tempSpots.removeAt(0);
        if (_humSpots.length > _maxPoints) _humSpots.removeAt(0);
      });
    });
  }

  @override
  void dispose() {
    _dataSub?.cancel();
    super.dispose();
  }

  /* ===================== CONNECT ===================== */

  Future<void> _connect() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);

    try {
      _snack("🔍 Suche nach OMAR-GATEWAY...");

      await widget.bleService.startScan();
      await Future.delayed(const Duration(seconds: 4));
      await widget.bleService.stopScan();

      final results = FlutterBluePlus.lastScanResults;

      final devices = results.map((r) => r.device).toList();

      final gateway = devices.where((d) {
        final name = (d.platformName.isNotEmpty) ? d.platformName : d.advName;
        return name == "OMAR-GATEWAY";
      }).toList();

      if (gateway.isEmpty) {
        _snack("❌ OMAR-GATEWAY nicht gefunden");
        return;
      }

      await widget.bleService.connect(gateway.first);

      if (!mounted) return;
      setState(() {});
      _snack("✅ Verbunden");
    } catch (e) {
      _snack("❌ Connect Fehler: $e");
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _disconnect() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);

    try {
      await widget.bleService.disconnect();
      if (!mounted) return;
      setState(() {});
      _snack("🔌 Getrennt");
    } catch (e) {
      _snack("❌ Disconnect Fehler: $e");
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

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
      drawer: _buildDrawer(context),

      appBar: AppBar(
        title: const Text("BLE Mesh Dashboard"),
        actions: [
          if (_isBusy)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Center(
                child: SizedBox(width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            ),

          // 🔥 Bluetooth Icon IMMER sichtbar
          IconButton(
            tooltip: _isConnected ? "Trennen" : "Verbinden",
            icon: Icon(
              _isConnected ? Icons.bluetooth_connected : Icons.bluetooth,
              size: 28,
              color: _isConnected ? Colors.greenAccent : Colors.white,
            ),
            onPressed: _isBusy ? null : (_isConnected ? _disconnect : _connect),
          ),
          const SizedBox(width: 6),
        ],
      ),


      body: CustomScrollView(
        slivers: [

          /// 🔹 FIXER HEADER BEREICH
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _statusCard(),
                  const SizedBox(height: 12),
                  _liveHeader(),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),

          /// 🔹 SCROLLBARE GRAPHS
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList(
              delegate: SliverChildListDelegate(
                [
                  HistoryCard(
                    title: "Temperature",
                    unit: "°C",
                    spots: _tempSpots,
                    lineColor: Colors.orange,
                  ),
                  const SizedBox(height: 20),
                  HistoryCard(
                    title: "Air Humidity",
                    unit: "%",
                    spots: _humSpots,
                    lineColor: Colors.blue,
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),

    );
  }

  /* ===================== WIDGETS ===================== */
  Widget _statusCard() {
    final bool loggingActive = widget.bleService.isLoggingActive;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _isConnected ? Colors.green : Colors.red),
        color: _isConnected
            ? Colors.green.withValues(alpha: 0.08)

            : Colors.red.withOpacity(0.08),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [

          /// 🔌 Verbindung Status
          Row(
            children: [
              Icon(
                _isConnected ? Icons.check_circle : Icons.cancel,
                color: _isConnected ? Colors.green : Colors.red,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _isConnected
                      ? "Gateway verbunden"
                      : "Nicht verbunden",
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              TextButton(
                onPressed:
                _isBusy ? null : (_isConnected ? _disconnect : _connect),
                child: Text(_isConnected ? "Trennen" : "Verbinden"),
              ),
            ],
          ),

          const SizedBox(height: 10),

          /// 🔥 LOGGING STATUS ANIMATION
          if (_isConnected)
            Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 800),
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: loggingActive
                        ? Colors.green
                        : Colors.grey,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  loggingActive
                      ? "Logging aktiv (SD-Karte)"
                      : "Logging deaktiviert",
                  style: TextStyle(
                    color: loggingActive
                        ? Colors.green.shade700
                        : Colors.grey.shade600,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }


  Widget _liveHeader() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Temperatur: ${_lastTemp?.toStringAsFixed(1) ?? '--'} °C",
                  style: const TextStyle(fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.orange),
                ),
                const SizedBox(height: 6),
                Text(
                  "Luftfeuchte: ${_lastHum?.toString() ?? '--'} %",
                  style: const TextStyle(fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue),
                ),
              ],
            ),
            Icon(
              _isConnected ? Icons.sensors : Icons.sensors_off,
              size: 40,
              color: _isConnected ? Colors.green : Colors.grey,
            ),
          ],
        ),
      ),
    );
  }

  Widget _chartLegend() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _legendDot(color: Colors.orange, text: "Temp (°C)"),
        const SizedBox(width: 18),
        _legendDot(color: Colors.blue, text: "Hum (%)"),
      ],
    );
  }

  Widget _legendDot({required Color color, required String text}) {
    return Row(
      children: [
        Container(width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }



  Widget _buildDrawer(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(color: Colors.blue),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.settings_input_antenna,
                    color: Colors.white, size: 42),
                const SizedBox(height: 10),
                const Text(
                  "MESH CONTROL",
                  style: TextStyle(color: Colors.white, fontSize: 22),
                ),
                const SizedBox(height: 6),
                Text(
                  _isConnected
                      ? "Status: Verbunden"
                      : "Status: Nicht verbunden",
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),

          /// Dashboard
          ListTile(
            leading: const Icon(Icons.dashboard),
            title: const Text("Dashboard"),
            onTap: () => Navigator.pop(context),
          ),

          /// Logs anzeigen



          /// 📅 TÄGLICHE DATEIEN (NEU)
          ListTile(
            leading: const Icon(Icons.calendar_today),
            title: const Text("Tägliche CSV Dateien"),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(

                  builder: (_) => CsvFilesScreen(
                    bleService: widget.bleService,
                  ),


                ),
              );
            },
          ),

          const Divider(),

          /// 🔘 START / STOP LOGGING
          SwitchListTile(
            secondary: Icon(
              _loggingEnabled ? Icons.play_circle : Icons.stop_circle,
              color: _loggingEnabled ? Colors.green : Colors.red,
            ),
            title: const Text("Logging aktivieren"),
            value: _loggingEnabled,
            onChanged: !_isConnected
                ? null
                : (value) async {
              setState(() {
                _loggingEnabled = value;
              });
              await widget.bleService.setLogging(value);
            },
          ),

          /// ⏱ INTERVALL EINSTELLEN
          ListTile(
            leading: const Icon(Icons.timer),
            title: const Text("Messintervall (Minuten)"),
            subtitle: DropdownButton<int>(
              value: _selectedInterval,
              isExpanded: true,
              items: const [
                DropdownMenuItem(value: 1, child: Text("1 Minute")),
                DropdownMenuItem(value: 2, child: Text("2 Minuten")),
                DropdownMenuItem(value: 5, child: Text("5 Minuten")),
                DropdownMenuItem(value: 10, child: Text("10 Minuten")),
              ],
              onChanged: !_isConnected
                  ? null
                  : (val) async {
                if (val == null) return;

                setState(() {
                  _selectedInterval = val;
                });

                await widget.bleService.setLogInterval(val);
              },
            ),
          ),

          const Divider(),

          SwitchListTile(
            secondary: Icon(
              _lcdEnabled ? Icons.lightbulb : Icons.lightbulb_outline,
              color: _lcdEnabled ? Colors.orange : Colors.grey,
            ),
            title: const Text("LCD Anzeige"),
            value: _lcdEnabled,
            onChanged: !_isConnected
                ? null
                : (value) async {
              setState(() {
                _lcdEnabled = value;
              });

              await widget.bleService
                  .sendCommand([0xA1, value ? 0x01 : 0x00]);
            },
          ),




          const Divider(),

          /// Connect / Disconnect
          ListTile(
            leading:
            Icon(_isConnected ? Icons.link_off : Icons.link),
            title: Text(_isConnected
                ? "Gateway trennen"
                : "Gateway verbinden"),
            onTap: _isBusy
                ? null
                : () async {
              Navigator.pop(context);
              _isConnected
                  ? await _disconnect()
                  : await _connect();
            },
          ),
        ],
      ),
    );
  }
}

class HistoryCard extends StatelessWidget {
  final String title;
  final String unit;
  final List<FlSpot> spots;
  final Color lineColor;

  const HistoryCard({
    super.key,
    required this.title,
    required this.unit,
    required this.spots,
    required this.lineColor,
  });

  @override
  Widget build(BuildContext context) {

    double min = 0;
    double max = 0;
    double avg = 0;
    double latest = 0;

    if (spots.isNotEmpty) {
      min = spots.map((e) => e.y).reduce((a, b) => a < b ? a : b);
      max = spots.map((e) => e.y).reduce((a, b) => a > b ? a : b);
      avg = spots.map((e) => e.y).reduce((a, b) => a + b) / spots.length;
      latest = spots.last.y;
    }

    return Card(
      color: Colors.white,

      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [

            /// TITLE
            Text(
              "$title ($unit)",
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black,

              ),
            ),

            const SizedBox(height: 8),

            /// STATS
            Text(
              "Min: ${min.toStringAsFixed(2)}   "
                  "Max: ${max.toStringAsFixed(2)}   "
                  "Avg: ${avg.toStringAsFixed(2)}   "
                  "Latest: ${latest.toStringAsFixed(2)}",
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 13,
              ),
            ),

            const SizedBox(height: 18),

            /// GRAPH
        /// GRAPH
            const SizedBox(height: 18),

            /// GRAPH
            SizedBox(
              height: 180,
              child: LineChart(
                LineChartData(
                  minY: spots.isNotEmpty
                      ? spots.map((e) => e.y).reduce((a, b) => a < b ? a : b) - 2
                      : 0,
                  maxY: spots.isNotEmpty
                      ? spots.map((e) => e.y).reduce((a, b) => a > b ? a : b) + 2
                      : 100,
                  backgroundColor: Colors.white,
                  gridData: FlGridData(
                    show: true,
                    horizontalInterval: 2,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (value) {
                      return FlLine(
                        color: Colors.grey.withOpacity(0.2),
                        strokeWidth: 1,
                      );
                    },
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 40,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            value.toStringAsFixed(0),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.black87,
                            ),
                          );
                        },
                      ),
                    ),
                    bottomTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                  ),
                  borderData: FlBorderData(show: false),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: true,
                      color: lineColor,
                      barWidth: 3,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        color: lineColor.withOpacity(0.15),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
