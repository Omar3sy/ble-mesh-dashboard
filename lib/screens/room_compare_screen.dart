import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/room_history_service.dart';
import 'room_model.dart';

enum ComparePeriod { hour1, hour6, hour24, week1 }

class RoomCompareScreen extends StatefulWidget {
  final List<Room> rooms;

  const RoomCompareScreen({super.key, required this.rooms});

  @override
  State<RoomCompareScreen> createState() => _RoomCompareScreenState();
}

class _RoomCompareScreenState extends State<RoomCompareScreen> {
  Room? _room1;
  Room? _room2;
  String _metric = "temperature"; // temperature, humidity, co2
  ComparePeriod _period = ComparePeriod.hour24;

  // Farben für die zwei Räume
  static const Color _color1 = Color(0xFF00BCD4); // Cyan
  static const Color _color2 = Color(0xFFFF9800); // Orange

  @override
  void initState() {
    super.initState();
    if (widget.rooms.isNotEmpty) _room1 = widget.rooms.first;
    if (widget.rooms.length > 1) _room2 = widget.rooms[1];
  }

  Duration _getDuration() {
    switch (_period) {
      case ComparePeriod.hour1:
        return const Duration(hours: 1);
      case ComparePeriod.hour6:
        return const Duration(hours: 6);
      case ComparePeriod.hour24:
        return const Duration(hours: 24);
      case ComparePeriod.week1:
        return const Duration(days: 7);
    }
  }

  String _unit() {
    if (_metric == "temperature") return "°C";
    if (_metric == "humidity") return "%";
    return "ppm";
  }

  String _metricLabel() {
    if (_metric == "temperature") return "Temperatur";
    if (_metric == "humidity") return "Luftfeuchtigkeit";
    return "CO₂";
  }

  IconData _metricIcon() {
    if (_metric == "temperature") return Icons.thermostat_rounded;
    if (_metric == "humidity") return Icons.water_drop_rounded;
    return Icons.air_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        title: Text("Räume vergleichen",
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black,
              fontWeight: FontWeight.w700,
              fontSize: 20,
            )),
        iconTheme: IconThemeData(color: isDark ? Colors.white : Colors.black),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ═══════════════════════════════════════════════════
          // RÄUME-AUSWAHL
          // ═══════════════════════════════════════════════════
          Row(
            children: [
              Expanded(
                child: _buildRoomSelector(
                  "Raum A",
                  _room1,
                  _color1,
                      (r) => setState(() => _room1 = r),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: theme.cardColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05),
                  ),
                ),
                child: Icon(Icons.compare_arrows_rounded,
                    color: isDark ? Colors.white54 : Colors.black45,
                    size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildRoomSelector(
                  "Raum B",
                  _room2,
                  _color2,
                      (r) => setState(() => _room2 = r),
                ),
              ),
            ],
          ),

          if (_room1 == null || _room2 == null) ...[
            const SizedBox(height: 40),
            Center(
              child: Column(
                children: [
                  Icon(Icons.compare_arrows_rounded,
                      size: 64, color: Colors.grey.withOpacity(0.3)),
                  const SizedBox(height: 12),
                  Text("Bitte beide Räume auswählen",
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 14,
                      )),
                ],
              ),
            ),
          ] else if (_room1 == _room2) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.orange.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded,
                      color: Colors.orange, size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      "Bitte zwei unterschiedliche Räume auswählen",
                      style: TextStyle(
                        color: Colors.orange[700],
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 20),

            // ═══════════════════════════════════════════════════
            // METRIK-AUSWAHL
            // ═══════════════════════════════════════════════════
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05),
                ),
              ),
              child: Row(
                children: [
                  _metricButton("temperature", Icons.thermostat_rounded, "Temperatur"),
                  _metricButton("humidity", Icons.water_drop_rounded, "Feuchte"),
                  _metricButton("co2", Icons.air_rounded, "CO₂"),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ═══════════════════════════════════════════════════
            // ZEITRAUM-AUSWAHL
            // ═══════════════════════════════════════════════════
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05),
                ),
              ),
              child: Row(
                children: [
                  _periodButton(ComparePeriod.hour1, "1h"),
                  _periodButton(ComparePeriod.hour6, "6h"),
                  _periodButton(ComparePeriod.hour24, "24h"),
                  _periodButton(ComparePeriod.week1, "7d"),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ═══════════════════════════════════════════════════
            // STATS-VERGLEICH
            // ═══════════════════════════════════════════════════
            _buildStatsComparison(),
            const SizedBox(height: 16),

            // ═══════════════════════════════════════════════════
            // CHART
            // ═══════════════════════════════════════════════════
            _buildChartCard(),
            const SizedBox(height: 16),

            // ═══════════════════════════════════════════════════
            // DETAIL-TABELLE
            // ═══════════════════════════════════════════════════
            _buildDetailsTable(),
          ],
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // RAUM-SELECTOR
  // ═══════════════════════════════════════════════════════════
  Widget _buildRoomSelector(
      String label,
      Room? selected,
      Color color,
      void Function(Room?) onSelect,
      ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withOpacity(0.3), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  )),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButton<Room>(
            value: selected,
            isExpanded: true,
            underline: const SizedBox(),
            dropdownColor: Theme.of(context).cardColor,
            icon: Icon(Icons.arrow_drop_down_rounded, color: color),
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
            items: widget.rooms
                .map((r) => DropdownMenuItem(
              value: r,
              child: Text(r.name, overflow: TextOverflow.ellipsis),
            ))
                .toList(),
            onChanged: onSelect,
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // METRIK & ZEITRAUM BUTTONS
  // ═══════════════════════════════════════════════════════════
  Widget _metricButton(String value, IconData icon, String label) {
    final isSelected = _metric == value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _metric = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF00BCD4) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  color: isSelected ? Colors.black : (isDark ? Colors.grey : Colors.grey[600]),
                  size: 16),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.black
                        : (isDark ? Colors.grey : Colors.grey[600]),
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _periodButton(ComparePeriod value, String label) {
    final isSelected = _period == value;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _period = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF00BCD4).withOpacity(0.15) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: isSelected
                ? Border.all(color: const Color(0xFF00BCD4).withOpacity(0.3))
                : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: isSelected
                    ? const Color(0xFF00BCD4)
                    : (isDark ? Colors.grey : Colors.grey[600]),
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // STATS-VERGLEICH
  // ═══════════════════════════════════════════════════════════
  Widget _buildStatsComparison() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final avg1 = RoomHistoryService.getAverages(_room1!.roomId, timeRange: _getDuration());
    final avg2 = RoomHistoryService.getAverages(_room2!.roomId, timeRange: _getDuration());

    final val1 = avg1[_metric] ?? 0;
    final val2 = avg2[_metric] ?? 0;
    final diff = val1 - val2;
    final unit = _unit();

    final hasData = avg1.isNotEmpty && avg2.isNotEmpty;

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
        children: [
          // Header
          Row(
            children: [
              Icon(_metricIcon(), color: const Color(0xFF00BCD4), size: 18),
              const SizedBox(width: 8),
              Text("Durchschnitt: ${_metricLabel()}",
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  )),
            ],
          ),
          const SizedBox(height: 16),

          if (!hasData)
            Container(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text("Keine Daten verfügbar",
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 13,
                    )),
              ),
            )
          else
            Row(
              children: [
                Expanded(child: _statBox(_room1!.name, val1, unit, _color1)),
                Container(
                  width: 80,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: diff.abs() < 0.1
                              ? Colors.grey.withOpacity(0.1)
                              : (diff > 0
                              ? const Color(0xFF4CAF50).withOpacity(0.1)
                              : const Color(0xFFFF9800).withOpacity(0.1)),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          diff.abs() < 0.1
                              ? Icons.drag_handle_rounded
                              : (diff > 0
                              ? Icons.trending_up_rounded
                              : Icons.trending_down_rounded),
                          color: diff.abs() < 0.1
                              ? Colors.grey
                              : (diff > 0
                              ? const Color(0xFF4CAF50)
                              : const Color(0xFFFF9800)),
                          size: 20,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "${diff > 0 ? '+' : ''}${diff.toStringAsFixed(_metric == 'co2' ? 0 : 1)}",
                        style: TextStyle(
                          color: diff.abs() < 0.1
                              ? Colors.grey
                              : (diff > 0
                              ? const Color(0xFF4CAF50)
                              : const Color(0xFFFF9800)),
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      Text(unit,
                          style: TextStyle(
                            color: Colors.grey,
                            fontSize: 9,
                          )),
                    ],
                  ),
                ),
                Expanded(child: _statBox(_room2!.name, val2, unit, _color2)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _statBox(String name, double value, String unit, Color color) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(height: 4),
        Text(name,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            )),
        const SizedBox(height: 6),
        Text(
          "${value.toStringAsFixed(_metric == 'co2' ? 0 : 1)}$unit",
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════
  // CHART CARD
  // ═══════════════════════════════════════════════════════════
  Widget _buildChartCard() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final samples1 = RoomHistoryService.getRecentSamples(
      _room1!.roomId,
      timeRange: _getDuration(),
    );
    final samples2 = RoomHistoryService.getRecentSamples(
      _room2!.roomId,
      timeRange: _getDuration(),
    );

    // Spots normalisieren — beide auf gleicher X-Achse
    final spots1 = _getSpots(samples1);
    final spots2 = _getSpots(samples2);

    // Y-Range berechnen für beide
    final allValues = [
      ...spots1.map((s) => s.y),
      ...spots2.map((s) => s.y),
    ];

    double minY = 0, maxY = 100;
    if (allValues.isNotEmpty) {
      minY = allValues.reduce((a, b) => a < b ? a : b);
      maxY = allValues.reduce((a, b) => a > b ? a : b);
      final padding = (maxY - minY) * 0.15;
      minY = (minY - padding).clamp(_metric == "co2" ? 0 : -100, double.infinity);
      maxY = maxY + padding;
      if (maxY - minY < 2) maxY = minY + 10;
    }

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
          // Header mit Legende
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("Verlauf",
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  )),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF00BCD4).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  "${samples1.length + samples2.length} Punkte",
                  style: const TextStyle(
                    color: Color(0xFF00BCD4),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Legende
          Row(
            children: [
              _legendItem(_color1, _room1!.name),
              const SizedBox(width: 20),
              _legendItem(_color2, _room2!.name),
            ],
          ),
          const SizedBox(height: 16),

          // Chart
          SizedBox(
            height: 240,
            child: spots1.isEmpty && spots2.isEmpty
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.show_chart_rounded,
                      size: 48,
                      color: Colors.grey.withOpacity(0.4)),
                  const SizedBox(height: 8),
                  Text("Keine Daten für diesen Zeitraum",
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 12,
                      )),
                ],
              ),
            )
                : LineChart(
              LineChartData(
                minY: minY,
                maxY: maxY,
                lineTouchData: LineTouchData(
                  enabled: true,
                  touchTooltipData: LineTouchTooltipData(
                    tooltipBgColor: isDark
                        ? const Color(0xFF1A1A1A)
                        : Colors.white,
                    tooltipBorder: BorderSide(
                      color: isDark ? Colors.white24 : Colors.black12,
                    ),
                    tooltipRoundedRadius: 12,
                    tooltipPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final isRoom1 = spot.barIndex == 0;
                        final color = isRoom1 ? _color1 : _color2;
                        final name = isRoom1 ? _room1!.name : _room2!.name;
                        return LineTooltipItem(
                          "$name\n",
                          TextStyle(
                            color: color,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                          children: [
                            TextSpan(
                              text: "${spot.y.toStringAsFixed(_metric == 'co2' ? 0 : 1)}${_unit()}",
                              style: TextStyle(
                                color: isDark ? Colors.white : Colors.black,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        );
                      }).toList();
                    },
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: true,
                  getDrawingHorizontalLine: (v) => FlLine(
                    color: (isDark ? Colors.white : Colors.black)
                        .withOpacity(0.05),
                    strokeWidth: 1,
                  ),
                  getDrawingVerticalLine: (v) => FlLine(
                    color: (isDark ? Colors.white : Colors.black)
                        .withOpacity(0.03),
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
                      reservedSize: 45,
                      getTitlesWidget: (v, m) => Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          "${v.toInt()}${_unit()}",
                          style: TextStyle(
                            fontSize: 9,
                            color: (isDark ? Colors.white : Colors.black)
                                .withOpacity(0.5),
                          ),
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 26,
                      interval: (spots1.isNotEmpty ? spots1.last.x :
                      spots2.isNotEmpty ? spots2.last.x : 100) / 4,
                      getTitlesWidget: (v, m) {
                        final dur = _getDuration();
                        String label;
                        if (dur.inDays >= 1) {
                          final hours = (v * dur.inHours / 100).toInt();
                          final days = (hours / 24).floor();
                          label = days >= 1 ? "${days}d" : "${hours}h";
                        } else {
                          final mins = (v * dur.inMinutes / 100).toInt();
                          label = mins < 60 ? "${mins}m" : "${(mins / 60).floor()}h";
                        }
                        return Text(label,
                            style: TextStyle(
                              fontSize: 9,
                              color: (isDark ? Colors.white : Colors.black)
                                  .withOpacity(0.5),
                            ));
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  // Raum 1 (Cyan)
                  if (spots1.isNotEmpty)
                    LineChartBarData(
                      spots: spots1,
                      isCurved: true,
                      curveSmoothness: 0.25,
                      color: _color1,
                      barWidth: 3,
                      isStrokeCapRound: true,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            _color1.withOpacity(0.25),
                            _color1.withOpacity(0.0),
                          ],
                        ),
                      ),
                    ),
                  // Raum 2 (Orange)
                  if (spots2.isNotEmpty)
                    LineChartBarData(
                      spots: spots2,
                      isCurved: true,
                      curveSmoothness: 0.25,
                      color: _color2,
                      barWidth: 3,
                      isStrokeCapRound: true,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            _color2.withOpacity(0.25),
                            _color2.withOpacity(0.0),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              "💡 Auf den Graphen tippen für Details",
              style: TextStyle(
                color: Colors.grey,
                fontSize: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendItem(Color color, String label) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(0.4),
                blurRadius: 6,
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  /// Normalisiert Daten auf X=0..100 für saubere Darstellung
  List<FlSpot> _getSpots(List<Map<String, dynamic>> samples) {
    if (samples.isEmpty) return [];
    if (samples.length == 1) {
      // Nur ein Punkt → bei 50 darstellen
      return [FlSpot(50, (samples.first[_metric] as num).toDouble())];
    }

    final start = samples.first["timestamp"] as DateTime;
    final end = samples.last["timestamp"] as DateTime;
    final totalMs = end.difference(start).inMilliseconds;

    if (totalMs == 0) return [];

    return samples.map((s) {
      final ts = s["timestamp"] as DateTime;
      final ms = ts.difference(start).inMilliseconds;
      final x = (ms / totalMs) * 100;
      final y = (s[_metric] as num).toDouble();
      return FlSpot(x, y);
    }).toList();
  }

  // ═══════════════════════════════════════════════════════════
  // DETAILS-TABELLE
  // ═══════════════════════════════════════════════════════════
  Widget _buildDetailsTable() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final minMax1 = RoomHistoryService.getMinMax(_room1!.roomId, timeRange: _getDuration());
    final minMax2 = RoomHistoryService.getMinMax(_room2!.roomId, timeRange: _getDuration());
    final avg1 = RoomHistoryService.getAverages(_room1!.roomId, timeRange: _getDuration());
    final avg2 = RoomHistoryService.getAverages(_room2!.roomId, timeRange: _getDuration());

    if (minMax1.isEmpty && minMax2.isEmpty) {
      return const SizedBox.shrink();
    }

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
            children: [
              Icon(Icons.analytics_rounded, color: const Color(0xFF00BCD4), size: 18),
              const SizedBox(width: 8),
              Text("Details",
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  )),
            ],
          ),
          const SizedBox(height: 12),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                const Expanded(flex: 2, child: SizedBox()),
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 8, height: 8,
                        decoration: BoxDecoration(color: _color1, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(_room1!.name,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _color1,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            )),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 8, height: 8,
                        decoration: BoxDecoration(color: _color2, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(_room2!.name,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _color2,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            )),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Rows
          _tableRow(
            "Durchschnitt",
            avg1.isEmpty ? "-" : "${avg1[_metric]!.toStringAsFixed(_metric == 'co2' ? 0 : 1)}${_unit()}",
            avg2.isEmpty ? "-" : "${avg2[_metric]!.toStringAsFixed(_metric == 'co2' ? 0 : 1)}${_unit()}",
          ),
          _tableRow(
            "Minimum",
            minMax1.isEmpty ? "-" : "${(minMax1[_metric]!["min"] as num).toStringAsFixed(_metric == 'co2' ? 0 : 1)}${_unit()}",
            minMax2.isEmpty ? "-" : "${(minMax2[_metric]!["min"] as num).toStringAsFixed(_metric == 'co2' ? 0 : 1)}${_unit()}",
          ),
          _tableRow(
            "Maximum",
            minMax1.isEmpty ? "-" : "${(minMax1[_metric]!["max"] as num).toStringAsFixed(_metric == 'co2' ? 0 : 1)}${_unit()}",
            minMax2.isEmpty ? "-" : "${(minMax2[_metric]!["max"] as num).toStringAsFixed(_metric == 'co2' ? 0 : 1)}${_unit()}",
          ),
          _tableRow(
            "Spannweite",
            minMax1.isEmpty
                ? "-"
                : "${((minMax1[_metric]!["max"] as num) - (minMax1[_metric]!["min"] as num)).toStringAsFixed(_metric == 'co2' ? 0 : 1)}${_unit()}",
            minMax2.isEmpty
                ? "-"
                : "${((minMax2[_metric]!["max"] as num) - (minMax2[_metric]!["min"] as num)).toStringAsFixed(_metric == 'co2' ? 0 : 1)}${_unit()}",
          ),
        ],
      ),
    );
  }

  Widget _tableRow(String label, String val1, String val2) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(label,
                style: TextStyle(
                  color: (isDark ? Colors.white : Colors.black).withOpacity(0.6),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                )),
          ),
          Expanded(
            child: Text(val1,
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                )),
          ),
          Expanded(
            child: Text(val2,
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                )),
          ),
        ],
      ),
    );
  }
}