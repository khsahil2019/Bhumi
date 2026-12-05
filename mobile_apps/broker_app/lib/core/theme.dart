import 'package:flutter/material.dart';

class BrokerTheme {
  static const Color navyDeep = Color(0xFF061121);
  static const Color navy = Color(0xFF0F2544);
  static const Color navySoft = Color(0xFF1B3B6B);
  static const Color gold = Color(0xFFC9A227);
  static const Color goldBright = Color(0xFFE4C04A);
  static const Color goldSoft = Color(0xFFFBF4DC);
  static const Color lightGrey = Color(0xFFF5F7FA);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color slateText = Color(0xFF1E293B);
  static const Color mutedText = Color(0xFF64748B);
  static const Color border = Color(0xFFE2E8F0);
  static const Color emerald = Color(0xFF0F9D58);
  static const Color emeraldSoft = Color(0xFFE8F8F0);
  static const Color crimson = Color(0xFFDC2626);
  static const Color amber = Color(0xFFD97706);

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navyDeep, navy, navySoft],
  );

  static const LinearGradient goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [goldBright, gold],
  );

  static ThemeData get lightTheme => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: navy,
          primary: navy,
          secondary: gold,
          surface: surface,
          onPrimary: Colors.white,
          onSecondary: navyDeep,
          onSurface: slateText,
        ),
        scaffoldBackgroundColor: lightGrey,
        appBarTheme: const AppBarTheme(
          backgroundColor: navyDeep,
          foregroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        cardTheme: CardThemeData(
          color: surface,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: border),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: surface,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          labelStyle: const TextStyle(color: mutedText, fontSize: 14),
          hintStyle: const TextStyle(color: mutedText, fontSize: 14),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: navy, width: 1.6),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: crimson),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: crimson, width: 1.6),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: navy,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: navy,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: navy,
            side: const BorderSide(color: border, width: 1.3),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: lightGrey,
          selectedColor: navy,
          labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: slateText),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: border),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: navyDeep,
          contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
        ),
        dividerTheme: const DividerThemeData(color: border, thickness: 1),
      );
}

class BhumiPartnerLogoMark extends StatelessWidget {
  final double size;
  final bool showBorder;

  const BhumiPartnerLogoMark({super.key, this.size = 48, this.showBorder = true});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: BrokerTheme.heroGradient,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: showBorder ? Border.all(color: BrokerTheme.goldBright, width: size >= 64 ? 2.2 : 1.5) : null,
        boxShadow: [
          BoxShadow(
            color: BrokerTheme.gold.withValues(alpha: 0.28),
            blurRadius: size * 0.35,
            offset: Offset(0, size * 0.1),
          ),
        ],
      ),
      child: CustomPaint(painter: _PartnerMarkPainter()),
    );
  }
}

class _PartnerMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paintGold = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [BrokerTheme.goldBright, BrokerTheme.gold],
      ).createShader(Rect.fromLTWH(0, 0, w, h))
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.068).clamp(1.5, 5.2)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Diamond shield border inside badge
    final diamond = Path()
      ..moveTo(w * 0.50, h * 0.14)
      ..lineTo(w * 0.85, h * 0.49)
      ..lineTo(w * 0.50, h * 0.84)
      ..lineTo(w * 0.15, h * 0.49)
      ..close();
    canvas.drawPath(diamond, paintGold..strokeWidth = (w * 0.05).clamp(1.2, 4.0));

    // Upper chevron
    final c1 = Path()
      ..moveTo(w * 0.31, h * 0.49)
      ..lineTo(w * 0.50, h * 0.30)
      ..lineTo(w * 0.69, h * 0.49);
    canvas.drawPath(c1, paintGold..strokeWidth = (w * 0.068).clamp(1.5, 5.0));

    // Lower chevron
    final c2 = Path()
      ..moveTo(w * 0.36, h * 0.60)
      ..lineTo(w * 0.50, h * 0.46)
      ..lineTo(w * 0.64, h * 0.60);
    canvas.drawPath(c2, paintGold..strokeWidth = (w * 0.062).clamp(1.4, 4.4));

    // Core jewel diamond
    final core = Path()
      ..moveTo(w * 0.50, h * 0.59)
      ..lineTo(w * 0.57, h * 0.66)
      ..lineTo(w * 0.50, h * 0.73)
      ..lineTo(w * 0.43, h * 0.66)
      ..close();
    canvas.drawPath(core, Paint()..color = BrokerTheme.goldBright);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class BrokerStatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final Color? background;

  const BrokerStatusPill({
    super.key,
    required this.label,
    this.color = BrokerTheme.navy,
    this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color, letterSpacing: 0.2),
      ),
    );
  }
}

String formatINR(dynamic value) {
  final num n = num.tryParse(value?.toString() ?? '0') ?? 0;
  if (n >= 10000000) return '₹${(n / 10000000).toStringAsFixed(2)} Cr';
  if (n >= 100000) return '₹${(n / 100000).toStringAsFixed(2)} L';
  if (n >= 1000) return '₹${(n / 1000).toStringAsFixed(1)} K';
  return '₹${n.toStringAsFixed(0)}';
}
