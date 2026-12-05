import 'package:flutter/material.dart';
import '../models/property.dart';

class AppTheme {
  static const Color navyDeep = Color(0xFF09182E);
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
          centerTitle: false,
          titleTextStyle: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: Colors.white,
            letterSpacing: -0.2,
          ),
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
            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.2),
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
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
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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

class BhumiLogoMark extends StatelessWidget {
  final double size;
  final bool showBorder;

  const BhumiLogoMark({super.key, this.size = 48, this.showBorder = true});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppTheme.heroGradient,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: showBorder ? Border.all(color: AppTheme.goldBright, width: size >= 64 ? 2.2 : 1.5) : null,
        boxShadow: [
          BoxShadow(
            color: AppTheme.gold.withValues(alpha: 0.28),
            blurRadius: size * 0.35,
            offset: Offset(0, size * 0.1),
          ),
        ],
      ),
      child: CustomPaint(
        painter: _BhumiMarkPainter(),
      ),
    );
  }
}

class _BhumiMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paintGold = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppTheme.goldBright, AppTheme.gold],
      ).createShader(Rect.fromLTWH(0, 0, w, h))
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.07).clamp(1.6, 5.5)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Outer land diamond / plot boundary
    final roof = Path()
      ..moveTo(w * 0.22, h * 0.48)
      ..lineTo(w * 0.5, h * 0.22)
      ..lineTo(w * 0.78, h * 0.48);
    canvas.drawPath(roof, paintGold);

    // Architectural walls
    final base = Path()
      ..moveTo(w * 0.30, h * 0.44)
      ..lineTo(w * 0.30, h * 0.74)
      ..lineTo(w * 0.70, h * 0.74)
      ..lineTo(w * 0.70, h * 0.44);
    canvas.drawPath(base, paintGold);

    // Center gold keystone / pillar dot
    final pillarPaint = Paint()
      ..color = AppTheme.goldBright
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.5, h * 0.61), width: w * 0.14, height: h * 0.24),
        Radius.circular(w * 0.04),
      ),
      pillarPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class BhumiSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const BhumiSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.navy,
                  letterSpacing: -0.3,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: const TextStyle(fontSize: 12, color: AppTheme.mutedText)),
              ],
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.navy,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(actionLabel!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(width: 2),
                const Icon(Icons.arrow_forward_ios, size: 12),
              ],
            ),
          ),
      ],
    );
  }
}

class BhumiStatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final Color? background;

  const BhumiStatusPill({
    super.key,
    required this.label,
    this.color = AppTheme.navy,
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
  if (n >= 10000000) {
    return '₹${(n / 10000000).toStringAsFixed(2)} Cr';
  }
  if (n >= 100000) {
    return '₹${(n / 100000).toStringAsFixed(2)} L';
  }
  if (n >= 1000) {
    return '₹${(n / 1000).toStringAsFixed(1)} K';
  }
  return '₹${n.toStringAsFixed(0)}';
}

String categoryLabel(String raw) {
  switch (raw) {
    case 'residential_plot':
      return 'Residential Plot';
    case 'flat_apartment':
      return 'Apartment';
    case 'independent_house':
      return 'Independent House';
    case 'commercial':
      return 'Commercial';
    default:
      return raw.replaceAll('_', ' ');
  }
}

String? pricePerSqftText(PublicProperty p) {
  final area = p.builtUpAreaSqft ?? p.plotSizeSqft;
  if (area == null || area <= 0 || p.askingPrice <= 0) return null;
  final rate = (p.askingPrice / area).round();
  return '₹$rate / sq.ft';
}
