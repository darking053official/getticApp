// ============================================================
// lib/core/design_tokens.dart
// (.txt olarak verildi. Projeye eklerken adını design_tokens.dart yapın.)
// Gettic tasarım token'ları: boşluk, köşe yuvarlaklığı, yazı boyutu, süre.
// Renkler theme.dart içinde (AppColors) kalır. Bu dosya renk dışı ölçüleri tek yerde toplar.
// Kural: ekranlarda sayı yazmak yerine buradaki sabitleri kullanın.
// ============================================================

import 'package:flutter/material.dart';

/// Boşluk ölçeği (4 piksel tabanlı)
class AppSpacing {
  AppSpacing._();
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Köşe yuvarlaklığı
class AppRadius {
  AppRadius._();
  static const double xs = 6;
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double pill = 999;

  static BorderRadius get card => BorderRadius.circular(lg);
  static BorderRadius get control => BorderRadius.circular(md);
}


/// Ekranlarda kullanılan yuvarlaklık değerleri (birebir karşılık, görünüm değişmez)
class AppR {
  AppR._();
  static const BorderRadius r2 = BorderRadius.all(Radius.circular(2));
  static const BorderRadius r6 = BorderRadius.all(Radius.circular(6));
  static const BorderRadius r8 = BorderRadius.all(Radius.circular(8));
  static const BorderRadius r10 = BorderRadius.all(Radius.circular(10));
  static const BorderRadius r12 = BorderRadius.all(Radius.circular(12));
  static const BorderRadius r16 = BorderRadius.all(Radius.circular(16));
  static const BorderRadius r18 = BorderRadius.all(Radius.circular(18));
  static const BorderRadius r20 = BorderRadius.all(Radius.circular(20));
  static const BorderRadius r24 = BorderRadius.all(Radius.circular(24));
}


/// Boşluk değerleri (ekranlardaki mevcut değerlerin birebir karşılığı)
class AppSpace {
  AppSpace._();
  static const double s2 = 2;
  static const double s4 = 4;
  static const double s6 = 6;
  static const double s8 = 8;
  static const double s10 = 10;
  static const double s12 = 12;
  static const double s14 = 14;
  static const double s16 = 16;
  static const double s18 = 18;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s28 = 28;
  static const double s32 = 32;
}

/// Yazı boyutları (mevcut değerlerin birebir karşılığı)
class AppFont {
  AppFont._();
  static const double f10 = 10;
  static const double f11 = 11;
  static const double f12 = 12;
  static const double f13 = 13;
  static const double f14 = 14;
  static const double f15 = 15;
  static const double f16 = 16;
  static const double f17 = 17;
  static const double f18 = 18;
  static const double f20 = 20;
  static const double f22 = 22;
  static const double f24 = 24;
  static const double f44 = 44;
}

/// Yazı boyutu ölçeği
class AppText {
  AppText._();
  static const double caption = 11;
  static const double small = 12;
  static const double body = 14;
  static const double bodyLarge = 15.5;
  static const double title = 17;
  static const double display = 44;
}

/// Hareket süreleri
class AppMotion {
  AppMotion._();
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 400);
}

/// Marka ve çıkartma renkleri: sabit değerler tek yerde (const).
/// Temaya bağlı renkler (arka plan, yazı) AppColors üzerinden okunur.
class AppBrand {
  AppBrand._();
  static const Color c0891B2 = Color(0xFF0891B2);
  static const Color c0A0A0F = Color(0xFF0A0A0F);
  static const Color c0B0B10 = Color(0xFF0B0B10);
  static const Color c0D9488 = Color(0xFF0D9488);
  static const Color c0F2027 = Color(0xFF0F2027);
  static const Color c0F3D2E = Color(0xFF0F3D2E);
  static const Color c134E5E = Color(0xFF134E5E);
  static const Color c14B8A6 = Color(0xFF14B8A6);
  static const Color c15803D = Color(0xFF15803D);
  static const Color c16A34A = Color(0xFF16A34A);
  static const Color c1A0B1F = Color(0xFF1A0B1F);
  static const Color c1A1033 = Color(0xFF1A1033);
  static const Color c1D4ED8 = Color(0xFF1D4ED8);
  static const Color c22C55E = Color(0xFF22C55E);
  static const Color c2563EB = Color(0xFF2563EB);
  static const Color c2C5364 = Color(0xFF2C5364);
  static const Color c2F0743 = Color(0xFF2F0743);
  static const Color c3B82F6 = Color(0xFF3B82F6);
  static const Color c41295A = Color(0xFF41295A);
  static const Color c475569 = Color(0xFF475569);
  static const Color c4A1942 = Color(0xFF4A1942);
  static const Color c60A5FA = Color(0xFF60A5FA);
  static const Color c67E8F9 = Color(0xFF67E8F9);
  static const Color c7C3AED = Color(0xFF7C3AED);
  static const Color c86EFAC = Color(0xFF86EFAC);
  static const Color c8B5CF6 = Color(0xFF8B5CF6);
  static const Color c92400E = Color(0xFF92400E);
  static const Color c93C5FD = Color(0xFF93C5FD);
  static const Color c94A3B8 = Color(0xFF94A3B8);
  static const Color cA855F7 = Color(0xFFA855F7);
  static const Color cC4B5FD = Color(0xFFC4B5FD);
  static const Color cD6B48A = Color(0xFFD6B48A);
  static const Color cDB2777 = Color(0xFFDB2777);
  static const Color cE81123 = Color(0xFFE81123);
  static const Color cEA580C = Color(0xFFEA580C);
  static const Color cEC4899 = Color(0xFFEC4899);
  static const Color cEF4444 = Color(0xFFEF4444);
  static const Color cF472B6 = Color(0xFFF472B6);
  static const Color cF59E0B = Color(0xFFF59E0B);
  static const Color cF97316 = Color(0xFFF97316);
  static const Color cFB923C = Color(0xFFFB923C);
  static const Color cFBCFE8 = Color(0xFFFBCFE8);
  static const Color cFDE68A = Color(0xFFFDE68A);
}