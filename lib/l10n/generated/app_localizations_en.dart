// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'MeshSense';

  @override
  String get rooms => 'Rooms';

  @override
  String get dashboard => 'Dashboard';

  @override
  String get settings => 'Settings';

  @override
  String get connected => 'Connected';

  @override
  String get disconnected => 'Disconnected';

  @override
  String get notConnected => 'Not connected';

  @override
  String get add => 'Add';

  @override
  String get scanQrCode => 'Scan QR code';

  @override
  String get control => 'Control';

  @override
  String get fan => 'Fan';

  @override
  String get light => 'Light';

  @override
  String get sensor => 'Sensor';

  @override
  String get on => 'ON';

  @override
  String get off => 'OFF';

  @override
  String get turnOn => 'Turn on';

  @override
  String get turnOff => 'Turn off';

  @override
  String get airQualityGood => 'The air quality is good.';

  @override
  String get language => 'Language';

  @override
  String get german => 'German';

  @override
  String get english => 'English';

  @override
  String get systemLanguage => 'System language';

  @override
  String get systemReady => 'System ready';

  @override
  String get meshOffline => 'Mesh offline';

  @override
  String get searchingProxy => 'Searching for best proxy node...';

  @override
  String get device => 'Device';

  @override
  String get historyData => 'History Data';

  @override
  String get faq => 'FAQ';

  @override
  String get setupGuide => 'Setup Guide';

  @override
  String get aboutApp => 'About MeshSense';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get confirmDisconnect => 'Do you really want to disconnect?';

  @override
  String get confirmDisconnectSubtitle =>
      'Do you really want to disconnect from the master node? You will no longer receive sensor data.';

  @override
  String get cancel => 'Cancel';

  @override
  String get temperature => 'Temperature';

  @override
  String get humidity => 'Humidity';

  @override
  String get co2Level => 'CO₂ Level';

  @override
  String get ventilationRequired => 'Ventilate!';

  @override
  String get immediateVentilation => 'VENTILATE IMMEDIATELY!';

  @override
  String get okUnderstood => 'OK, understood';

  @override
  String get navigation => 'NAVIGATION';

  @override
  String get appearance => 'APPEARANCE';

  @override
  String get lightMode => 'Light';

  @override
  String get darkMode => 'Dark';

  @override
  String get autoMode => 'Auto';

  @override
  String get logging => 'Logging';

  @override
  String get active => 'Active';

  @override
  String get inactive => 'Inactive';

  @override
  String get measureInterval => 'Measurement interval';

  @override
  String everyXMinutes(int minutes) {
    return 'Every $minutes minutes';
  }

  @override
  String get autoFan => 'Auto Fan';

  @override
  String get firmwareControlled => 'Firmware controlled from CO₂ > 1000 ppm';

  @override
  String get helpInfo => 'HELP & INFO';

  @override
  String get critical => 'Critical';

  @override
  String get poor => 'Poor';

  @override
  String get moderate => 'Moderate';

  @override
  String get good => 'Good';

  @override
  String get airGetsStuffy => 'AIR GETS STUFFY';

  @override
  String get openWindowQuestion => 'Open window?';

  @override
  String get criticalLuft => '🚨 CRITICAL!';

  @override
  String get badLuft => '⚠️ BAD AIR';

  @override
  String get pleaseVentilate => 'Please ventilate!';

  @override
  String get noData => 'No data';

  @override
  String get waitingForData => 'Waiting for sensor data...';

  @override
  String get windowOpenRecommended => 'Please open window';

  @override
  String get allValuesGreen => 'All values in the green range';

  @override
  String get ofLimit => 'of limit';

  @override
  String get warm => 'Warm';

  @override
  String get cold => 'Cold';

  @override
  String get comfort => 'Comfort';

  @override
  String get tooHumid => 'Too humid';

  @override
  String get tooDry => 'Too dry';

  @override
  String get optimal => 'Optimal';

  @override
  String get history => 'History';

  @override
  String get points => 'Points';

  @override
  String get gatheringData => 'Gathering data...';

  @override
  String get sensorDisabled => 'Sensor disabled';

  @override
  String get noDataReceived => 'No data is being received';

  @override
  String get ventilationActive => 'Boost ventilation active';

  @override
  String fanStillRunning(String time) {
    return 'Fan still running $time';
  }

  @override
  String get stop => 'Stop';

  @override
  String get running => 'Running';

  @override
  String get noControlAvailable => 'No control available';

  @override
  String get onlySensorFunctions => 'This room only has sensor functions';

  @override
  String get ventilationTitle => 'Boost Ventilation';

  @override
  String get ventilationDescriptionActive =>
      'Fan runs down automatically and then switches off';

  @override
  String get ventilationDescriptionInactive =>
      'Switch on fan automatically for a set time';

  @override
  String get hot => 'Hot';

  @override
  String get high => 'High';

  @override
  String get bluetoothRequired => 'Bluetooth required';

  @override
  String get activateBluetooth =>
      'Please activate Bluetooth to receive sensor data.';

  @override
  String get selectDevice => 'Select Device';

  @override
  String get noDevicesFound => 'No devices found.';

  @override
  String get noRoomsYet => 'No rooms yet';

  @override
  String get scanQrHint => 'Scan the QR code on your node\nto add a room';

  @override
  String get tapToConnect => 'Tap to connect';

  @override
  String get setupNode => 'Set up node';

  @override
  String get newRoom => 'New room';

  @override
  String get roomName => 'Room name';

  @override
  String get roomNameHint => 'e.g. Kitchen, Bath, Office...';

  @override
  String get equipment => 'Equipment:';

  @override
  String get sensorDescription => 'CO₂, Temp, Humidity';

  @override
  String get nodeTypeLabel => 'Node type:';

  @override
  String get meshOnly => 'Mesh-Only';

  @override
  String get setup => 'Set up';

  @override
  String get nameRoom => 'Name room';

  @override
  String get next => 'Next';

  @override
  String get invalidQrCode => '❌ Invalid QR code';

  @override
  String get nodeAlreadyAdded => '⚠️ This node has already been added';

  @override
  String get invalidMacAddress => '❌ Invalid MAC address';

  @override
  String get connectingToNode => '🔗 Connecting to node...';

  @override
  String roomAdded(String name) {
    return '✅ $name added!';
  }

  @override
  String get connectionFailed => '❌ Connection failed';

  @override
  String get scanNodeSticker => 'Scan node sticker';

  @override
  String get addRoomManually => 'Add room manually';

  @override
  String get openDetails => 'Open details';

  @override
  String get rename => 'Rename';

  @override
  String get deleteRoom => 'Delete room';

  @override
  String get save => 'Save';

  @override
  String get deleteRoomQuestion => 'Delete room?';

  @override
  String deleteRoomConfirmText(String name) {
    return '\'$name\' will be deleted and the device reset.';
  }

  @override
  String get delete => 'Delete';

  @override
  String roomDeleted(String name) {
    return '✅ $name deleted';
  }

  @override
  String errorWithDetail(String detail) {
    return '❌ Error: $detail';
  }

  @override
  String get needTwoRoomsToCompare => 'At least 2 rooms needed to compare';

  @override
  String get co2Last24h => '24h CO₂';

  @override
  String ventilationCountdown(String time) {
    return 'Boost ventilation $time';
  }

  @override
  String get bluetoothOff => 'Bluetooth is turned off';

  @override
  String get noProxyFound => 'No proxy node found';

  @override
  String get pleaseConnectFirst => 'Please connect first';

  @override
  String get fanToggleFailed => '❌ Fan could not be switched';

  @override
  String get lightToggleFailed => '❌ Light could not be switched';

  @override
  String get ventilationStopped => '🌬 Boost ventilation stopped';

  @override
  String ventilationFinished(String name) {
    return '✅ Boost ventilation $name finished';
  }

  @override
  String ventilationStarted(int minutes) {
    return '🌬 Boost ventilation $minutes min started';
  }

  @override
  String get compare => 'Compare';

  @override
  String get report => 'Report';

  @override
  String get alarms => 'Alarms';
}
