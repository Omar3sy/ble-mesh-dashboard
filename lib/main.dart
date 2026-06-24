import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'services/ble_service.dart';
import 'services/ble_lifecycle_observer.dart';
import 'screens/dashboard_screen.dart';
import 'screens/rooms_screen.dart';
import 'services/permission_service.dart';
import 'screens/splash_screen.dart';
import 'l10n/generated/app_localizations.dart';

final BleService bleService = BleService();
final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.system);
final ValueNotifier<Locale?> localeNotifier = ValueNotifier<Locale?>(null);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Hive.initFlutter();
  await Hive.openBox('sensor_cache');
  await Hive.openBox('schedules');
  await Hive.openBox('rooms');
  // await Hive.box('rooms').clear();
  await Hive.openBox('settings');

  final settingsBox = Hive.box('settings');
  final savedLang = settingsBox.get('languageCode');

  if (savedLang == 'de' || savedLang == 'en') {
    localeNotifier.value = Locale(savedLang);
  } else {
    localeNotifier.value = null; // Systemsprache
  }

  // Wichtig: den globalen bleService benutzen, keinen neuen lokalen erstellen
  bleService.loadRegisteredProxiesFromHive();

  runApp(const MeshSenseApp());
}

// ================= APP =================
class MeshSenseApp extends StatefulWidget {
  const MeshSenseApp({super.key});

  @override
  State<MeshSenseApp> createState() => _MeshSenseAppState();
}

class _MeshSenseAppState extends State<MeshSenseApp> {
  // Der Observer gehört hier hin, nicht in HomeScreen: er muss genauso
  // lange leben wie der globale bleService selbst (die ganze App-Laufzeit),
  // unabhängig davon welcher Screen gerade angezeigt wird.
  late final BleLifecycleObserver _lifecycleObserver;

  @override
  void initState() {
    super.initState();
    _lifecycleObserver = BleLifecycleObserver(bleService);
    WidgetsBinding.instance.addObserver(_lifecycleObserver);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(_lifecycleObserver);
    bleService.dispose();
    themeNotifier.dispose();
    localeNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale?>(
      valueListenable: localeNotifier,
      builder: (context, locale, _) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: themeNotifier,
          builder: (context, themeMode, _) {
            return MaterialApp(
              debugShowCheckedModeBanner: false,
              title: 'MeshSense',
              locale: locale,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: const [
                Locale('de'),
                Locale('en'),
              ],
              themeMode: themeMode,
              theme: ThemeData(
                brightness: Brightness.light,
                scaffoldBackgroundColor: Colors.grey[100],
                cardColor: Colors.white,
                primaryColor: Colors.blue,
                dividerColor: Colors.grey[300],
              ),
              darkTheme: ThemeData(
                brightness: Brightness.dark,
                scaffoldBackgroundColor: const Color(0xFF0D0D0D),
                cardColor: const Color(0xFF1A1A1A),
                primaryColor: const Color(0xFF00BCD4),
                dividerColor: Colors.white.withValues(alpha: 0.1),
              ),
              home: SplashScreen(bleService: bleService),
            );
          },
        );
      },
    );
  }
}

// ================= MAIN SCREEN =================
class HomeScreen extends StatefulWidget {
  final BleService bleService;
  const HomeScreen({super.key, required this.bleService});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  bool _permissionsChecked = false;

  @override
  void initState() {
    super.initState();
    // Nach erstem Frame Permissions checken
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!_permissionsChecked && mounted) {
        _permissionsChecked = true;
        final ok = await PermissionService.hasAllPermissions();
        if (!ok && mounted) {
          await PermissionService.requestAllPermissions(context);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          DashboardScreen(bleService: widget.bleService),
          RoomsScreen(bleService: widget.bleService),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        items: [
          BottomNavigationBarItem(
            icon: const Icon(Icons.dashboard),
            label: l10n.dashboard,
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.home),
            label: l10n.rooms,
          ),
        ],
      ),
    );
  }
}