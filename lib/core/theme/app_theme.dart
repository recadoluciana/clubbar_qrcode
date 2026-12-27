import 'package:flutter/material.dart';

import '../services/cargo_operacional.dart';
import 'clubbar_colors.dart';

class AppTheme {
  static ThemeData paraCargo(
    CargoOperacional? cargo, {
    String? nomeLoja,
    String? logoLoja,
  }) {
    final cor = switch (cargo) {
      CargoOperacional.barman ||
      CargoOperacional.waiter => const Color(0xFF795036),
      CargoOperacional.ticketman => const Color(0xFF6B3CB0),
      CargoOperacional.cashier => const Color(0xFFB32630),
      CargoOperacional.motoboy => const Color(0xFFAA4A09),
      null => ClubbarColors.cinzaClubbarX,
    };
    final cores = ColorScheme.fromSeed(
      seedColor: cor,
    ).copyWith(primary: cor, onPrimary: ClubbarColors.branco);
    final tipografia = ThemeData.light().typography;
    return ThemeData(
      useMaterial3: true,

      scaffoldBackgroundColor: Colors.white,

      typography: tipografia.copyWith(
        englishLike: tipografia.englishLike.apply(fontSizeFactor: 0.92),
      ),

      colorScheme: cores,
      extensions: [
        if (cargo != null)
          MarcaOperacional(cargo, nomeLoja: nomeLoja, logoLoja: logoLoja),
      ],

      appBarTheme: AppBarTheme(
        backgroundColor: cores.primary,
        foregroundColor: cores.onPrimary,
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

class MarcaOperacional extends ThemeExtension<MarcaOperacional> {
  const MarcaOperacional(this.cargo, {this.nomeLoja, this.logoLoja});

  final CargoOperacional cargo;
  final String? nomeLoja;
  final String? logoLoja;

  String get coruja => 'assets/images/coruja_${cargo.name}.png';

  @override
  MarcaOperacional copyWith({
    CargoOperacional? cargo,
    String? nomeLoja,
    String? logoLoja,
  }) => MarcaOperacional(
    cargo ?? this.cargo,
    nomeLoja: nomeLoja ?? this.nomeLoja,
    logoLoja: logoLoja ?? this.logoLoja,
  );

  @override
  MarcaOperacional lerp(covariant MarcaOperacional? other, double t) =>
      t < 0.5 ? this : other ?? this;
}
