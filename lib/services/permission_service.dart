import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  /// Pflicht-Berechtigungen (ohne diese geht nichts)
  static final List<Permission> _requiredPermissions = [
    Permission.bluetoothScan,
    Permission.bluetoothConnect,
    Permission.camera,
  ];

  /// Optionale Berechtigungen (nice-to-have)
  static final List<Permission> _optionalPermissions = [
    Permission.bluetoothAdvertise,
    Permission.notification,
    // Location nur auf Android < 12 wirklich nötig — wir versuchen es, blockieren aber nicht
    Permission.locationWhenInUse,
  ];

  /// Fordert alle benötigten Permissions an.
  /// Returns true wenn alle PFLICHT-Permissions gewährt wurden.
  static Future<bool> requestAllPermissions(BuildContext context) async {
    // Erst Pflicht-Permissions versuchen
    final requiredStatuses = await _requiredPermissions.request();

    // Optionale Permissions im Hintergrund (kein Blocking)
    for (final p in _optionalPermissions) {
      try {
        await p.request();
      } catch (_) {}
    }

    final allRequiredGranted = requiredStatuses.values.every(
          (s) => s.isGranted || s.isLimited,
    );

    if (allRequiredGranted) return true;

    // Welche Pflicht-Permissions fehlen?
    final missing = requiredStatuses.entries
        .where((e) => !e.value.isGranted && !e.value.isLimited)
        .map((e) => _permissionLabel(e.key))
        .toList();

    if (context.mounted) {
      await _showPermissionDialog(context, missing, requiredStatuses);
    }

    return false;
  }

  /// Prüft ob alle PFLICHT-Permissions vorhanden sind (ohne Dialog)
  static Future<bool> hasAllPermissions() async {
    for (final p in _requiredPermissions) {
      final s = await p.status;
      if (!s.isGranted && !s.isLimited) return false;
    }
    return true;
  }

  static String _permissionLabel(Permission p) {
    if (p == Permission.bluetoothScan)      return "Bluetooth Suchen";
    if (p == Permission.bluetoothConnect)   return "Bluetooth Verbinden";
    if (p == Permission.bluetoothAdvertise) return "Bluetooth Senden";
    if (p == Permission.locationWhenInUse)  return "Standort (für BLE)";
    if (p == Permission.location)           return "Standort (für BLE)";
    if (p == Permission.camera)             return "Kamera (für QR-Scan)";
    if (p == Permission.notification)       return "Benachrichtigungen";
    return p.toString();
  }

  static Future<void> _showPermissionDialog(
      BuildContext context,
      List<String> missing,
      Map<Permission, PermissionStatus> statuses,
      ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final permanentlyDenied = statuses.values.any(
          (s) => s.isPermanentlyDenied,
    );

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.lock_outline_rounded,
                  color: Colors.orange, size: 22),
            ),
            const SizedBox(width: 12),
            Text(
              "Berechtigungen",
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "MeshSense benötigt folgende Berechtigungen "
                  "um deine Geräte zu finden und zu steuern:",
              style: TextStyle(
                color: (isDark ? Colors.white : Colors.black)
                    .withOpacity(0.7),
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 16),
            ...missing.map((label) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded,
                      color: Colors.red, size: 16),
                  const SizedBox(width: 8),
                  Text(label,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black,
                        fontSize: 13,
                      )),
                ],
              ),
            )),
            if (permanentlyDenied) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  "⚠️ Bitte aktiviere die Berechtigungen in den "
                      "App-Einstellungen.",
                  style: TextStyle(
                    color: Colors.orange[700],
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              "Später",
              style: TextStyle(
                color: (isDark ? Colors.white : Colors.black)
                    .withOpacity(0.4),
              ),
            ),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await openAppSettings();
            },
            child: const Text(
              "Einstellungen",
              style: TextStyle(color: Color(0xFF00BCD4)),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final result = await Future.wait(
                _requiredPermissions.map((p) => p.request()),
              );
              if (result.any((s) => s.isDenied || s.isPermanentlyDenied)) {
                await openAppSettings();
              } else if (context.mounted) {
                await requestAllPermissions(context);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00BCD4),
            ),
            child: const Text(
              "Erneut anfragen",
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}