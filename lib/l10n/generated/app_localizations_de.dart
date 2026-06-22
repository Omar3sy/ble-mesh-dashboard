// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appTitle => 'MeshSense';

  @override
  String get rooms => 'Räume';

  @override
  String get dashboard => 'Dashboard';

  @override
  String get settings => 'Einstellungen';

  @override
  String get connected => 'Verbunden';

  @override
  String get disconnected => 'Getrennt';

  @override
  String get notConnected => 'Nicht verbunden';

  @override
  String get add => 'Hinzufügen';

  @override
  String get scanQrCode => 'QR-Code scannen';

  @override
  String get control => 'Steuerung';

  @override
  String get fan => 'Lüfter';

  @override
  String get light => 'Licht';

  @override
  String get sensor => 'Sensor';

  @override
  String get on => 'AN';

  @override
  String get off => 'AUS';

  @override
  String get turnOn => 'Einschalten';

  @override
  String get turnOff => 'Ausschalten';

  @override
  String get airQualityGood => 'Die Luftqualität ist gut.';

  @override
  String get language => 'Sprache';

  @override
  String get german => 'Deutsch';

  @override
  String get english => 'Englisch';

  @override
  String get systemLanguage => 'Systemsprache';

  @override
  String get systemReady => 'System bereit';

  @override
  String get meshOffline => 'Mesh offline';

  @override
  String get searchingProxy => 'Suche beste Proxy-Node...';

  @override
  String get device => 'Gerät';

  @override
  String get historyData => 'Verlaufsdaten';

  @override
  String get faq => 'FAQ';

  @override
  String get setupGuide => 'Setup-Anleitung';

  @override
  String get aboutApp => 'Über MeshSense';

  @override
  String get disconnect => 'Trennen';

  @override
  String get confirmDisconnect =>
      'Möchtest du wirklich die Verbindung trennen?';

  @override
  String get confirmDisconnectSubtitle =>
      'Möchtest du wirklich die Verbindung zum Master-Knoten trennen? Du erhältst dann keine Sensordaten mehr.';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get temperature => 'Temperatur';

  @override
  String get humidity => 'Luftfeuchtigkeit';

  @override
  String get co2Level => 'CO₂ Level';

  @override
  String get ventilationRequired => 'Lüften!';

  @override
  String get immediateVentilation => 'SOFORT LÜFTEN!';

  @override
  String get okUnderstood => 'OK, verstanden';

  @override
  String get navigation => 'NAVIGATION';

  @override
  String get appearance => 'DARSTELLUNG';

  @override
  String get lightMode => 'Hell';

  @override
  String get darkMode => 'Dunkel';

  @override
  String get autoMode => 'Auto';

  @override
  String get logging => 'Logging';

  @override
  String get active => 'Aktiv';

  @override
  String get inactive => 'Inaktiv';

  @override
  String get measureInterval => 'Messintervall';

  @override
  String everyXMinutes(int minutes) {
    return 'Alle $minutes Minuten';
  }

  @override
  String get autoFan => 'Auto-Lüfter';

  @override
  String get firmwareControlled => 'Firmware-gesteuert ab CO₂ > 1000 ppm';

  @override
  String get helpInfo => 'HILFE & INFO';

  @override
  String get critical => 'Kritisch';

  @override
  String get poor => 'Schlecht';

  @override
  String get moderate => 'Mittel';

  @override
  String get good => 'Gut';

  @override
  String get airGetsStuffy => 'LUFT WIRD STICKIG';

  @override
  String get openWindowQuestion => 'Fenster öffnen?';

  @override
  String get criticalLuft => '🚨 KRITISCH!';

  @override
  String get badLuft => '⚠️ SCHLECHTE LUFT';

  @override
  String get pleaseVentilate => 'Bitte lüften!';

  @override
  String get noData => 'Keine Daten';

  @override
  String get waitingForData => 'Warte auf Sensordaten...';

  @override
  String get windowOpenRecommended => 'Bitte Fenster öffnen';

  @override
  String get allValuesGreen => 'Alle Werte im grünen Bereich';

  @override
  String get ofLimit => 'des Grenzwerts';

  @override
  String get warm => 'Warm';

  @override
  String get cold => 'Kalt';

  @override
  String get comfort => 'Komfort';

  @override
  String get tooHumid => 'Zu feucht';

  @override
  String get tooDry => 'Zu trocken';

  @override
  String get optimal => 'Optimal';

  @override
  String get history => 'Verlauf';

  @override
  String get points => 'Punkte';

  @override
  String get gatheringData => 'Sammle Daten...';

  @override
  String get sensorDisabled => 'Sensor deaktiviert';

  @override
  String get noDataReceived => 'Keine Daten werden empfangen';

  @override
  String get ventilationActive => 'Stoßlüftung aktiv';

  @override
  String fanStillRunning(String time) {
    return 'Lüfter läuft noch $time';
  }

  @override
  String get stop => 'Stoppen';

  @override
  String get running => 'Läuft';

  @override
  String get noControlAvailable => 'Keine Steuerung verfügbar';

  @override
  String get onlySensorFunctions => 'Dieser Raum hat nur Sensor-Funktionen';

  @override
  String get ventilationTitle => 'Stoßlüftung';

  @override
  String get ventilationDescriptionActive =>
      'Lüfter läuft automatisch ab und schaltet danach aus';

  @override
  String get ventilationDescriptionInactive =>
      'Lüfter automatisch für eine festgelegte Zeit einschalten';

  @override
  String get hot => 'Heiß';

  @override
  String get high => 'Hoch';

  @override
  String get bluetoothRequired => 'Bluetooth erforderlich';

  @override
  String get activateBluetooth =>
      'Bitte aktiviere Bluetooth, um die Sensordaten zu empfangen.';

  @override
  String get selectDevice => 'Gerät auswählen';

  @override
  String get noDevicesFound => 'Keine Geräte gefunden.';

  @override
  String get noRoomsYet => 'Noch keine Räume';

  @override
  String get scanQrHint =>
      'Scanne den QR-Code auf deiner Node\num einen Raum hinzuzufügen';

  @override
  String get tapToConnect => 'Tippen zum Verbinden';

  @override
  String get setupNode => 'Node einrichten';

  @override
  String get newRoom => 'Neuer Raum';

  @override
  String get roomName => 'Raum-Name';

  @override
  String get roomNameHint => 'z.B. Küche, Bad, Büro...';

  @override
  String get equipment => 'Ausstattung:';

  @override
  String get sensorDescription => 'CO₂, Temp, Luftfeuchte';

  @override
  String get nodeTypeLabel => 'Node-Typ:';

  @override
  String get meshOnly => 'Mesh-Only';

  @override
  String get setup => 'Einrichten';

  @override
  String get nameRoom => 'Raum benennen';

  @override
  String get next => 'Weiter';

  @override
  String get invalidQrCode => '❌ Ungültiger QR-Code';

  @override
  String get nodeAlreadyAdded => '⚠️ Diese Node ist bereits hinzugefügt';

  @override
  String get invalidMacAddress => '❌ Ungültige MAC-Adresse';

  @override
  String get connectingToNode => '🔗 Verbinde mit Node...';

  @override
  String roomAdded(String name) {
    return '✅ $name hinzugefügt!';
  }

  @override
  String get connectionFailed => '❌ Verbindung fehlgeschlagen';

  @override
  String get scanNodeSticker => 'Node-Aufkleber scannen';

  @override
  String get addRoomManually => 'Raum manuell hinzufügen';

  @override
  String get openDetails => 'Details öffnen';

  @override
  String get rename => 'Umbenennen';

  @override
  String get deleteRoom => 'Raum löschen';

  @override
  String get save => 'Speichern';

  @override
  String get deleteRoomQuestion => 'Raum löschen?';

  @override
  String deleteRoomConfirmText(String name) {
    return '\'$name\' wird gelöscht und das Gerät zurückgesetzt.';
  }

  @override
  String get delete => 'Löschen';

  @override
  String roomDeleted(String name) {
    return '✅ $name gelöscht';
  }

  @override
  String errorWithDetail(String detail) {
    return '❌ Fehler: $detail';
  }

  @override
  String get needTwoRoomsToCompare =>
      'Mindestens 2 Räume zum Vergleichen nötig';

  @override
  String get co2Last24h => '24h CO₂';

  @override
  String ventilationCountdown(String time) {
    return 'Stoßlüftung $time';
  }

  @override
  String get bluetoothOff => 'Bluetooth ist ausgeschaltet';

  @override
  String get noProxyFound => 'Keine Proxy-Node gefunden';

  @override
  String get pleaseConnectFirst => 'Bitte zuerst verbinden';

  @override
  String get fanToggleFailed => '❌ Lüfter konnte nicht geschaltet werden';

  @override
  String get lightToggleFailed => '❌ Licht konnte nicht geschaltet werden';

  @override
  String get ventilationStopped => '🌬 Stoßlüftung beendet';

  @override
  String ventilationFinished(String name) {
    return '✅ Stoßlüftung $name beendet';
  }

  @override
  String ventilationStarted(int minutes) {
    return '🌬 Stoßlüftung $minutes Min gestartet';
  }

  @override
  String get compare => 'Vergleichen';

  @override
  String get report => 'Bericht';

  @override
  String get alarms => 'Alarme';
}
