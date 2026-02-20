import 'package:flutter/material.dart';
import 'services/ble_service.dart';
import 'screens/dashboard_screen.dart';

final BleService bleService = BleService(); // EINMAL!

void main() {
  runApp(const BleMeshApp());
}

class BleMeshApp extends StatelessWidget {
  const BleMeshApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: DashboardScreen(bleService: bleService),
    );
  }
}
