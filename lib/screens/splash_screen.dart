import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../main.dart';  // ← für HomeScreen
import '../services/ble_service.dart';
import 'package:mesh_sense/services/permission_service.dart';

class SplashScreen extends StatefulWidget {
  final BleService bleService;

  const SplashScreen({super.key, required this.bleService});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _logoController;
  late AnimationController _pulseController;
  late AnimationController _meshController;
  late Animation<double> _logoFade;
  late Animation<double> _logoScale;
  late Animation<double> _meshOpacity;

  String _statusText = "Initialisiere...";
  bool _navigatedAway = false;

  @override
  void initState() {
    super.initState();

    // Logo Fade & Scale
    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _logoFade = CurvedAnimation(
      parent: _logoController,
      curve: const Interval(0.0, 0.6, curve: Curves.easeIn),
    );
    _logoScale = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(
        parent: _logoController,
        curve: const Interval(0.0, 0.7, curve: Curves.easeOutBack),
      ),
    );

    // Pulse für Mesh-Knoten
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();

    // Mesh-Netzwerk Fade-In
    _meshController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _meshOpacity = CurvedAnimation(
      parent: _meshController,
      curve: Curves.easeIn,
    );

    _startSequence();
  }

  Future<void> _startSequence() async {
    // Logo erscheint
    await _logoController.forward();

    if (!mounted) return;
    setState(() => _statusText = "Prüfe Berechtigungen...");

    // Mesh-Knoten erscheinen
    await _meshController.forward();

    await Future.delayed(const Duration(milliseconds: 300));

    if (!mounted) return;
    setState(() => _statusText = "Bereit");

    await Future.delayed(const Duration(milliseconds: 500));

    _navigateToHome();
  }

  void _navigateToHome() {
    if (_navigatedAway || !mounted) return;
    _navigatedAway = true;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 600),
        pageBuilder: (_, __, ___) => HomeScreen(bleService: widget.bleService),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(
            opacity: animation,
            child: child,
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _logoController.dispose();
    _pulseController.dispose();
    _meshController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0A1929),
              Color(0xFF0D2538),
              Color(0xFF003D4D),
            ],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              // ─── Mesh-Netzwerk Hintergrund-Animation ───
              Center(
                child: FadeTransition(
                  opacity: _meshOpacity,
                  child: AnimatedBuilder(
                    animation: _pulseController,
                    builder: (context, child) {
                      return CustomPaint(
                        size: const Size(320, 320),
                        painter: MeshNetworkPainter(
                          progress: _pulseController.value,
                        ),
                      );
                    },
                  ),
                ),
              ),

              // ─── Logo + Text ───
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FadeTransition(
                      opacity: _logoFade,
                      child: ScaleTransition(
                        scale: _logoScale,
                        child: Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xFF00BCD4),
                                Color(0xFF0097A7),
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF00BCD4).withOpacity(0.5),
                                blurRadius: 30,
                                spreadRadius: 5,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.sensors_rounded,
                            color: Colors.white,
                            size: 60,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    FadeTransition(
                      opacity: _logoFade,
                      child: const Text(
                        "MeshSense",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 36,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FadeTransition(
                      opacity: _logoFade,
                      child: Text(
                        "Smart Home System",
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.6),
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          letterSpacing: 4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ─── Status-Text + Loading unten ───
              Positioned(
                bottom: 60,
                left: 0,
                right: 0,
                child: FadeTransition(
                  opacity: _logoFade,
                  child: Column(
                    children: [
                      SizedBox(
                        width: 30,
                        height: 30,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            const Color(0xFF00BCD4).withOpacity(0.8),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: Text(
                          _statusText,
                          key: ValueKey(_statusText),
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.7),
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ─── Version unten ───
              Positioned(
                bottom: 20,
                left: 0,
                right: 0,
                child: FadeTransition(
                  opacity: _logoFade,
                  child: Text(
                    "Version 1.0",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.3),
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
// CUSTOM PAINTER für Mesh-Netzwerk Animation
// ═══════════════════════════════════════════════════════════
class MeshNetworkPainter extends CustomPainter {
  final double progress;

  MeshNetworkPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2.5;

    // 6 Mesh-Knoten im Kreis arrangiert
    final nodes = <Offset>[];
    for (int i = 0; i < 6; i++) {
      final angle = (i * 60 - 90) * pi / 180;
      nodes.add(Offset(
        center.dx + radius * cos(angle),
        center.dy + radius * sin(angle),
      ));
    }

    // ─── Verbindungslinien zwischen Knoten ───
    final linePaint = Paint()
      ..color = const Color(0xFF00BCD4).withOpacity(0.15)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    for (int i = 0; i < nodes.length; i++) {
      for (int j = i + 1; j < nodes.length; j++) {
        canvas.drawLine(nodes[i], nodes[j], linePaint);
      }
    }

    // ─── Pulsierende Knoten ───
    for (int i = 0; i < nodes.length; i++) {
      final phase = (progress + i * 0.15) % 1.0;
      final pulseRadius = 8 + (phase * 12);
      final pulseOpacity = (1.0 - phase).clamp(0.0, 1.0);

      // Pulse-Ring
      final pulsePaint = Paint()
        ..color = const Color(0xFF00BCD4).withOpacity(pulseOpacity * 0.4)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(nodes[i], pulseRadius, pulsePaint);

      // Knoten-Core
      final corePaint = Paint()
        ..color = const Color(0xFF00BCD4)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(nodes[i], 5, corePaint);

      // Knoten-Inner-Glow
      final glowPaint = Paint()
        ..color = Colors.white.withOpacity(0.8)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(nodes[i], 2, glowPaint);
    }

    // ─── Zentraler Master-Knoten ───
    final masterPulse = (progress * 2) % 1.0;
    final masterRadius = 12 + (masterPulse * 15);
    final masterOpacity = (1.0 - masterPulse).clamp(0.0, 1.0);

    final masterPulsePaint = Paint()
      ..color = const Color(0xFF00E5FF).withOpacity(masterOpacity * 0.6)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, masterRadius, masterPulsePaint);
  }

  @override
  bool shouldRepaint(MeshNetworkPainter oldDelegate) =>
      oldDelegate.progress != progress;
}