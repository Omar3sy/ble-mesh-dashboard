import 'package:flutter/foundation.dart';

/// Validiert Sensor-Daten vor der Anzeige.
/// Filtert physikalisch unmögliche oder offensichtlich kaputte Werte.
class SensorValidator {
  // ─── Plausibilitätsgrenzen ───
  static const double tempMin = -40.0;
  static const double tempMax = 80.0;

  static const int humMin = 0;
  static const int humMax = 100;

  static const int co2Min = 0;     // ✅ 0 erlauben wenn Sensor noch aufwärmt
  static const int co2Max = 5000;

  static const int roomIdMin = 0;
  static const int roomIdMax = 99;

  /// Validiert ein komplettes Sensor-Sample.
  /// Returns null wenn alle Werte plausibel.
  /// Returns Fehler-String wenn etwas falsch ist.
  static String? validateSample({
    required double temperature,
    required int humidity,
    required int co2,
    required int roomId,
  }) {
    if (!isValidTemperature(temperature)) {
      return "Temp $temperature°C außerhalb [$tempMin..$tempMax]";
    }
    if (!isValidHumidity(humidity)) {
      return "Humidity $humidity% außerhalb [$humMin..$humMax]";
    }
    if (!isValidCo2(co2)) {
      return "CO₂ $co2 ppm außerhalb [$co2Min..$co2Max]";
    }
    if (!isValidRoomId(roomId)) {
      return "Room ID $roomId außerhalb [$roomIdMin..$roomIdMax]";
    }
    return null;  // ✅ alles OK
  }

  static bool isValidTemperature(double t) {
    if (t.isNaN || t.isInfinite) return false;
    return t >= tempMin && t <= tempMax;
  }

  static bool isValidHumidity(int h) => h >= humMin && h <= humMax;

  static bool isValidCo2(int c) => c >= co2Min && c <= co2Max;

  static bool isValidRoomId(int r) => r >= roomIdMin && r <= roomIdMax;

  /// Validiert FAN-Status Byte (0 oder 1)
  static bool isValidBinaryState(int state) => state == 0 || state == 1;
}