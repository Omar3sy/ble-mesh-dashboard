import 'package:flutter/material.dart';
import '../services/schedule_model.dart';
import '../services/schedule_service.dart';

/// Zeitplan-Bereich für einen Raum: Button "Zeitplan", der die Liste
/// bestehender Einträge zeigt + Möglichkeit neue anzulegen.
///
/// Ein Eintrag kann mehrere Aktionen gleichzeitig enthalten (z.B.
/// "Licht an + Lüfter an, um 18:00, täglich").
///
/// Einsatz in room_detail_screen.dart, z.B. direkt unter den
/// Licht/Lüfter-Schaltern:
///
///   ScheduleSection(
///     scheduleService: widget.scheduleService,
///     addr: widget.nodeAddr,
///     roomId: widget.roomId,
///     hasLight: widget.hasLight,
///     hasFan: widget.hasFan,
///   ),
class ScheduleSection extends StatefulWidget {
  final ScheduleService scheduleService;
  final int addr;
  final int roomId;
  final bool hasLight;
  final bool hasFan;

  const ScheduleSection({
    super.key,
    required this.scheduleService,
    required this.addr,
    required this.roomId,
    this.hasLight = true,
    this.hasFan = true,
  });

  @override
  State<ScheduleSection> createState() => _ScheduleSectionState();
}

class _ScheduleSectionState extends State<ScheduleSection> {
  bool _expanded = false;
  List<ScheduleEntry> _entries = [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _entries = widget.scheduleService.getForRoom(widget.addr, widget.roomId);
    });
  }

  Future<void> _openAddDialog() async {
    final result = await showModalBottomSheet<ScheduleEntry>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ScheduleEditSheet(
        addr: widget.addr,
        roomId: widget.roomId,
        hasLight: widget.hasLight,
        hasFan: widget.hasFan,
        scheduleService: widget.scheduleService,
      ),
    );
    if (result != null) {
      _reload();
    }
  }

  Future<void> _toggleEnabled(ScheduleEntry entry) async {
    await widget.scheduleService.updateSchedule(
      entry.copyWith(enabled: !entry.enabled),
    );
    _reload();
  }

  Future<void> _delete(ScheduleEntry entry) async {
    await widget.scheduleService.deleteSchedule(entry);
    _reload();
  }

  static const Color _accent = Color(0xFF7C6FE0); // Indigo/Lila, passend zum bestehenden Link-Text

  IconData _iconFor(ScheduleAction action) {
    if (action.isFan) return Icons.air_rounded;
    return Icons.lightbulb_rounded;
  }

  String _actionLabel(ScheduleAction action) {
    switch (action) {
      case ScheduleAction.fanOn:
        return 'Lüfter an';
      case ScheduleAction.fanOff:
        return 'Lüfter aus';
      case ScheduleAction.lightOn:
        return 'Licht an';
      case ScheduleAction.lightOff:
        return 'Licht aus';
    }
  }

  /// Mehrere Aktionen kompakt zusammenfassen, z.B. "Licht an, Lüfter an"
  String _actionsLabel(List<ScheduleAction> actions) =>
      actions.map(_actionLabel).join(', ');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasEntries = _entries.isNotEmpty;
    final freeSlots = widget.scheduleService.freeSlotCount(widget.addr);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _expanded ? _accent.withValues(alpha: 0.06) : theme.cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _expanded
              ? _accent.withValues(alpha: 0.35)
              : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
          width: _expanded ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header (gleiches Layout wie _buildControlCard) ──
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: hasEntries
                        ? _accent.withValues(alpha: 0.2)
                        : Colors.grey.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.schedule_rounded,
                    color: hasEntries ? _accent : Colors.grey,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Zeitplan',
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasEntries
                            ? '${_entries.length} Zeitplan${_entries.length == 1 ? '' : 'e'}'
                            : 'Keine Zeitpläne eingerichtet',
                        style: TextStyle(
                          color: hasEntries
                              ? _accent
                              : (isDark ? Colors.white : Colors.black)
                              .withValues(alpha: 0.5),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: _expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: Icon(
                    Icons.expand_more_rounded,
                    color: (isDark ? Colors.white : Colors.black)
                        .withValues(alpha: 0.4),
                  ),
                ),
              ],
            ),
          ),

          // ── Aufklappbarer Bereich ──
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            child: !_expanded
                ? const SizedBox(width: double.infinity, height: 0)
                : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),
                if (!hasEntries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'Noch keine Zeitpläne für diesen Raum.',
                      style: TextStyle(
                        color: (isDark ? Colors.white : Colors.black)
                            .withValues(alpha: 0.5),
                        fontSize: 12,
                      ),
                    ),
                  )
                else
                  Column(
                    children: _entries
                        .map((e) => _buildEntryRow(e, isDark))
                        .toList(),
                  ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: freeSlots < 1 ? null : _openAddDialog,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(
                      freeSlots < 1
                          ? 'Maximal ${ScheduleService.maxSchedulesPerNode} erreicht'
                          : 'Zeitplan hinzufügen',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _accent,
                      side: BorderSide(color: _accent.withValues(alpha: 0.4)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEntryRow(ScheduleEntry entry, bool isDark) {
    return Dismissible(
      key: ValueKey(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFEF5350).withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 18),
        child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF5350)),
      ),
      onDismissed: (_) => _delete(entry),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            // Mehrere kleine Icons übereinander/nebeneinander, eines
            // pro Aktion in diesem Eintrag (z.B. Licht + Lüfter-Symbol).
            _buildActionIconStack(entry, isDark),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${entry.timeLabel} · ${_actionsLabel(entry.actions)}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: entry.enabled
                          ? (isDark ? Colors.white : Colors.black)
                          : (isDark ? Colors.white : Colors.black)
                          .withValues(alpha: 0.4),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    entry.weekdayLabel(WeekdayMask.germanShort),
                    style: TextStyle(
                      fontSize: 11,
                      color: (isDark ? Colors.white : Colors.black)
                          .withValues(alpha: 0.4),
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: entry.enabled,
              onChanged: (_) => _toggleEnabled(entry),
              activeThumbColor: _accent,
            ),
          ],
        ),
      ),
    );
  }

  /// Zeigt bis zu 2 Aktor-Icons als kleinen gestapelten Block, statt nur
  /// eines - so sieht man auf einen Blick, dass mehrere Aktoren betroffen
  /// sind, ohne dass die Zeile zu breit wird.
  Widget _buildActionIconStack(ScheduleEntry entry, bool isDark) {
    final iconColor =
    entry.enabled ? _accent : Colors.grey.withValues(alpha: 0.4);
    final bgColor = entry.enabled
        ? _accent.withValues(alpha: 0.15)
        : Colors.grey.withValues(alpha: 0.08);

    if (entry.actions.length <= 1) {
      return Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          entry.actions.isEmpty ? Icons.help_outline : _iconFor(entry.actions.first),
          size: 18,
          color: iconColor,
        ),
      );
    }

    // 2+ Aktionen: kompaktes 2x1-Grid kleiner Icons in einer Box.
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        child: Wrap(
          spacing: 1,
          children: entry.actions
              .take(2)
              .map((a) => Icon(_iconFor(a), size: 14, color: iconColor))
              .toList(),
        ),
      ),
    );
  }
}

/// Bottom-Sheet zum Anlegen eines neuen Zeitplans. Erlaubt Mehrfachauswahl
/// von Aktionen - z.B. gleichzeitig "Licht an" und "Lüfter an".
class _ScheduleEditSheet extends StatefulWidget {
  final int addr;
  final int roomId;
  final bool hasLight;
  final bool hasFan;
  final ScheduleService scheduleService;

  const _ScheduleEditSheet({
    required this.addr,
    required this.roomId,
    required this.hasLight,
    required this.hasFan,
    required this.scheduleService,
  });

  @override
  State<_ScheduleEditSheet> createState() => _ScheduleEditSheetState();
}

class _ScheduleEditSheetState extends State<_ScheduleEditSheet> {
  // Pro Aktor-Typ höchstens eine Aktion gleichzeitig sinnvoll (z.B. nicht
  // Licht an UND Licht aus im selben Eintrag). Deshalb separater Zustand
  // pro Aktor: null = nicht ausgewählt, sonst an/aus.
  bool? _lightOn; // null = Licht nicht Teil dieses Zeitplans
  bool? _fanOn;   // null = Lüfter nicht Teil dieses Zeitplans

  TimeOfDay _time = const TimeOfDay(hour: 18, minute: 0);
  int _weekdayMask = WeekdayMask.daily;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Sinnvoller Default je nachdem, was der Raum kann - nur EIN Aktor
    // vorausgewählt, der Nutzer kann den zweiten dazu nehmen.
    if (widget.hasLight) {
      _lightOn = true;
    } else if (widget.hasFan) {
      _fanOn = true;
    }
  }

  List<ScheduleAction> get _selectedActions {
    final list = <ScheduleAction>[];
    if (_lightOn != null) {
      list.add(_lightOn! ? ScheduleAction.lightOn : ScheduleAction.lightOff);
    }
    if (_fanOn != null) {
      list.add(_fanOn! ? ScheduleAction.fanOn : ScheduleAction.fanOff);
    }
    return list;
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
    );
    if (picked != null) setState(() => _time = picked);
  }

  void _toggleDay(int bit) {
    setState(() => _weekdayMask ^= bit);
  }

  bool _dayActive(int bit) => _weekdayMask & bit != 0;

  Future<void> _save() async {
    final actions = _selectedActions;
    if (actions.isEmpty) return;
    setState(() => _saving = true);

    final result = await widget.scheduleService.addSchedule(
      addr: widget.addr,
      roomId: widget.roomId,
      actions: actions,
      hour: _time.hour,
      minute: _time.minute,
      weekdayMask: _weekdayMask == 0 ? WeekdayMask.daily : _weekdayMask,
    );

    if (!mounted) return;
    setState(() => _saving = false);

    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Nicht genug freie Slots (${actions.length} benötigt, '
                '${widget.scheduleService.freeSlotCount(widget.addr)} frei).',
          ),
        ),
      );
      return;
    }

    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    const accent = Color(0xFF7C6FE0);
    final freeSlots = widget.scheduleService.freeSlotCount(widget.addr);

    return Container(
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 12,
          bottom: 20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag-Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.schedule_rounded,
                      color: accent, size: 22),
                ),
                const SizedBox(width: 12),
                Text(
                  'Neuer Zeitplan',
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '$freeSlots von ${ScheduleService.maxSchedulesPerNode} Plätzen frei',
              style: TextStyle(
                fontSize: 12,
                color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.4),
              ),
            ),
            const SizedBox(height: 24),

            // ── Aktoren wählen (Mehrfachauswahl) ──
            _sectionLabel('Aktoren', isDark),
            const SizedBox(height: 4),
            Text(
              'Mehrere gleichzeitig möglich',
              style: TextStyle(
                fontSize: 11,
                color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.4),
              ),
            ),
            const SizedBox(height: 10),

            if (widget.hasLight)
              _actorTile(
                isDark: isDark,
                accent: accent,
                icon: Icons.lightbulb_rounded,
                label: 'Licht',
                selected: _lightOn != null,
                isOn: _lightOn ?? true,
                onSelectedChanged: (sel) {
                  setState(() => _lightOn = sel ? true : null);
                },
                onOnOffChanged: (on) => setState(() => _lightOn = on),
              ),
            if (widget.hasLight && widget.hasFan) const SizedBox(height: 8),
            if (widget.hasFan)
              _actorTile(
                isDark: isDark,
                accent: accent,
                icon: Icons.air_rounded,
                label: 'Lüfter',
                selected: _fanOn != null,
                isOn: _fanOn ?? true,
                onSelectedChanged: (sel) {
                  setState(() => _fanOn = sel ? true : null);
                },
                onOnOffChanged: (on) => setState(() => _fanOn = on),
              ),

            const SizedBox(height: 24),

            // ── Uhrzeit ──
            _sectionLabel('Uhrzeit', isDark),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _pickTime,
              icon: const Icon(Icons.access_time_rounded, size: 18),
              label: Text(
                '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')} Uhr',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: accent,
                side: BorderSide(color: accent.withValues(alpha: 0.4)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // ── Wochentage ──
            _sectionLabel('Wochentage', isDark),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: List.generate(7, (i) {
                final bit = 1 << i;
                final active = _dayActive(bit);
                return FilterChip(
                  label: Text(WeekdayMask.germanShort[i]),
                  selected: active,
                  onSelected: (_) => _toggleDay(bit),
                  selectedColor: accent.withValues(alpha: 0.25),
                  labelStyle: TextStyle(
                    color: active
                        ? accent
                        : (isDark ? Colors.white : Colors.black).withValues(alpha: 0.7),
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                  side: BorderSide(
                    color: active
                        ? accent.withValues(alpha: 0.5)
                        : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.08)),
                  ),
                  backgroundColor: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : Colors.black.withValues(alpha: 0.02),
                );
              }),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 4,
              children: [
                TextButton(
                  onPressed: () => setState(() => _weekdayMask = WeekdayMask.daily),
                  style: TextButton.styleFrom(foregroundColor: accent),
                  child: const Text('Täglich'),
                ),
                TextButton(
                  onPressed: () => setState(() => _weekdayMask = WeekdayMask.weekdays),
                  style: TextButton.styleFrom(foregroundColor: accent),
                  child: const Text('Mo–Fr'),
                ),
                TextButton(
                  onPressed: () => setState(() => _weekdayMask = WeekdayMask.weekend),
                  style: TextButton.styleFrom(foregroundColor: accent),
                  child: const Text('Sa, So'),
                ),
              ],
            ),
            const SizedBox(height: 28),

            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: (_selectedActions.isEmpty || _saving) ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(Colors.white),
                  ),
                )
                    : Text(
                  _selectedActions.length > 1
                      ? 'Zeitplan speichern (${_selectedActions.length} Aktionen)'
                      : 'Zeitplan speichern',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Eine Zeile pro Aktor: Checkbox-artiges Auswahl-Tile, das bei Auswahl
  /// einen kleinen An/Aus-Umschalter daneben zeigt.
  Widget _actorTile({
    required bool isDark,
    required Color accent,
    required IconData icon,
    required String label,
    required bool selected,
    required bool isOn,
    required ValueChanged<bool> onSelectedChanged,
    required ValueChanged<bool> onOnOffChanged,
  }) {
    return InkWell(
      onTap: () => onSelectedChanged(!selected),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.1)
              : (isDark
              ? Colors.white.withValues(alpha: 0.03)
              : Colors.black.withValues(alpha: 0.02)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.4)
                : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06)),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Checkbox(
              value: selected,
              onChanged: (v) => onSelectedChanged(v ?? false),
              activeColor: accent,
            ),
            Icon(
              icon,
              size: 20,
              color: selected ? accent : Colors.grey,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? (isDark ? Colors.white : Colors.black)
                      : (isDark ? Colors.white : Colors.black).withValues(alpha: 0.5),
                ),
              ),
            ),
            if (selected)
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('An')),
                  ButtonSegment(value: false, label: Text('Aus')),
                ],
                selected: {isOn},
                onSelectionChanged: (v) => onOnOffChanged(v.first),
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text, bool isDark) => Text(
    text,
    style: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.55),
    ),
  );
}