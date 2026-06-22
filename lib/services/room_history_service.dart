import 'package:hive/hive.dart';

class RoomHistoryService {
  static const int maxSamplesPerRoom = 1440; // 24h bei 1/min

  /// Fügt einen neuen Sensor-Sample hinzu
  static void addSample(int roomId, double temp, int hum, int co2) {
    try {
      final box = Hive.box('sensor_cache');
      box.add({
        "roomId": roomId,
        "timestamp": DateTime.now().toIso8601String(),
        "temperature": temp,
        "humidity": hum,
        "co2": co2,
      });

      // Cleanup: Alte Daten löschen wenn mehr als 24h alt
      final cutoff = DateTime.now().subtract(const Duration(hours: 24));
      final keysToDelete = <dynamic>[];

      for (var i = 0; i < box.length; i++) {
        final entry = box.getAt(i);
        if (entry == null) continue;
        try {
          final ts = DateTime.parse(entry["timestamp"]);
          if (ts.isBefore(cutoff)) {
            keysToDelete.add(box.keyAt(i));
          }
        } catch (_) {}
      }

      for (final key in keysToDelete) {
        box.delete(key);
      }
    } catch (e) {
      // Fehler ignorieren
    }
  }

  /// Holt die letzten N Samples für einen Raum
  static List<Map<String, dynamic>> getRecentSamples(
      int roomId, {
        Duration timeRange = const Duration(hours: 24),
      }) {
    try {
      final box = Hive.box('sensor_cache');
      final cutoff = DateTime.now().subtract(timeRange);
      final samples = <Map<String, dynamic>>[];

      for (var entry in box.values) {
        if (entry == null) continue;
        try {
          final entryRoomId = (entry["roomId"] as num?)?.toInt() ?? 0;
          if (entryRoomId != roomId) continue;

          final ts = DateTime.parse(entry["timestamp"]);
          if (ts.isBefore(cutoff)) continue;

          samples.add({
            "timestamp": ts,
            "temperature": (entry["temperature"] as num).toDouble(),
            "humidity": (entry["humidity"] as num).toInt(),
            "co2": (entry["co2"] as num).toInt(),
          });
        } catch (_) {}
      }

      samples.sort((a, b) =>
          (a["timestamp"] as DateTime).compareTo(b["timestamp"] as DateTime));

      return samples;
    } catch (e) {
      return [];
    }
  }

  /// Berechnet Durchschnittswerte für einen Raum
  static Map<String, double> getAverages(int roomId, {
    Duration timeRange = const Duration(hours: 24),
  }) {
    final samples = getRecentSamples(roomId, timeRange: timeRange);
    if (samples.isEmpty) return {};

    double tempSum = 0, humSum = 0, co2Sum = 0;
    for (final s in samples) {
      tempSum += s["temperature"];
      humSum += s["humidity"];
      co2Sum += s["co2"];
    }

    return {
      "temperature": tempSum / samples.length,
      "humidity": humSum / samples.length,
      "co2": co2Sum / samples.length,
    };
  }

  /// Min/Max-Werte für einen Raum
  static Map<String, Map<String, num>> getMinMax(int roomId, {
    Duration timeRange = const Duration(hours: 24),
  }) {
    final samples = getRecentSamples(roomId, timeRange: timeRange);
    if (samples.isEmpty) return {};

    double tMin = samples.first["temperature"];
    double tMax = tMin;
    int hMin = samples.first["humidity"];
    int hMax = hMin;
    int cMin = samples.first["co2"];
    int cMax = cMin;

    for (final s in samples) {
      if (s["temperature"] < tMin) tMin = s["temperature"];
      if (s["temperature"] > tMax) tMax = s["temperature"];
      if (s["humidity"] < hMin) hMin = s["humidity"];
      if (s["humidity"] > hMax) hMax = s["humidity"];
      if (s["co2"] < cMin) cMin = s["co2"];
      if (s["co2"] > cMax) cMax = s["co2"];
    }

    return {
      "temperature": {"min": tMin, "max": tMax},
      "humidity": {"min": hMin, "max": hMax},
      "co2": {"min": cMin, "max": cMax},
    };
  }
}