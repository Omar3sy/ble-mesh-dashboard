import 'dart:async';
import 'package:hive/hive.dart';
import 'schedule_model.dart';
import 'ble_service.dart';

/// Verwaltung der Zeitpläne: lokale Speicherung (Hive) + Senden an die
/// Firmware über GATT (Opcode 0xE5 SET_SCHEDULE).
///
/// Ein ScheduleEntry kann mehrere Aktionen tragen (z.B. Licht AN + Lüfter
/// AN). Jede Aktion belegt einen eigenen Firmware-Slot - ein Eintrag mit
/// 2 Aktionen verbraucht also 2 der maxSchedulesPerNode Slots. Für den
/// Nutzer ist das unsichtbar: er sieht/verwaltet einen Eintrag, der intern
/// in mehrere Slot-Befehle aufgeteilt wird.
class ScheduleService {
  static const int maxSchedulesPerNode = 8;
  static const int cmdSetSchedule = 0xE5;
  static const int cmdDeleteSchedule = 0xE6;

  final BleService bleService;
  ScheduleService(this.bleService);

  Box get _box => Hive.box('schedules');

  /// Alle Zeitpläne für einen bestimmten Raum (addr+roomId).
  List<ScheduleEntry> getForRoom(int addr, int roomId) {
    final all = _loadAll();
    return all
        .where((s) => s.addr == addr && s.roomId == roomId)
        .toList()
      ..sort((a, b) {
        final t1 = a.hour * 60 + a.minute;
        final t2 = b.hour * 60 + b.minute;
        return t1.compareTo(t2);
      });
  }

  List<ScheduleEntry> _loadAll() {
    try {
      final data = _box.get('entries');
      if (data == null) return [];
      return List<Map>.from(data)
          .map((m) => ScheduleEntry.fromMap(m))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveAll(List<ScheduleEntry> entries) async {
    await _box.put('entries', entries.map((e) => e.toMap()).toList());
  }

  /// Wie viele Slots sind für eine Node (addr) gerade belegt - über alle
  /// Einträge und alle Aktionen pro Eintrag hinweg.
  Set<int> _usedSlots(int addr) {
    final used = <int>{};
    for (final entry in _loadAll().where((s) => s.addr == addr)) {
      for (final slot in entry.firmwareSlots) {
        if (slot >= 0) used.add(slot);
      }
    }
    return used;
  }

  /// Liefert [count] freie Slot-Indizes für eine Node, oder null wenn
  /// nicht genug frei sind.
  List<int>? _nextFreeSlots(int addr, int count) {
    final used = _usedSlots(addr);
    final free = <int>[];
    for (int i = 0; i < maxSchedulesPerNode && free.length < count; i++) {
      if (!used.contains(i)) free.add(i);
    }
    return free.length == count ? free : null;
  }

  /// Legt einen neuen Zeitplan an: lokal speichern + alle Aktionen an die
  /// Node senden. [actions] darf mehrere Einträge haben (z.B. Licht AN +
  /// Lüfter AN gleichzeitig). Gibt den gespeicherten Eintrag zurück, oder
  /// null wenn nicht genug freie Slots für alle Aktionen vorhanden sind.
  Future<ScheduleEntry?> addSchedule({
    required int addr,
    required int roomId,
    required List<ScheduleAction> actions,
    required int hour,
    required int minute,
    required int weekdayMask,
  }) async {
    if (actions.isEmpty) return null;

    final slots = _nextFreeSlots(addr, actions.length);
    if (slots == null) {
      return null; // nicht genug Slots frei
    }

    final entry = ScheduleEntry(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      addr: addr,
      roomId: roomId,
      actions: actions,
      hour: hour,
      minute: minute,
      weekdayMask: weekdayMask,
      enabled: true,
      firmwareSlots: slots,
    );

    final all = _loadAll()..add(entry);
    await _saveAll(all);
    await _sendToFirmware(entry);
    return entry;
  }

  /// Wie viele freie Slots eine Node aktuell noch hat - für die UI, um
  /// vorab zu wissen ob z.B. 2 Aktionen überhaupt noch reinpassen.
  int freeSlotCount(int addr) =>
      maxSchedulesPerNode - _usedSlots(addr).length;

  /// Aktualisiert einen bestehenden Zeitplan (z.B. Uhrzeit ändern,
  /// an/aus toggeln) und sendet alle Aktionen erneut an die Node.
  Future<void> updateSchedule(ScheduleEntry updated) async {
    final all = _loadAll();
    final idx = all.indexWhere((s) => s.id == updated.id);
    if (idx == -1) return;
    all[idx] = updated;
    await _saveAll(all);
    await _sendToFirmware(updated);
  }

  /// Löscht einen Zeitplan (alle seine Aktionen/Slots) lokal und auf
  /// der Node.
  Future<void> deleteSchedule(ScheduleEntry entry) async {
    final all = _loadAll()..removeWhere((s) => s.id == entry.id);
    await _saveAll(all);
    await _sendDeleteToFirmware(entry);
  }

  Future<void> _sendToFirmware(ScheduleEntry entry) async {
    for (int i = 0; i < entry.actions.length; i++) {
      final slot = i < entry.firmwareSlots.length ? entry.firmwareSlots[i] : -1;
      if (slot < 0) continue;
      final bytes = [
        cmdSetSchedule,
        ...entry.toCommandBytesFor(entry.actions[i], slot),
        entry.enabled ? 1 : 0,
      ];
      await bleService.sendCommand(bytes);
      // Kleine Pause zwischen mehreren Slot-Befehlen desselben Eintrags,
      // damit die Schreibqueue der Node nicht überrannt wird.
      if (entry.actions.length > 1) {
        await Future.delayed(const Duration(milliseconds: 120));
      }
    }
  }

  Future<void> _sendDeleteToFirmware(ScheduleEntry entry) async {
    for (final slot in entry.firmwareSlots) {
      if (slot < 0) continue;
      await bleService.sendCommand([
        cmdDeleteSchedule,
        (entry.addr >> 8) & 0xFF,
        entry.addr & 0xFF,
        slot & 0xFF,
      ]);
      if (entry.firmwareSlots.length > 1) {
        await Future.delayed(const Duration(milliseconds: 120));
      }
    }
  }

  /// Alle Zeitpläne für eine Node erneut an die Firmware senden -
  /// z.B. nach einem Reconnect, falls die Node neu gebootet wurde
  /// und ihre Slots verloren haben könnte (kein Flash-Persist o.ä.).
  Future<void> resyncForNode(int addr) async {
    final entries = _loadAll().where((s) => s.addr == addr);
    for (final e in entries) {
      await _sendToFirmware(e);
      await Future.delayed(const Duration(milliseconds: 150));
    }
  }
}