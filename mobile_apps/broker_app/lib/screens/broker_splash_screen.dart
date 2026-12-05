import 'dart:async';
import 'package:flutter/material.dart';
import '../core/theme.dart';

class BhumiPartnerSplashScreen extends StatefulWidget {
  final VoidCallback onComplete;
  final Duration duration;

  const BhumiPartnerSplashScreen({
    super.key,
    required this.onComplete,
    this.duration = const Duration(milliseconds: 2000),
  });

  @override
  State<BhumiPartnerSplashScreen> createState() => _BhumiPartnerSplashScreenState();
}

class _BhumiPartnerSplashScreenState extends State<BhumiPartnerSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeIn;
  late final Animation<double> _scale;
  Timer? _timer;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
    _fadeIn = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _scale = Tween<double>(begin: 0.84, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );
    _controller.forward();
    _timer = Timer(widget.duration, _finish);
  }

  void _finish() {
    if (_completed || !mounted) return;
    _completed = true;
    widget.onComplete();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: BrokerTheme.heroGradient),
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _PartnerGridPainter())),
            Positioned(
              top: -80,
              right: -60,
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [BrokerTheme.gold.withValues(alpha: 0.24), Colors.transparent],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _finish,
                        style: TextButton.styleFrom(foregroundColor: Colors.white70),
                        child: const Text('Skip'),
                      ),
                    ),
                    const Spacer(),
                    FadeTransition(
                      opacity: _fadeIn,
                      child: ScaleTransition(
                        scale: _scale,
                        child: const BhumiPartnerLogoMark(size: 102),
                      ),
                    ),
                    const SizedBox(height: 26),
                    FadeTransition(
                      opacity: _fadeIn,
                      child: Column(
                        children: [
                          const Text(
                            'BHUMI PARTNER',
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: 4.5,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: BrokerTheme.gold.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: BrokerTheme.gold.withValues(alpha: 0.55)),
                            ),
                            child: const Text(
                              'Authorized Broker Advisory Workspace',
                              style: TextStyle(
                                color: BrokerTheme.goldBright,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            'Manage assigned inventory, convert verified leads,\nand track transparent multi-tier commissions.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    FadeTransition(
                      opacity: _fadeIn,
                      child: Column(
                        children: [
                          const Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              _PartnerPill(Icons.apartment, 'Assigned Deals'),
                              _PartnerPill(Icons.calculate, 'Slab Simulator'),
                              _PartnerPill(Icons.hub, '3-Tier Network'),
                            ],
                          ),
                          const SizedBox(height: 24),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: SizedBox(
                              width: 140,
                              height: 4,
                              child: AnimatedBuilder(
                                animation: _controller,
                                builder: (_, _) => LinearProgressIndicator(
                                  value: _controller.value,
                                  backgroundColor: Colors.white12,
                                  valueColor: const AlwaysStoppedAnimation<Color>(BrokerTheme.goldBright),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Property Network Executive Suite',
                            style: TextStyle(color: Colors.white54, fontSize: 11, letterSpacing: 0.6),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PartnerPill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _PartnerPill(this.icon, this.label);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: BrokerTheme.goldBright),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _PartnerGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.04)
      ..strokeWidth = 1;
    const step = 44.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
