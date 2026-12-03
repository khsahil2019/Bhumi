import 'package:flutter/material.dart';

class AppTheme {
  static const Color navy = Color(0xFF0F2544);
  static const Color gold = Color(0xFFC9A227);
  static const Color lightGrey = Color(0xFFF4F6F9);
  static const Color slateText = Color(0xFF1E293B);

  static ThemeData get lightTheme => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: navy,
          primary: navy,
          secondary: gold,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: lightGrey,
        appBarTheme: const AppBarTheme(
          backgroundColor: navy,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 1,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
}

String formatINR(dynamic value) {
  final num n = num.tryParse(value?.toString() ?? '0') ?? 0;
  if (n >= 10000000) {
    return '₹${(n / 10000000).toStringAsFixed(2)} Cr';
  }
  if (n >= 100000) {
    return '₹${(n / 100000).toStringAsFixed(2)} L';
  }
  return '₹${n.toStringAsFixed(0)}';
}
