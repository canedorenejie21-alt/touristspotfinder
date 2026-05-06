import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'auth_page.dart';
import 'home_page.dart';

class AppPalette {
  static const bg = Color(0xFFF3EFE4);
  static const paper = Color(0xF2FFFAF1);
  static const ink = Color(0xFF17313D);
  static const muted = Color(0xFF5E716D);
  static const line = Color(0x2417313D);
  static const accent = Color(0xFF0A7B83);
  static const accentStrong = Color(0xFF0D5B67);
  static const accentSoft = Color(0xFFD7F0EB);
  static const sun = Color(0xFFFFB15C);
  static const rose = Color(0xFFD96851);
  static const blue = Color(0xFF1877F2);
}

class TourismGuideApp extends StatelessWidget {
  const TourismGuideApp({
    super.key,
    this.enableBoot = true,
    this.enableRemoteTiles = true,
  });

  final bool enableBoot;
  final bool enableRemoteTiles;

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppPalette.accent,
        primary: AppPalette.accent,
        secondary: AppPalette.sun,
        surface: Colors.white,
      ),
      scaffoldBackgroundColor: AppPalette.bg,
      useMaterial3: true,
      textTheme: GoogleFonts.manropeTextTheme(),
    );

    return MaterialApp(
      title: 'Tourism Guide PH',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        textTheme: GoogleFonts.manropeTextTheme(base.textTheme).copyWith(
          headlineLarge: GoogleFonts.dmSerifDisplay(
            color: AppPalette.ink,
            fontSize: 54,
            height: 1.04,
            fontWeight: FontWeight.w400,
          ),
          headlineMedium: GoogleFonts.dmSerifDisplay(
            color: AppPalette.ink,
            fontSize: 32,
            height: 1.08,
            fontWeight: FontWeight.w400,
          ),
          titleLarge: GoogleFonts.dmSerifDisplay(
            color: AppPalette.ink,
            fontSize: 26,
            height: 1.08,
            fontWeight: FontWeight.w400,
          ),
          bodyLarge: GoogleFonts.manrope(
            color: AppPalette.ink,
            fontSize: 16,
            height: 1.6,
          ),
          bodyMedium: GoogleFonts.manrope(
            color: AppPalette.muted,
            fontSize: 14,
            height: 1.55,
          ),
        ),
      ),
      home: enableBoot
          ? AuthPage(
              homeEnableBoot: enableBoot,
              homeEnableRemoteTiles: enableRemoteTiles,
            )
          : TourismHomePage(
              enableBoot: enableBoot,
              enableRemoteTiles: enableRemoteTiles,
            ),
    );
  }
}
