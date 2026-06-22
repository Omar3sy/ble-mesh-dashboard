/// MeshSense Protocol Konstanten
///
/// Alle Befehle und Status-Codes zentral.
/// Bei Änderungen am Protokoll: nur HIER anpassen.
class MeshCmd {
  // ═══════════════════════════════════════════════════════
  // OUTGOING — Befehle App → Mesh → Node
  // ═══════════════════════════════════════════════════════

  /// Lüfter einschalten — Format: [0xA1, addrH, addrL, roomId]
  static const int fanOn  = 0xA1;

  /// Lüfter ausschalten — Format: [0xA2, addrH, addrL, roomId]
  static const int fanOff = 0xA2;

  /// Licht einschalten — Format: [0xA3, addrH, addrL, roomId]
  static const int lightOn  = 0xA3;

  /// Licht ausschalten — Format: [0xA4, addrH, addrL, roomId]
  static const int lightOff = 0xA4;

  /// Sensor-Forwarding aktivieren — Format: [0xA5, addrH, addrL, roomId]
  static const int sensorOn  = 0xA5;

  /// Sensor-Forwarding deaktivieren — Format: [0xA6, addrH, addrL, roomId]
  static const int sensorOff = 0xA6;

  /// Log-Interval setzen — Format: [0xB1, minutes]
  static const int logInterval = 0xB1;

  /// Logging aktivieren/deaktivieren — Format: [0xB2, 0x00/0x01]
  static const int logEnable = 0xB2;

  /// RTC synchronisieren — Format: [0xC1, year-2000, mon, day, hour, min]
  static const int rtcSync = 0xC1;

  /// Node Setup-Konfiguration — Format: [0xE0, addrH, addrL, room, type]
  static const int setupConfig = 0xE0;

  /// Factory Reset — Format: [0xE1, addrH, addrL, roomId]
  static const int factoryReset = 0xE1;

  // ═══════════════════════════════════════════════════════
  // INCOMING — Status-Bytes Node → Mesh → App
  // ═══════════════════════════════════════════════════════

  /// Sensor-Daten — Format: 9 oder 7 Bytes
  static const int statusSensorData = 0xF3;

  /// Lüfter Status — Format: [0xF4, addrH, addrL, roomId, state]
  static const int statusFan = 0xF4;

  /// Licht Status — Format: [0xF5, addrH, addrL, roomId, state]
  static const int statusLight = 0xF5;

  /// Sensor Enable Status — Format: [0xF6, addrH, addrL, roomId, state]
  static const int statusSensor = 0xF6;

  /// Factory Reset Bestätigung — Format: [0xF7, addrH, addrL, roomId, 0x01]
  static const int statusReset = 0xF7;

  // ═══════════════════════════════════════════════════════
  // FILE OPERATIONS
  // ═══════════════════════════════════════════════════════

  static const int fileList         = 0xD1;
  static const int fileReq          = 0xD2;
  static const int fileName         = 0xD3;
  static const int fileChunk        = 0xD4;
  static const int fileEnd          = 0xD5;
  static const int fileDel          = 0xD6;
  static const int fileDeleteResp   = 0xD7;
  static const int fileListEnd      = 0xD8;

  // ═══════════════════════════════════════════════════════
  // BROADCAST / WILDCARD
  // ═══════════════════════════════════════════════════════

  /// Broadcast-Adresse — alle Nodes hören
  static const int addrBroadcast = 0x0000;

  /// Room-Wildcard — alle Räume
  static const int roomAny = 0xFF;
}

/// Node Type Bitmaske
class NodeType {
  static const int sensor   = 0x01;
  static const int fan      = 0x02;
  static const int light    = 0x04;
  static const int display  = 0x08;
  static const int proxy    = 0x10;

  /// Helper: gibt lesbaren Namen zurück
  static String describe(int type) {
    final parts = <String>[];
    if (type & sensor != 0)  parts.add("Sensor");
    if (type & fan != 0)     parts.add("Lüfter");
    if (type & light != 0)   parts.add("Licht");
    if (type & display != 0) parts.add("Display");
    if (type & proxy != 0)   parts.add("Proxy");
    return parts.isEmpty ? "Unbekannt" : parts.join(" + ");
  }
}

/// BLE Characteristic UUIDs
class BleUuid {
  /// Write-Characteristic (App → Master)
  static const String write  = "ffe1";

  /// Notify-Characteristic (Master → App)
  static const String notify = "ffe4";
}