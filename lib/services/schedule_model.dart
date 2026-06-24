/// Datenmodell für einen Zeitplan-Eintrag.
///
/// Ein ScheduleEntry beschreibt: "Schalte <actions> für Raum <roomId>
/// (Node-Adresse <addr>) um <hour>:<minute> Uhr an den Tagen <weekdayMask>."
///
/// Ein Eintrag kann MEHRERE Aktionen gleichzeitig enthalten, z.B.
/// [lightOn, fanOn] = "Licht an + Lüfter an" als ein einziger Zeitplan,
/// der dem Nutzer als ein Eintrag angezeigt wird.
///
/// WICHTIG fürs Verständnis der Firmware-Anbindung:
/// Die Firmware (0xE5 SET_SCHEDULE) kennt nur EINE Aktion pro Flash-Slot.
/// Ein ScheduleEntry mit 2 Aktionen belegt deshalb intern 2 Firmware-Slots
/// (siehe ScheduleService.toCommandBytesList). Für den Nutzer ist das
/// unsichtbar - er sieht einen Eintrag, der beide Aktoren schaltet.
///
/// weekdayMask: Bit 0 = Montag, Bit 1 = Dienstag, ... Bit 6 = Sonntag
/// (kompatibel mit der Firmware-Seite, die dieselbe Bitmaske erwartet)

enum ScheduleAction {
  fanOn,
  fanOff,
  lightOn,
  lightOff;

  /// Numerischer Code, der 1:1 zur Firmware (0xE5 SET_SCHEDULE) passt.
  int get code {
    switch (this) {
      case ScheduleAction.fanOn:
        return 1;
      case ScheduleAction.fanOff:
        return 2;
      case ScheduleAction.lightOn:
        return 3;
      case ScheduleAction.lightOff:
        return 4;
    }
  }

  static ScheduleAction fromCode(int code) {
    switch (code) {
      case 1:
        return ScheduleAction.fanOn;
      case 2:
        return ScheduleAction.fanOff;
      case 3:
        return ScheduleAction.lightOn;
      case 4:
        return ScheduleAction.lightOff;
      default:
        throw ArgumentError('Unbekannter ScheduleAction-Code: $code');
    }
  }

  bool get isFan => this == ScheduleAction.fanOn || this == ScheduleAction.fanOff;
  bool get isLight => this == ScheduleAction.lightOn || this == ScheduleAction.lightOff;
  bool get isOn => this == ScheduleAction.fanOn || this == ScheduleAction.lightOn;

  /// Welcher "Aktor-Typ" das ist, unabhängig von an/aus - nützlich um
  /// zu prüfen ob z.B. schon eine Fan-Aktion in der Auswahl ist.
  String get deviceKey => isFan ? 'fan' : 'light';
}

class ScheduleEntry {
  /// Eindeutige lokale ID (für Hive-Key / UI-Liste). Nicht dasselbe wie der
  /// Firmware-Slot-Index. Alle Aktionen dieses Eintrags teilen sich diese
  /// ID - sie werden als Gruppe angelegt, getoggelt und gelöscht.
  final String id;

  final int addr;
  final int roomId;

  /// Mehrere Aktionen, die gleichzeitig zur selben Zeit ausgeführt werden.
  /// Max. eine Aktion pro Aktor-Typ macht Sinn (z.B. nicht fanOn UND fanOff
  /// im selben Eintrag) - das stellt die UI sicher, nicht dieses Model.
  final List<ScheduleAction> actions;

  final int hour;   // 0-23
  final int minute; // 0-59

  /// Bitmaske Mo..So, Bit0=Montag ... Bit6=Sonntag
  final int weekdayMask;

  final bool enabled;

  /// Firmware-Slot-Index PRO AKTION, gleiche Reihenfolge wie [actions].
  /// -1 an der jeweiligen Position = diese Aktion ist noch nicht an die
  /// Firmware gesendet worden / nur lokal gespeichert.
  final List<int> firmwareSlots;

  const ScheduleEntry({
    required this.id,
    required this.addr,
    required this.roomId,
    required this.actions,
    required this.hour,
    required this.minute,
    required this.weekdayMask,
    this.enabled = true,
    this.firmwareSlots = const [],
  });

  ScheduleEntry copyWith({
    int? addr,
    int? roomId,
    List<ScheduleAction>? actions,
    int? hour,
    int? minute,
    int? weekdayMask,
    bool? enabled,
    List<int>? firmwareSlots,
  }) {
    return ScheduleEntry(
      id: id,
      addr: addr ?? this.addr,
      roomId: roomId ?? this.roomId,
      actions: actions ?? this.actions,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      weekdayMask: weekdayMask ?? this.weekdayMask,
      enabled: enabled ?? this.enabled,
      firmwareSlots: firmwareSlots ?? this.firmwareSlots,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'addr': addr,
    'roomId': roomId,
    'actions': actions.map((a) => a.code).toList(),
    'hour': hour,
    'minute': minute,
    'weekdayMask': weekdayMask,
    'enabled': enabled,
    'firmwareSlots': firmwareSlots,
  };

  factory ScheduleEntry.fromMap(Map map) {
    // Abwärtskompatibel: alte Einträge hatten ein einzelnes 'action'-Feld
    // statt 'actions'. Falls vorhanden, in eine Liste mit einem Element
    // umwandeln, damit bereits gespeicherte Zeitpläne nicht verloren gehen.
    List<ScheduleAction> parsedActions;
    if (map.containsKey('actions')) {
      parsedActions = List<int>.from(map['actions'] as List)
          .map((c) => ScheduleAction.fromCode(c))
          .toList();
    } else if (map.containsKey('action')) {
      parsedActions = [ScheduleAction.fromCode(map['action'] as int)];
    } else {
      parsedActions = [];
    }

    List<int> parsedSlots;
    if (map.containsKey('firmwareSlots')) {
      parsedSlots = List<int>.from(map['firmwareSlots'] as List);
    } else if (map.containsKey('firmwareSlot')) {
      parsedSlots = [map['firmwareSlot'] as int? ?? -1];
    } else {
      parsedSlots = List.filled(parsedActions.length, -1);
    }

    return ScheduleEntry(
      id: map['id'] as String,
      addr: map['addr'] as int,
      roomId: map['roomId'] as int,
      actions: parsedActions,
      hour: map['hour'] as int,
      minute: map['minute'] as int,
      weekdayMask: map['weekdayMask'] as int,
      enabled: map['enabled'] as bool? ?? true,
      firmwareSlots: parsedSlots,
    );
  }

  /// Kurze, lesbare Zeit-Anzeige, z.B. "18:00"
  String get timeLabel =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// Lesbare Wochentags-Anzeige, z.B. "Mo-Fr" / "Täglich" / "Sa, So"
  String weekdayLabel(List<String> shortNames) {
    // shortNames erwartet Länge 7, Index 0=Montag ... 6=Sonntag
    final selected = <int>[];
    for (int i = 0; i < 7; i++) {
      if (weekdayMask & (1 << i) != 0) selected.add(i);
    }
    if (selected.length == 7) return 'Täglich';
    if (selected.isEmpty) return '–';

    final isWeekdays = selected.length == 5 &&
        selected.every((d) => d <= 4);
    if (isWeekdays) return 'Mo–Fr';

    final isWeekend = selected.length == 2 &&
        selected.contains(5) &&
        selected.contains(6);
    if (isWeekend) return 'Sa, So';

    return selected.map((d) => shortNames[d]).join(', ');
  }

  /// Die 8 Bytes für den GATT-Befehl 0xE5 SET_SCHEDULE für EINE der
  /// Aktionen dieses Eintrags, OHNE den führenden Opcode (den fügt der
  /// Sendecode hinzu).
  /// Format: [slotIdx][addrH][addrL][roomId][actionCode][hour][minute][weekdayMask]
  List<int> toCommandBytesFor(ScheduleAction action, int slotIdx) => [
    slotIdx & 0xFF,
    (addr >> 8) & 0xFF,
    addr & 0xFF,
    roomId & 0xFF,
    action.code & 0xFF,
    hour & 0xFF,
    minute & 0xFF,
    weekdayMask & 0xFF,
  ];
}

/// Hilfsfunktionen für Wochentags-Bitmasken.
class WeekdayMask {
  static const int monday = 1 << 0;
  static const int tuesday = 1 << 1;
  static const int wednesday = 1 << 2;
  static const int thursday = 1 << 3;
  static const int friday = 1 << 4;
  static const int saturday = 1 << 5;
  static const int sunday = 1 << 6;

  static const int daily = 0x7F; // alle 7 Bits
  static const int weekdays = monday | tuesday | wednesday | thursday | friday;
  static const int weekend = saturday | sunday;

  static const List<String> germanShort = [
    'Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'
  ];
}