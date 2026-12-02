import 'package:flutter/material.dart';

class Cores {
  static const verde = Color(0xFF1B3F36);
  static const laranja = Color(0xFFC8562C);
  static const fundo = Color(0xFFF6F4EE);
  static const sucessoBg = Color(0xFFE6F1EA);
  static const sucesso = Color(0xFF2A6B4F);
  static const erroBg = Color(0xFFFDE8E6);
  static const erro = Color(0xFFB3261E);
  static const alertaBg = Color(0xFFFFF1CC);
  static const alerta = Color(0xFF8A5A00);
}

ThemeData temaApp() => ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: Cores.fundo,
      colorScheme: ColorScheme.fromSeed(
        seedColor: Cores.verde,
        primary: Cores.verde,
        secondary: Cores.laranja,
        surface: Cores.fundo,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Cores.fundo,
        foregroundColor: Cores.verde,
        elevation: 0,
      ),
      cardTheme: const CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16))),
      ),
    );

/// Formata centavos: 365000 -> "R$ 3.650,00"
String brl(int centavos) {
  final neg = centavos < 0;
  final absoluto = centavos.abs();
  final inteiro = (absoluto ~/ 100).toString()
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => '.');
  final fracao = (absoluto % 100).toString().padLeft(2, '0');
  return '${neg ? '- ' : ''}R\$ $inteiro,$fracao';
}
