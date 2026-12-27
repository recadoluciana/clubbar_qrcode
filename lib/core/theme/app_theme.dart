import 'package:flutter/material.dart';

import '../services/cargo_operacional.dart';
import 'clubbar_colors.dart';

class AppTheme {
  static ThemeData paraCargo(CargoOperacional? cargo) {
    final cor = switch (cargo) {
      CargoOperacional.barman ||
      CargoOperacional.waiter => const Color(0xFF795036),
      CargoOperacional.ticketman => const Color(0xFF6B3CB0),
      CargoOperacional.cashier => const Color(0xFFB32630),
      CargoOperacional.motoboy => const Color(0xFFAA4A09),
      null => ClubbarColors.amareloCerveja,
    };
    final cores = ColorScheme.fromSeed(seedColor: cor).copyWith(
      primary: cor,
      onPrimary: cargo == null ? Colors.black : Colors.white,
    );
    final tipografia = ThemeData.light().typography;
    return ThemeData(
      useMaterial3: true,

      scaffoldBackgroundColor: Colors.white,

      typography: tipografia.copyWith(
        englishLike: tipografia.englishLike.apply(fontSizeFactor: 0.92),
      ),

      colorScheme: cores,

      appBarTheme: AppBarTheme(
        backgroundColor: cargo == null ? Colors.black : cores.primary,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
      ),

      cardTheme: const CardThemeData(color: Colors.white, elevation: 2),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cores.primary, width: 2),
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: cores.primary,
          foregroundColor: cores.onPrimary,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: cores.primary,
          foregroundColor: cores.onPrimary,
          textStyle: const TextStyle(fontSize: 13),
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: cores.primary,
        foregroundColor: cores.onPrimary,
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(color: cores.primary),

      navigationBarTheme: NavigationBarThemeData(
        indicatorColor: cores.primaryContainer,
        iconTheme: WidgetStatePropertyAll(
          IconThemeData(color: cores.onPrimaryContainer),
        ),
      ),
    );
  }

  static ThemeData get dark {
    return ThemeData.dark();
  }
}
