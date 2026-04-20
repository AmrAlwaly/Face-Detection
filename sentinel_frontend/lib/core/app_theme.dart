import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {

  // استخراج ألوان منصات الأمن السيبراني من صور التصميم الأصلية
  static const Color background = Color(0xFF0B1015);
  static const Color surface = Color(0xFF141A22);
  
  // الأخضر المضيء لحالات الاستقرار والاتصال
  static const Color neonGreen = Color(0xFF10B981);
  
  // الأحمر الصارخ لتنبيهات الخطر وحالات الانقطاع
  static const Color neonRed = Color(0xFFEF4444);
  
  static const Color textPrimary = Colors.white;
  static const Color textSecondary = Color(0xFF94A3B8);

  static ThemeData get darkTheme {
    return ThemeData(
      // فرض النمط الداكن على كل مكونات التطبيق كإعداد افتراضي
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      primaryColor: neonGreen,
      
      colorScheme: const ColorScheme.dark(
        primary: neonGreen,
        secondary: surface,
        error: neonRed,
        surface: surface,
      ),
      
      cardColor: surface,
      
      // استخدام خطوط الإنترنت لتوحيد الشكل الحديث عبر كل الأجهزة
      textTheme: GoogleFonts.interTextTheme().apply(
        bodyColor: textPrimary,
        displayColor: textPrimary,
      ),
      
      // تقييس تصميم الأزرار المرتفعة على مستوى التطبيق لتبدو متجانسة
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: neonGreen,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        ),
      ),
    );
  }
}
