
import 'package:flutter/widgets.dart';
import 'ble_service.dart';

/// Beobachtet den App-Lifecycle und sorgt dafür, dass die
/// BLE-Verbindung beim Pausieren/Beenden der App aktiv getrennt
/// wird, statt auf den Supervision-Timeout der Node zu warten.
///
/// Einbindung in main.dart, z.B. direkt in der obersten
/// StatefulWidget-Klasse (häufig die, die den BleService hält):
///
///   class _MyAppState extends State<MyApp> {
///     late final BleLifecycleObserver _lifecycleObserver;
///
///     @override
///     void initState() {
///       super.initState();
///       _lifecycleObserver = BleLifecycleObserver(bleService);
///       WidgetsBinding.instance.addObserver(_lifecycleObserver);
///     }
///
///     @override
///     void dispose() {
///       WidgetsBinding.instance.removeObserver(_lifecycleObserver);
///       super.dispose();
///     }
///     ...
///   }
class BleLifecycleObserver extends WidgetsBindingObserver {
  final BleService bleService;

  BleLifecycleObserver(this.bleService);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
      // paused: App geht in den Hintergrund (Home-Button etc.)
      // detached: Engine wird abgebaut, App wird komplett beendet
      //
      // Beide Fälle behandeln wir gleich - lieber einmal zu früh
      // disconnecten (der Reconnect-Mechanismus holt die
      // Verbindung beim Wiederkommen ohnehin zurück) als der Node
      // einen hängenden Connection-Handle zu überlassen.
        bleService.disconnectForLifecycle();
        break;
      case AppLifecycleState.resumed:
      // App ist wieder im Vordergrund - normaler Reconnect-Pfad
      // (z.B. über connectToBestProxy in der jeweiligen Screen-
      // Logik) übernimmt das Wiederverbinden ganz normal.
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      // Kurze Übergangszustände (z.B. Notification-Center geöffnet)
      // - hier NICHT disconnecten, das wäre zu aggressiv und würde
      // bei jedem kurzen Wegwischen die Verbindung unnötig killen.
        break;
    }
  }
}