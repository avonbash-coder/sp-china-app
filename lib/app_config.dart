import 'package:flutter/material.dart';

class AppConfig {
  // Ключи из GitHub Secrets
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String proxyApiKey = String.fromEnvironment('PROXY_API_KEY');
  static const String zaiApiKey = String.fromEnvironment('ZAI_API_KEY', defaultValue: '');

  // Фирменная тёмная палитра (без белого и синего)
  static const Color bgDark = Color(0xFF0F0F13);
  static const Color cardDark = Color(0xFF1A1A22);
  static const Color fieldDark = Color(0xFF141419);
  static const Color borderDark = Color(0xFF2A2A35);
  static const Color gradStart = Color(0xFFC842E6);
  static const Color gradEnd = Color(0xFF6B34E8);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFA0A0B2);
  static const Color successGreen = Color(0xFF22C55E);
  static const Color warningAmber = Color(0xFFF59E0B);

  static const LinearGradient brandGradient = LinearGradient(
    colors: [gradStart, gradEnd],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Тарифы ТК «Луч» до Стерлитамака (по 4 группам до 100 кг)
  static final Map<String, List<int>> luchTariffs = {
    'Костанай': List<int>.of({475, 825, 1650, 2970}),
    'Рудный': List<int>.of({540, 940, 1880, 3390}),
    'Астана': List<int>.of({475, 825, 1650, 2970}),
    'Петропавловск': List<int>.of({610, 1060, 2120, 3820}),
    'Алматы': List<int>.of({710, 1235, 2475, 4455}),
  };
  // Определение индекса весовой/объёмной группы ТК «Луч» (0..3)
  static int getLuchGroupIndex(double weightKg, double volumeM3) {
    int wGroup = 0;
    if (weightKg > 60) {
      wGroup = 3;
    } else if (weightKg > 30) {
      wGroup = 2;
    } else if (weightKg > 3) {
      wGroup = 1;
    }

    int vGroup = 0;
    if (volumeM3 > 0.25) {
      vGroup = 3;
    } else if (volumeM3 > 0.125) {
      vGroup = 2;
    } else if (volumeM3 > 0.004) {
      vGroup = 1;
    }

    return wGroup > vGroup ? wGroup : vGroup;
  }

  static int getLuchBasePrice(String city, double weightKg, double volumeM3) {
    final rates = luchTariffs[city] ?? luchTariffs['Костанай']!;
    final idx = getLuchGroupIndex(weightKg, volumeM3);
    return rates[idx];
  }

  // Точная формула страховки ТК «Луч» (минимум 3000 ₽, целые числа)
  static int calcLuchInsurance(int declaredValueRub) {
    final val = declaredValueRub < 3000 ? 3000 : declaredValueRub;
    if (val <= 4100) return 20;
    if (val < 10000) {
      // 0.5% с банковским округлением до ближайшего чётного целого
      final raw = val * 0.005;
      final floorVal = raw.floor();
      final diff = raw - floorVal;
      if ((diff - 0.5).abs() < 1e-9) {
        return floorVal.isEven ? floorVal : floorVal + 1;
      }
      return raw.round();
    }
    // От 10 000 ₽ и выше -> 0.51%
    return (val * 0.0051).round();
  }

  // Форматирование денег до копейки с запятой
  static String formatMoney(double val) {
    return val.toStringAsFixed(2).replaceAll('.', ',');
  }
}
