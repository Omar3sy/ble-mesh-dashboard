import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en')
  ];

  /// No description provided for @appTitle.
  ///
  /// In de, this message translates to:
  /// **'MeshSense'**
  String get appTitle;

  /// No description provided for @rooms.
  ///
  /// In de, this message translates to:
  /// **'Räume'**
  String get rooms;

  /// No description provided for @dashboard.
  ///
  /// In de, this message translates to:
  /// **'Dashboard'**
  String get dashboard;

  /// No description provided for @settings.
  ///
  /// In de, this message translates to:
  /// **'Einstellungen'**
  String get settings;

  /// No description provided for @connected.
  ///
  /// In de, this message translates to:
  /// **'Verbunden'**
  String get connected;

  /// No description provided for @disconnected.
  ///
  /// In de, this message translates to:
  /// **'Getrennt'**
  String get disconnected;

  /// No description provided for @notConnected.
  ///
  /// In de, this message translates to:
  /// **'Nicht verbunden'**
  String get notConnected;

  /// No description provided for @add.
  ///
  /// In de, this message translates to:
  /// **'Hinzufügen'**
  String get add;

  /// No description provided for @scanQrCode.
  ///
  /// In de, this message translates to:
  /// **'QR-Code scannen'**
  String get scanQrCode;

  /// No description provided for @control.
  ///
  /// In de, this message translates to:
  /// **'Steuerung'**
  String get control;

  /// No description provided for @fan.
  ///
  /// In de, this message translates to:
  /// **'Lüfter'**
  String get fan;

  /// No description provided for @light.
  ///
  /// In de, this message translates to:
  /// **'Licht'**
  String get light;

  /// No description provided for @sensor.
  ///
  /// In de, this message translates to:
  /// **'Sensor'**
  String get sensor;

  /// No description provided for @on.
  ///
  /// In de, this message translates to:
  /// **'AN'**
  String get on;

  /// No description provided for @off.
  ///
  /// In de, this message translates to:
  /// **'AUS'**
  String get off;

  /// No description provided for @turnOn.
  ///
  /// In de, this message translates to:
  /// **'Einschalten'**
  String get turnOn;

  /// No description provided for @turnOff.
  ///
  /// In de, this message translates to:
  /// **'Ausschalten'**
  String get turnOff;

  /// No description provided for @airQualityGood.
  ///
  /// In de, this message translates to:
  /// **'Die Luftqualität ist gut.'**
  String get airQualityGood;

  /// No description provided for @language.
  ///
  /// In de, this message translates to:
  /// **'Sprache'**
  String get language;

  /// No description provided for @german.
  ///
  /// In de, this message translates to:
  /// **'Deutsch'**
  String get german;

  /// No description provided for @english.
  ///
  /// In de, this message translates to:
  /// **'Englisch'**
  String get english;

  /// No description provided for @systemLanguage.
  ///
  /// In de, this message translates to:
  /// **'Systemsprache'**
  String get systemLanguage;

  /// No description provided for @systemReady.
  ///
  /// In de, this message translates to:
  /// **'System bereit'**
  String get systemReady;

  /// No description provided for @meshOffline.
  ///
  /// In de, this message translates to:
  /// **'Mesh offline'**
  String get meshOffline;

  /// No description provided for @searchingProxy.
  ///
  /// In de, this message translates to:
  /// **'Suche beste Proxy-Node...'**
  String get searchingProxy;

  /// No description provided for @device.
  ///
  /// In de, this message translates to:
  /// **'Gerät'**
  String get device;

  /// No description provided for @historyData.
  ///
  /// In de, this message translates to:
  /// **'Verlaufsdaten'**
  String get historyData;

  /// No description provided for @faq.
  ///
  /// In de, this message translates to:
  /// **'FAQ'**
  String get faq;

  /// No description provided for @setupGuide.
  ///
  /// In de, this message translates to:
  /// **'Setup-Anleitung'**
  String get setupGuide;

  /// No description provided for @aboutApp.
  ///
  /// In de, this message translates to:
  /// **'Über MeshSense'**
  String get aboutApp;

  /// No description provided for @disconnect.
  ///
  /// In de, this message translates to:
  /// **'Trennen'**
  String get disconnect;

  /// No description provided for @confirmDisconnect.
  ///
  /// In de, this message translates to:
  /// **'Möchtest du wirklich die Verbindung trennen?'**
  String get confirmDisconnect;

  /// No description provided for @confirmDisconnectSubtitle.
  ///
  /// In de, this message translates to:
  /// **'Möchtest du wirklich die Verbindung zum Master-Knoten trennen? Du erhältst dann keine Sensordaten mehr.'**
  String get confirmDisconnectSubtitle;

  /// No description provided for @cancel.
  ///
  /// In de, this message translates to:
  /// **'Abbrechen'**
  String get cancel;

  /// No description provided for @temperature.
  ///
  /// In de, this message translates to:
  /// **'Temperatur'**
  String get temperature;

  /// No description provided for @humidity.
  ///
  /// In de, this message translates to:
  /// **'Luftfeuchtigkeit'**
  String get humidity;

  /// No description provided for @co2Level.
  ///
  /// In de, this message translates to:
  /// **'CO₂ Level'**
  String get co2Level;

  /// No description provided for @ventilationRequired.
  ///
  /// In de, this message translates to:
  /// **'Lüften!'**
  String get ventilationRequired;

  /// No description provided for @immediateVentilation.
  ///
  /// In de, this message translates to:
  /// **'SOFORT LÜFTEN!'**
  String get immediateVentilation;

  /// No description provided for @okUnderstood.
  ///
  /// In de, this message translates to:
  /// **'OK, verstanden'**
  String get okUnderstood;

  /// No description provided for @navigation.
  ///
  /// In de, this message translates to:
  /// **'NAVIGATION'**
  String get navigation;

  /// No description provided for @appearance.
  ///
  /// In de, this message translates to:
  /// **'DARSTELLUNG'**
  String get appearance;

  /// No description provided for @lightMode.
  ///
  /// In de, this message translates to:
  /// **'Hell'**
  String get lightMode;

  /// No description provided for @darkMode.
  ///
  /// In de, this message translates to:
  /// **'Dunkel'**
  String get darkMode;

  /// No description provided for @autoMode.
  ///
  /// In de, this message translates to:
  /// **'Auto'**
  String get autoMode;

  /// No description provided for @logging.
  ///
  /// In de, this message translates to:
  /// **'Logging'**
  String get logging;

  /// No description provided for @active.
  ///
  /// In de, this message translates to:
  /// **'Aktiv'**
  String get active;

  /// No description provided for @inactive.
  ///
  /// In de, this message translates to:
  /// **'Inaktiv'**
  String get inactive;

  /// No description provided for @measureInterval.
  ///
  /// In de, this message translates to:
  /// **'Messintervall'**
  String get measureInterval;

  /// No description provided for @everyXMinutes.
  ///
  /// In de, this message translates to:
  /// **'Alle {minutes} Minuten'**
  String everyXMinutes(int minutes);

  /// No description provided for @autoFan.
  ///
  /// In de, this message translates to:
  /// **'Auto-Lüfter'**
  String get autoFan;

  /// No description provided for @firmwareControlled.
  ///
  /// In de, this message translates to:
  /// **'Firmware-gesteuert ab CO₂ > 1000 ppm'**
  String get firmwareControlled;

  /// No description provided for @helpInfo.
  ///
  /// In de, this message translates to:
  /// **'HILFE & INFO'**
  String get helpInfo;

  /// No description provided for @critical.
  ///
  /// In de, this message translates to:
  /// **'Kritisch'**
  String get critical;

  /// No description provided for @poor.
  ///
  /// In de, this message translates to:
  /// **'Schlecht'**
  String get poor;

  /// No description provided for @moderate.
  ///
  /// In de, this message translates to:
  /// **'Mittel'**
  String get moderate;

  /// No description provided for @good.
  ///
  /// In de, this message translates to:
  /// **'Gut'**
  String get good;

  /// No description provided for @airGetsStuffy.
  ///
  /// In de, this message translates to:
  /// **'LUFT WIRD STICKIG'**
  String get airGetsStuffy;

  /// No description provided for @openWindowQuestion.
  ///
  /// In de, this message translates to:
  /// **'Fenster öffnen?'**
  String get openWindowQuestion;

  /// No description provided for @criticalLuft.
  ///
  /// In de, this message translates to:
  /// **'🚨 KRITISCH!'**
  String get criticalLuft;

  /// No description provided for @badLuft.
  ///
  /// In de, this message translates to:
  /// **'⚠️ SCHLECHTE LUFT'**
  String get badLuft;

  /// No description provided for @pleaseVentilate.
  ///
  /// In de, this message translates to:
  /// **'Bitte lüften!'**
  String get pleaseVentilate;

  /// No description provided for @noData.
  ///
  /// In de, this message translates to:
  /// **'Keine Daten'**
  String get noData;

  /// No description provided for @waitingForData.
  ///
  /// In de, this message translates to:
  /// **'Warte auf Sensordaten...'**
  String get waitingForData;

  /// No description provided for @windowOpenRecommended.
  ///
  /// In de, this message translates to:
  /// **'Bitte Fenster öffnen'**
  String get windowOpenRecommended;

  /// No description provided for @allValuesGreen.
  ///
  /// In de, this message translates to:
  /// **'Alle Werte im grünen Bereich'**
  String get allValuesGreen;

  /// No description provided for @ofLimit.
  ///
  /// In de, this message translates to:
  /// **'des Grenzwerts'**
  String get ofLimit;

  /// No description provided for @warm.
  ///
  /// In de, this message translates to:
  /// **'Warm'**
  String get warm;

  /// No description provided for @cold.
  ///
  /// In de, this message translates to:
  /// **'Kalt'**
  String get cold;

  /// No description provided for @comfort.
  ///
  /// In de, this message translates to:
  /// **'Komfort'**
  String get comfort;

  /// No description provided for @tooHumid.
  ///
  /// In de, this message translates to:
  /// **'Zu feucht'**
  String get tooHumid;

  /// No description provided for @tooDry.
  ///
  /// In de, this message translates to:
  /// **'Zu trocken'**
  String get tooDry;

  /// No description provided for @optimal.
  ///
  /// In de, this message translates to:
  /// **'Optimal'**
  String get optimal;

  /// No description provided for @history.
  ///
  /// In de, this message translates to:
  /// **'Verlauf'**
  String get history;

  /// No description provided for @points.
  ///
  /// In de, this message translates to:
  /// **'Punkte'**
  String get points;

  /// No description provided for @gatheringData.
  ///
  /// In de, this message translates to:
  /// **'Sammle Daten...'**
  String get gatheringData;

  /// No description provided for @sensorDisabled.
  ///
  /// In de, this message translates to:
  /// **'Sensor deaktiviert'**
  String get sensorDisabled;

  /// No description provided for @noDataReceived.
  ///
  /// In de, this message translates to:
  /// **'Keine Daten werden empfangen'**
  String get noDataReceived;

  /// No description provided for @ventilationActive.
  ///
  /// In de, this message translates to:
  /// **'Stoßlüftung aktiv'**
  String get ventilationActive;

  /// No description provided for @fanStillRunning.
  ///
  /// In de, this message translates to:
  /// **'Lüfter läuft noch {time}'**
  String fanStillRunning(String time);

  /// No description provided for @stop.
  ///
  /// In de, this message translates to:
  /// **'Stoppen'**
  String get stop;

  /// No description provided for @running.
  ///
  /// In de, this message translates to:
  /// **'Läuft'**
  String get running;

  /// No description provided for @noControlAvailable.
  ///
  /// In de, this message translates to:
  /// **'Keine Steuerung verfügbar'**
  String get noControlAvailable;

  /// No description provided for @onlySensorFunctions.
  ///
  /// In de, this message translates to:
  /// **'Dieser Raum hat nur Sensor-Funktionen'**
  String get onlySensorFunctions;

  /// No description provided for @ventilationTitle.
  ///
  /// In de, this message translates to:
  /// **'Stoßlüftung'**
  String get ventilationTitle;

  /// No description provided for @ventilationDescriptionActive.
  ///
  /// In de, this message translates to:
  /// **'Lüfter läuft automatisch ab und schaltet danach aus'**
  String get ventilationDescriptionActive;

  /// No description provided for @ventilationDescriptionInactive.
  ///
  /// In de, this message translates to:
  /// **'Lüfter automatisch für eine festgelegte Zeit einschalten'**
  String get ventilationDescriptionInactive;

  /// No description provided for @hot.
  ///
  /// In de, this message translates to:
  /// **'Heiß'**
  String get hot;

  /// No description provided for @high.
  ///
  /// In de, this message translates to:
  /// **'Hoch'**
  String get high;

  /// No description provided for @bluetoothRequired.
  ///
  /// In de, this message translates to:
  /// **'Bluetooth erforderlich'**
  String get bluetoothRequired;

  /// No description provided for @activateBluetooth.
  ///
  /// In de, this message translates to:
  /// **'Bitte aktiviere Bluetooth, um die Sensordaten zu empfangen.'**
  String get activateBluetooth;

  /// No description provided for @selectDevice.
  ///
  /// In de, this message translates to:
  /// **'Gerät auswählen'**
  String get selectDevice;

  /// No description provided for @noDevicesFound.
  ///
  /// In de, this message translates to:
  /// **'Keine Geräte gefunden.'**
  String get noDevicesFound;

  /// No description provided for @noRoomsYet.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Räume'**
  String get noRoomsYet;

  /// No description provided for @scanQrHint.
  ///
  /// In de, this message translates to:
  /// **'Scanne den QR-Code auf deiner Node\num einen Raum hinzuzufügen'**
  String get scanQrHint;

  /// No description provided for @tapToConnect.
  ///
  /// In de, this message translates to:
  /// **'Tippen zum Verbinden'**
  String get tapToConnect;

  /// No description provided for @setupNode.
  ///
  /// In de, this message translates to:
  /// **'Node einrichten'**
  String get setupNode;

  /// No description provided for @newRoom.
  ///
  /// In de, this message translates to:
  /// **'Neuer Raum'**
  String get newRoom;

  /// No description provided for @roomName.
  ///
  /// In de, this message translates to:
  /// **'Raum-Name'**
  String get roomName;

  /// No description provided for @roomNameHint.
  ///
  /// In de, this message translates to:
  /// **'z.B. Küche, Bad, Büro...'**
  String get roomNameHint;

  /// No description provided for @equipment.
  ///
  /// In de, this message translates to:
  /// **'Ausstattung:'**
  String get equipment;

  /// No description provided for @sensorDescription.
  ///
  /// In de, this message translates to:
  /// **'CO₂, Temp, Luftfeuchte'**
  String get sensorDescription;

  /// No description provided for @nodeTypeLabel.
  ///
  /// In de, this message translates to:
  /// **'Node-Typ:'**
  String get nodeTypeLabel;

  /// No description provided for @meshOnly.
  ///
  /// In de, this message translates to:
  /// **'Mesh-Only'**
  String get meshOnly;

  /// No description provided for @setup.
  ///
  /// In de, this message translates to:
  /// **'Einrichten'**
  String get setup;

  /// No description provided for @nameRoom.
  ///
  /// In de, this message translates to:
  /// **'Raum benennen'**
  String get nameRoom;

  /// No description provided for @next.
  ///
  /// In de, this message translates to:
  /// **'Weiter'**
  String get next;

  /// No description provided for @invalidQrCode.
  ///
  /// In de, this message translates to:
  /// **'❌ Ungültiger QR-Code'**
  String get invalidQrCode;

  /// No description provided for @nodeAlreadyAdded.
  ///
  /// In de, this message translates to:
  /// **'⚠️ Diese Node ist bereits hinzugefügt'**
  String get nodeAlreadyAdded;

  /// No description provided for @invalidMacAddress.
  ///
  /// In de, this message translates to:
  /// **'❌ Ungültige MAC-Adresse'**
  String get invalidMacAddress;

  /// No description provided for @connectingToNode.
  ///
  /// In de, this message translates to:
  /// **'🔗 Verbinde mit Node...'**
  String get connectingToNode;

  /// No description provided for @roomAdded.
  ///
  /// In de, this message translates to:
  /// **'✅ {name} hinzugefügt!'**
  String roomAdded(String name);

  /// No description provided for @connectionFailed.
  ///
  /// In de, this message translates to:
  /// **'❌ Verbindung fehlgeschlagen'**
  String get connectionFailed;

  /// No description provided for @scanNodeSticker.
  ///
  /// In de, this message translates to:
  /// **'Node-Aufkleber scannen'**
  String get scanNodeSticker;

  /// No description provided for @addRoomManually.
  ///
  /// In de, this message translates to:
  /// **'Raum manuell hinzufügen'**
  String get addRoomManually;

  /// No description provided for @openDetails.
  ///
  /// In de, this message translates to:
  /// **'Details öffnen'**
  String get openDetails;

  /// No description provided for @rename.
  ///
  /// In de, this message translates to:
  /// **'Umbenennen'**
  String get rename;

  /// No description provided for @deleteRoom.
  ///
  /// In de, this message translates to:
  /// **'Raum löschen'**
  String get deleteRoom;

  /// No description provided for @save.
  ///
  /// In de, this message translates to:
  /// **'Speichern'**
  String get save;

  /// No description provided for @deleteRoomQuestion.
  ///
  /// In de, this message translates to:
  /// **'Raum löschen?'**
  String get deleteRoomQuestion;

  /// No description provided for @deleteRoomConfirmText.
  ///
  /// In de, this message translates to:
  /// **'\'{name}\' wird gelöscht und das Gerät zurückgesetzt.'**
  String deleteRoomConfirmText(String name);

  /// No description provided for @delete.
  ///
  /// In de, this message translates to:
  /// **'Löschen'**
  String get delete;

  /// No description provided for @roomDeleted.
  ///
  /// In de, this message translates to:
  /// **'✅ {name} gelöscht'**
  String roomDeleted(String name);

  /// No description provided for @errorWithDetail.
  ///
  /// In de, this message translates to:
  /// **'❌ Fehler: {detail}'**
  String errorWithDetail(String detail);

  /// No description provided for @needTwoRoomsToCompare.
  ///
  /// In de, this message translates to:
  /// **'Mindestens 2 Räume zum Vergleichen nötig'**
  String get needTwoRoomsToCompare;

  /// No description provided for @co2Last24h.
  ///
  /// In de, this message translates to:
  /// **'24h CO₂'**
  String get co2Last24h;

  /// No description provided for @ventilationCountdown.
  ///
  /// In de, this message translates to:
  /// **'Stoßlüftung {time}'**
  String ventilationCountdown(String time);

  /// No description provided for @bluetoothOff.
  ///
  /// In de, this message translates to:
  /// **'Bluetooth ist ausgeschaltet'**
  String get bluetoothOff;

  /// No description provided for @noProxyFound.
  ///
  /// In de, this message translates to:
  /// **'Keine Proxy-Node gefunden'**
  String get noProxyFound;

  /// No description provided for @pleaseConnectFirst.
  ///
  /// In de, this message translates to:
  /// **'Bitte zuerst verbinden'**
  String get pleaseConnectFirst;

  /// No description provided for @fanToggleFailed.
  ///
  /// In de, this message translates to:
  /// **'❌ Lüfter konnte nicht geschaltet werden'**
  String get fanToggleFailed;

  /// No description provided for @lightToggleFailed.
  ///
  /// In de, this message translates to:
  /// **'❌ Licht konnte nicht geschaltet werden'**
  String get lightToggleFailed;

  /// No description provided for @ventilationStopped.
  ///
  /// In de, this message translates to:
  /// **'🌬 Stoßlüftung beendet'**
  String get ventilationStopped;

  /// No description provided for @ventilationFinished.
  ///
  /// In de, this message translates to:
  /// **'✅ Stoßlüftung {name} beendet'**
  String ventilationFinished(String name);

  /// No description provided for @ventilationStarted.
  ///
  /// In de, this message translates to:
  /// **'🌬 Stoßlüftung {minutes} Min gestartet'**
  String ventilationStarted(int minutes);

  /// No description provided for @compare.
  ///
  /// In de, this message translates to:
  /// **'Vergleichen'**
  String get compare;

  /// No description provided for @report.
  ///
  /// In de, this message translates to:
  /// **'Bericht'**
  String get report;

  /// No description provided for @alarms.
  ///
  /// In de, this message translates to:
  /// **'Alarme'**
  String get alarms;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
