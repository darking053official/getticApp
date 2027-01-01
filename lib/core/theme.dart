// ============================================================
// lib/core/theme.dart
// (.txt olarak verildi. Projeye eklerken adını theme.dart yapın.)
// Modern tema: daha canlı marka rengi, yumuşak yüzeyler, yuvarlak köşeler,
// hafif kenarlıklar, sıkı başlık tipografisi.
// Sayfalardaki isimler (AppTheme.primary, context.appColors vb.) aynen korunur.
// ============================================================

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'design_tokens.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// ============================================================
// RENK PALETİ (açık ve koyu tema için ayrı değerler)
// Sayfalarda: final c = context.appColors; ... c.surface
// ============================================================
@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color background; // Ana arka plan
  final Color surface; // Kartlar, AppBar, alt menü, sheet
  final Color surfaceVariant; // Input alanları, pasif kutular
  final Color border; // Kenarlıklar, ayraçlar
  final Color primary; // Marka / vurgu rengi
  final Color textPrimary; // Ana yazı
  final Color textSecondary; // İkincil yazı
  final Color textHint; // Placeholder
  final Color online; // Çevrimiçi noktası
  final Color danger; // Hata / silme

  const AppColors({
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.border,
    required this.primary,
    required this.textPrimary,
    required this.textSecondary,
    required this.textHint,
    required this.online,
    required this.danger,
  });

  /// Koyu tema: derin lacivert-siyah zemin, canlı violet vurgu
  static const AppColors dark = AppColors(
    background: Color(0xFF000000),
    surface: Color(0xFF0A0A0A),
    surfaceVariant: Color(0xFF141414),
    border: Color(0xFF262626),
    primary: Color(0xFF52525B),
    textPrimary: Color(0xFFF4F4F5),
    textSecondary: Color(0xFFA1A1AA),
    textHint: Color(0xFF71717A),
    online: Color(0xFF34D399),
    danger: Color(0xFFF87171),
  );

  // ==========================================
  // KOYU TEMA PALETLERİ (Off-Black / Tinted Dark)
  // Saf siyah yerine hafif renk alt tonlu çok koyu zeminler.
  // ==========================================
  static const AppColors _lacivert = AppColors(
    background: Color(0xFF0A0E1A),
    surface: Color(0xFF111729),
    surfaceVariant: Color(0xFF1A2238),
    border: Color(0xFF222C45),
    primary: Color(0xFF60A5FA),
    textPrimary: Color(0xFFEEF2FF),
    textSecondary: Color(0xFFA5B0CC),
    textHint: Color(0xFF6B7691),
    online: Color(0xFF34D399),
    danger: Color(0xFFF87171),
  );

  static const AppColors _mirdum = AppColors(
    background: Color(0xFF0F0A14),
    surface: Color(0xFF181122),
    surfaceVariant: Color(0xFF241A31),
    border: Color(0xFF302540),
    primary: Color(0xFF52525B),
    textPrimary: Color(0xFFF5EEFF),
    textSecondary: Color(0xFFB3A3CC),
    textHint: Color(0xFF776A8C),
    online: Color(0xFF34D399),
    danger: Color(0xFFF87171),
  );

  static const AppColors _cam = AppColors(
    background: Color(0xFF09110D),
    surface: Color(0xFF0F1A14),
    surfaceVariant: Color(0xFF172620),
    border: Color(0xFF203129),
    primary: Color(0xFF4ADE80),
    textPrimary: Color(0xFFECFDF3),
    textSecondary: Color(0xFF9FBFAE),
    textHint: Color(0xFF66807A),
    online: Color(0xFF34D399),
    danger: Color(0xFFF87171),
  );

  static const AppColors _kahve = AppColors(
    background: Color(0xFF120E0B),
    surface: Color(0xFF1B1612),
    surfaceVariant: Color(0xFF26201B),
    border: Color(0xFF332A23),
    primary: Color(0xFFFB923C),
    textPrimary: Color(0xFFFBF3EC),
    textSecondary: Color(0xFFC2AE9C),
    textHint: Color(0xFF857364),
    online: Color(0xFF34D399),
    danger: Color(0xFFF87171),
  );

  static const AppColors _okyanus = AppColors(
    background: Color(0xFF07111A),
    surface: Color(0xFF0D1B26),
    surfaceVariant: Color(0xFF15283A),
    border: Color(0xFF1E3446),
    primary: Color(0xFF38BDF8),
    textPrimary: Color(0xFFECF7FF),
    textSecondary: Color(0xFF9DB8CC),
    textHint: Color(0xFF627D91),
    online: Color(0xFF34D399),
    danger: Color(0xFFF87171),
  );

  static const AppColors _bordo = AppColors(
    background: Color(0xFF140A0D),
    surface: Color(0xFF1E1116),
    surfaceVariant: Color(0xFF2A181E),
    border: Color(0xFF3A222A),
    primary: Color(0xFFF472B6),
    textPrimary: Color(0xFFFFF0F6),
    textSecondary: Color(0xFFCCA3B4),
    textHint: Color(0xFF8C6A78),
    online: Color(0xFF34D399),
    danger: Color(0xFFF87171),
  );

  static const AppColors _zeytin = AppColors(
    background: Color(0xFF0E0F09),
    surface: Color(0xFF17190F),
    surfaceVariant: Color(0xFF21241A),
    border: Color(0xFF2E3223),
    primary: Color(0xFFA3E635),
    textPrimary: Color(0xFFF7FBEA),
    textSecondary: Color(0xFFB5BE9C),
    textHint: Color(0xFF7A8265),
    online: Color(0xFF34D399),
    danger: Color(0xFFF87171),
  );

  static const AppColors _teal = AppColors(
    background: Color(0xFF08100F),
    surface: Color(0xFF0E1A19),
    surfaceVariant: Color(0xFF162725),
    border: Color(0xFF1F3431),
    primary: Color(0xFF2DD4BF),
    textPrimary: Color(0xFFECFDFB),
    textSecondary: Color(0xFF9CC2BC),
    textHint: Color(0xFF64827D),
    online: Color(0xFF34D399),
    danger: Color(0xFFF87171),
  );

  static const AppColors _gul = AppColors(
    background: Color(0xFF140D11),
    surface: Color(0xFF1D1419),
    surfaceVariant: Color(0xFF281C23),
    border: Color(0xFF36262F),
    primary: Color(0xFFFB7185),
    textPrimary: Color(0xFFFFF1F3),
    textSecondary: Color(0xFFCFA7B2),
    textHint: Color(0xFF8E6F7A),
    online: Color(0xFF34D399),
    danger: Color(0xFFF87171),
  );

  static const AppColors _grafit = AppColors(
    background: Color(0xFF0B0D12),
    surface: Color(0xFF13161E),
    surfaceVariant: Color(0xFF1C202B),
    border: Color(0xFF272C3A),
    primary: Color(0xFF94A3B8),
    textPrimary: Color(0xFFF1F3F8),
    textSecondary: Color(0xFFA4ABBB),
    textHint: Color(0xFF6F7789),
    online: Color(0xFF34D399),
    danger: Color(0xFFF87171),
  );

  /// Palet kimliği -> AppColors (koyu tema için)
  static const Map<String, AppColors> darkPalettes = {
    'classic': dark,
    'lacivert': _lacivert,
    'mirdum': _mirdum,
    'cam': _cam,
    'kahve': _kahve,
    'okyanus': _okyanus,
    'bordo': _bordo,
    'zeytin': _zeytin,
    'teal': _teal,
    'gul': _gul,
    'grafit': _grafit,
  };

  /// Palet kimliği -> ekranda gösterilecek ad
  static const Map<String, String> darkPaletteNames = {
    'classic': 'Klasik Mor',
    'lacivert': 'Gece Laciverti',
    'mirdum': 'Koyu Mürdüm',
    'cam': 'Koyu Çam Yeşili',
    'kahve': 'Koyu Kömür-Kahve',
    'okyanus': 'Gece Okyanusu',
    'bordo': 'Koyu Bordo',
    'zeytin': 'Koyu Zeytin',
    'teal': 'Gece Teali',
    'gul': 'Koyu Gül Kurusu',
    'grafit': 'Gece Grafiti',
  };

  /// Açık tema: temiz beyaz yüzeyler, aynı marka ailesi
  static const AppColors light = AppColors(
    background: Color(0xFFF5F5F9),
    surface: Color(0xFFFFFFFF),
    surfaceVariant: Color(0xFFEEEEF4),
    border: Color(0xFFE2E2EC),
    primary: Color(0xFF27272A),
    textPrimary: Color(0xFF111118),
    textSecondary: Color(0xFF5B5B70),
    textHint: Color(0xFF9B9BAE),
    online: Color(0xFF10B981),
    danger: Color(0xFFEF4444),
  );

  @override
  AppColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceVariant,
    Color? border,
    Color? primary,
    Color? textPrimary,
    Color? textSecondary,
    Color? textHint,
    Color? online,
    Color? danger,
  }) {
    return AppColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      border: border ?? this.border,
      primary: primary ?? this.primary,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textHint: textHint ?? this.textHint,
      online: online ?? this.online,
      danger: danger ?? this.danger,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      border: Color.lerp(border, other.border, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textHint: Color.lerp(textHint, other.textHint, t)!,
      online: Color.lerp(online, other.online, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

/// Kullanım: context.appColors.surface
extension AppThemeContext on BuildContext {
  AppColors get appColors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.dark;
}

class AppTheme {
  // ==========================================
  // ESKİ SABİTLER (geriye dönük uyumluluk)
  // Bunlar KOYU tema değerleridir. Açık temayı destekleyen sayfalarda
  // context.appColors kullanın.
  // ==========================================
  static const Color bgPrimary = Color(0xFF000000);
  static const Color bgSecondary = Color(0xFF0A0A0A);
  static const Color bgTertiary = Color(0xFF141414);
  static const Color accent = Color(0xFF52525B);
  static const Color textPrimary = Color(0xFFF5F5FA);
  static const Color textSecondary = Color(0xFFA1A1AA);
  static const Color border = Color(0xFF262626);
  static const Color online = Color(0xFF34D399);
  static const Color danger = Color(0xFFF87171);

  static const Color background = bgPrimary;
  static const Color surface = bgSecondary;
  static const Color primary = accent;
  static const Color inputBackground = bgTertiary;
  static const Color inputBorder = border;
  static const Color textHint = Color(0xFF6E6E84);

  // ==========================================
  // TEMALAR
  // ==========================================
  // Not: Inter yazı tipi pubspec.yaml'da tanımlı değilse Flutter varsayılanına
  // düşer. Gerçekten kullanmak için pubspec'e fonts bölümü ekleyin.
  static String? _fontFamily = 'Inter';

  static final ThemeData dark = _build(AppColors.dark, Brightness.dark);
  static final ThemeData light = _build(AppColors.light, Brightness.light);

  /// Ayarlardan gelen renk ve yazı tipiyle tema üretir.
  static ThemeData build({
    required Brightness brightness,
    String accent = 'violet',
    String font = 'default',
    String palette = 'classic',
  }) {
    _fontFamily = _fontFamilyFor(font);
    final dark = brightness == Brightness.dark;
    final base = dark
        ? (AppColors.darkPalettes[palette] ?? AppColors.dark)
        : AppColors.light;
    return _build(base.copyWith(primary: _accentFor(accent, dark)), brightness);
  }

  static String? _fontFamilyFor(String key) {
    switch (key) {
      case 'inter':
        return GoogleFonts.inter().fontFamily;
      case 'poppins':
        return GoogleFonts.poppins().fontFamily;
      case 'nunito':
        return GoogleFonts.nunito().fontFamily;
      case 'lora':
        return GoogleFonts.lora().fontFamily;
      case 'montserrat':
        return GoogleFonts.montserrat().fontFamily;
      default:
        return null;
    }
  }

  static Color _accentFor(String key, bool dark) {
    const map = <String, List<Color>>{
      'violet': [Color(0xFF52525B), Color(0xFF27272A)],
      'blue': [Color(0xFF60A5FA), Color(0xFF2563EB)],
      'teal': [Color(0xFF2DD4BF), Color(0xFF0D9488)],
      'pink': [Color(0xFFF472B6), Color(0xFFDB2777)],
      'orange': [Color(0xFFFB923C), Color(0xFFEA580C)],
      'green': [Color(0xFF4ADE80), Color(0xFF16A34A)],
    };
    final pair = map[key] ?? map['violet']!;
    return dark ? pair[0] : pair[1];
  }

  /// Eski API ile uyum için
  static ThemeData get darkTheme => dark;
  static ThemeData get lightTheme => light;

  /// Ayarlar sayfasındaki "Tema" seçeneğini ThemeMode'a çevirir.
  /// 'Karanlık' | 'Aydınlık' | 'Sistem'
  static ThemeMode themeModeFrom(String setting) {
    switch (setting) {
      case 'Aydınlık':
        return ThemeMode.light;
      case 'Sistem':
        return ThemeMode.system;
      default:
        return ThemeMode.dark;
    }
  }

  // Modern köşe yarıçapları
  static const double radiusSm = 16;
  static const double radiusMd = 22;
  static const double radiusLg = 28;

  static ThemeData _build(AppColors c, Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: Colors.white,
      secondary: c.primary,
      onSecondary: Colors.white,
      error: c.danger,
      onError: Colors.white,
      surface: c.surface,
      onSurface: c.textPrimary,
      background: c.background,
      onBackground: c.textPrimary,
      outline: c.border,
      surfaceVariant: c.surfaceVariant,
      onSurfaceVariant: c.textSecondary,
    );

    final overlay = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      primaryColor: c.primary,
      scaffoldBackgroundColor: c.background,
      canvasColor: c.background,
      dividerColor: c.border,
      fontFamily: _fontFamily,
      extensions: <ThemeExtension<dynamic>>[c],

      appBarTheme: AppBarTheme(
        backgroundColor: c.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: c.textPrimary),
        titleTextStyle: TextStyle(
          color: c.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          fontFamily: _fontFamily,
        ),
        systemOverlayStyle: overlay,
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surfaceVariant,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        hintStyle: TextStyle(color: c.textHint, fontSize: 14),
        labelStyle: TextStyle(color: c.textSecondary, fontSize: 14),
        prefixIconColor: c.textSecondary,
        suffixIconColor: c.textSecondary,
        border: _outline(Colors.transparent, radiusMd),
        enabledBorder: _outline(Colors.transparent, radiusMd),
        focusedBorder: _outline(c.primary, radiusMd, width: 1.5),
        errorBorder: _outline(c.danger, radiusMd),
        focusedErrorBorder: _outline(c.danger, radiusMd, width: 1.5),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: c.primary.withOpacity(0.35),
          disabledForegroundColor: Colors.white70,
          minimumSize: const Size(double.infinity, 54),
          shape: const StadiumBorder(),
          textStyle: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            fontFamily: _fontFamily,
          ),
          elevation: 0,
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.primary,
          textStyle: TextStyle(
            fontWeight: FontWeight.w600,
            fontFamily: _fontFamily,
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.textPrimary,
          minimumSize: const Size(double.infinity, 54),
          side: BorderSide(color: c.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: TextStyle(
            fontWeight: FontWeight.w600,
            fontFamily: _fontFamily,
          ),
        ),
      ),

      // Tüm bildirimler (SnackBar): uygulama genelinde tek tip görünüm
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.surface,
        contentTextStyle: TextStyle(color: c.textPrimary, fontSize: 14, height: 1.3),
        actionTextColor: c.primary,
        elevation: 6,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.control,
          side: BorderSide(color: c.border),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: const StadiumBorder(),
      ),

      // Anahtar: kapalıyken ince kenarlıklı koyu zemin, açıkken vurgu rengi ve beyaz top
      switchTheme: SwitchThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        // Top her iki durumda beyaz; açıkken sağda, kapalıyken solda
        thumbColor: MaterialStateProperty.all(Colors.white),
        trackColor: MaterialStateProperty.resolveWith((states) {
          if (states.contains(MaterialState.selected)) return c.primary;
          return c.surface;
        }),
        trackOutlineColor: MaterialStateProperty.resolveWith((states) {
          if (states.contains(MaterialState.selected)) return Colors.transparent;
          return c.border;
        }),
        trackOutlineWidth: MaterialStateProperty.all(1.5),
        splashRadius: 0,
      ),

      checkboxTheme: CheckboxThemeData(
        fillColor: MaterialStateProperty.resolveWith((states) {
          if (states.contains(MaterialState.selected)) return c.primary;
          return Colors.transparent;
        }),
        checkColor: MaterialStateProperty.all(Colors.white),
        side: BorderSide(color: c.textSecondary, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),

      radioTheme: RadioThemeData(
        fillColor: MaterialStateProperty.resolveWith((states) {
          if (states.contains(MaterialState.selected)) return c.primary;
          return c.textSecondary;
        }),
      ),


      dividerTheme: DividerThemeData(
        color: c.border.withOpacity(0.6),
        thickness: 1,
        space: 1,
      ),

      listTileTheme: ListTileThemeData(
        iconColor: c.textSecondary,
        textColor: c.textPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusMd)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),

      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: c.surface,
        selectedItemColor: c.primary,
        unselectedItemColor: c.textSecondary,
        type: BottomNavigationBarType.fixed,
        showSelectedLabels: true,
        showUnselectedLabels: true,
        elevation: 0,
        selectedLabelStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          fontFamily: _fontFamily,
        ),
        unselectedLabelStyle: TextStyle(
          fontSize: 11,
          fontFamily: _fontFamily,
        ),
      ),

      dialogTheme: DialogTheme(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusLg)),
        titleTextStyle: TextStyle(
          color: c.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          fontFamily: _fontFamily,
        ),
        contentTextStyle: TextStyle(
          color: c.textSecondary,
          fontSize: 14,
          height: 1.4,
          fontFamily: _fontFamily,
        ),
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        modalBackgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: c.border,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: c.surfaceVariant,
        selectedColor: c.primary,
        disabledColor: c.surfaceVariant,
        labelStyle: TextStyle(color: c.textPrimary, fontFamily: _fontFamily),
        secondaryLabelStyle:
            TextStyle(color: Colors.white, fontFamily: _fontFamily),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusSm)),
        side: BorderSide.none,
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.primary,
        linearTrackColor: c.surfaceVariant,
        circularTrackColor: c.surfaceVariant,
      ),

      iconTheme: IconThemeData(color: c.textSecondary, size: 24),

      textTheme: _textTheme(c),
    );
  }

  static OutlineInputBorder _outline(Color color, double radius,
      {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  static TextTheme _textTheme(AppColors c) {
    TextStyle s(Color color, {FontWeight? weight, double? spacing}) => TextStyle(
          color: color,
          fontWeight: weight,
          letterSpacing: spacing,
          fontFamily: _fontFamily,
        );

    return TextTheme(
      displayLarge: s(c.textPrimary, weight: FontWeight.w800, spacing: -1),
      displayMedium: s(c.textPrimary, weight: FontWeight.w800, spacing: -0.8),
      displaySmall: s(c.textPrimary, weight: FontWeight.w700, spacing: -0.6),
      headlineLarge: s(c.textPrimary, weight: FontWeight.w800, spacing: -0.6),
      headlineMedium: s(c.textPrimary, weight: FontWeight.w700, spacing: -0.5),
      headlineSmall: s(c.textPrimary, weight: FontWeight.w700, spacing: -0.4),
      titleLarge: s(c.textPrimary, weight: FontWeight.w700, spacing: -0.3),
      titleMedium: s(c.textPrimary, weight: FontWeight.w600, spacing: -0.2),
      titleSmall: s(c.textPrimary, weight: FontWeight.w600),
      bodyLarge: s(c.textPrimary, spacing: -0.1),
      bodyMedium: s(c.textPrimary, spacing: -0.1),
      bodySmall: s(c.textSecondary),
      labelLarge: s(c.textPrimary, weight: FontWeight.w600),
      labelMedium: s(c.textSecondary, weight: FontWeight.w500),
      labelSmall: s(c.textSecondary, weight: FontWeight.w500),
    );
  }
}

/// Uygulamanın simge seti (Lucide). Bir simgeyi değiştirmek için yalnızca bu sınıfı düzenleyin.
class AppIcons {
  AppIcons._();
  static const IconData accessibility = LucideIcons.accessibility;
  static const IconData archive = LucideIcons.archive;
  static const IconData archiveRestore = LucideIcons.archiveRestore;
  static const IconData arrowLeft = LucideIcons.arrowLeft;
  static const IconData atSign = LucideIcons.atSign;
  static const IconData audioWaveform = LucideIcons.audioWaveform;
  static const IconData ban = LucideIcons.ban;
  static const IconData bell = LucideIcons.bell;
  static const IconData bellOff = LucideIcons.bellOff;
  static const IconData bookOpen = LucideIcons.bookOpen;
  static const IconData bug = LucideIcons.bug;
  static const IconData cake = LucideIcons.cake;
  static const IconData calendar = LucideIcons.calendar;
  static const IconData camera = LucideIcons.camera;
  static const IconData check = LucideIcons.check;
  static const IconData checkCheck = LucideIcons.checkCheck;
  static const IconData chevronDown = LucideIcons.chevronDown;
  static const IconData chevronRight = LucideIcons.chevronRight;
  static const IconData chevronUp = LucideIcons.chevronUp;
  static const IconData circle = LucideIcons.circle;
  static const IconData circleAlert = LucideIcons.circleAlert;
  static const IconData circleCheck = LucideIcons.circleCheck;
  static const IconData circlePlay = LucideIcons.circlePlay;
  static const IconData circlePlus = LucideIcons.circlePlus;
  static const IconData circleX = LucideIcons.circleX;
  static const IconData clock = LucideIcons.clock;
  static const IconData cloudOff = LucideIcons.cloudOff;
  static const IconData cloudUpload = LucideIcons.cloudUpload;
  static const IconData coffee = LucideIcons.coffee;
  static const IconData copy = LucideIcons.copy;
  static const IconData ear = LucideIcons.ear;
  static const IconData ellipsisVertical = LucideIcons.ellipsisVertical;
  static const IconData eye = LucideIcons.eye;
  static const IconData eyeOff = LucideIcons.eyeOff;
  static const IconData file = LucideIcons.file;
  static const IconData fileArchive = LucideIcons.fileArchive;
  static const IconData fileText = LucideIcons.fileText;
  static const IconData flame = LucideIcons.flame;
  static const IconData flipHorizontal = LucideIcons.flipHorizontal;
  static const IconData folder = LucideIcons.folder;
  static const IconData forward = LucideIcons.forward;
  static const IconData gripVertical = LucideIcons.gripVertical;
  static const IconData heart = LucideIcons.heart;
  static const IconData history = LucideIcons.history;
  static const IconData image = LucideIcons.image;
  static const IconData imageOff = LucideIcons.imageOff;
  static const IconData images = LucideIcons.images;
  static const IconData info = LucideIcons.info;
  static const IconData key = LucideIcons.key;
  static const IconData keyboard = LucideIcons.keyboard;
  static const IconData layoutGrid = LucideIcons.layoutGrid;
  static const IconData lightbulb = LucideIcons.lightbulb;
  static const IconData lock = LucideIcons.lock;
  static const IconData lockOpen = LucideIcons.lockOpen;
  static const IconData logOut = LucideIcons.logOut;
  static const IconData mail = LucideIcons.mail;
  static const IconData messageCircle = LucideIcons.messageCircle;
  static const IconData mic = LucideIcons.mic;
  static const IconData micOff = LucideIcons.micOff;
  static const IconData minus = LucideIcons.minus;
  static const IconData music = LucideIcons.music;
  static const IconData newspaper = LucideIcons.newspaper;
  static const IconData notebookPen = LucideIcons.notebookPen;
  static const IconData palette = LucideIcons.palette;
  static const IconData partyPopper = LucideIcons.partyPopper;
  static const IconData pause = LucideIcons.pause;
  static const IconData pencil = LucideIcons.pencil;
  static const IconData phone = LucideIcons.phone;
  static const IconData phoneIncoming = LucideIcons.phoneIncoming;
  static const IconData phoneOff = LucideIcons.phoneOff;
  static const IconData phoneOutgoing = LucideIcons.phoneOutgoing;
  static const IconData pin = LucideIcons.pin;
  static const IconData play = LucideIcons.play;
  static const IconData plus = LucideIcons.plus;
  static const IconData presentation = LucideIcons.presentation;
  static const IconData qrCode = LucideIcons.qrCode;
  static const IconData refreshCw = LucideIcons.refreshCw;
  static const IconData reply = LucideIcons.reply;
  static const IconData rocket = LucideIcons.rocket;
  static const IconData rotateCcw = LucideIcons.rotateCcw;
  static const IconData scanQrCode = LucideIcons.scanQrCode;
  static const IconData screenShare = LucideIcons.screenShare;
  static const IconData screenShareOff = LucideIcons.screenShareOff;
  static const IconData search = LucideIcons.search;
  static const IconData send = LucideIcons.send;
  static const IconData settings = LucideIcons.settings;
  static const IconData share2 = LucideIcons.share2;
  static const IconData shield = LucideIcons.shield;
  static const IconData shieldCheck = LucideIcons.shieldCheck;
  static const IconData slidersHorizontal = LucideIcons.slidersHorizontal;
  static const IconData smartphone = LucideIcons.smartphone;
  static const IconData smile = LucideIcons.smile;
  static const IconData smilePlus = LucideIcons.smilePlus;
  static const IconData sparkles = LucideIcons.sparkles;
  static const IconData square = LucideIcons.square;
  static const IconData squarePen = LucideIcons.squarePen;
  static const IconData star = LucideIcons.star;
  static const IconData stickyNote = LucideIcons.stickyNote;
  static const IconData sun = LucideIcons.sun;
  static const IconData switchCamera = LucideIcons.switchCamera;
  static const IconData table = LucideIcons.table;
  static const IconData thumbsUp = LucideIcons.thumbsUp;
  static const IconData timer = LucideIcons.timer;
  static const IconData trash2 = LucideIcons.trash2;
  static const IconData type = LucideIcons.type;
  static const IconData user = LucideIcons.user;
  static const IconData userCheck = LucideIcons.userCheck;
  static const IconData userMinus = LucideIcons.userMinus;
  static const IconData userPlus = LucideIcons.userPlus;
  static const IconData userSearch = LucideIcons.userSearch;
  static const IconData users = LucideIcons.users;
  static const IconData vibrate = LucideIcons.vibrate;
  static const IconData video = LucideIcons.video;
  static const IconData videoOff = LucideIcons.videoOff;
  static const IconData volume1 = LucideIcons.volume1;
  static const IconData volume2 = LucideIcons.volume2;
  static const IconData x = LucideIcons.x;
  static const IconData zap = LucideIcons.zap;
  static const IconData arrowUp = LucideIcons.arrowUp;
  static const IconData circlePause = LucideIcons.circlePause;
  static const IconData circleStop = LucideIcons.circleStop;
  static const IconData clipboard = LucideIcons.clipboard;
  static const IconData code = LucideIcons.code;
  static const IconData download = LucideIcons.download;
  static const IconData fileAudio = LucideIcons.fileAudio;
  static const IconData inbox = LucideIcons.inbox;
  static const IconData mailCheck = LucideIcons.mailCheck;
  static const IconData monitor = LucideIcons.monitor;
  static const IconData rotateCw = LucideIcons.rotateCw;
  static const IconData searchX = LucideIcons.searchX;
  static const IconData alarmClock = LucideIcons.alarmClock;
  static const IconData alarmClockCheck = LucideIcons.alarmClockCheck;
  static const IconData alarmClockOff = LucideIcons.alarmClockOff;
  static const IconData chartNoAxesCombined = LucideIcons.chartNoAxesCombined;
  static const IconData globe = LucideIcons.globe;
  static const IconData layers = LucideIcons.layers;
  static const IconData volumeX = LucideIcons.volumeX;
  static const IconData rewind = LucideIcons.rewind;
  static const IconData fastForward = LucideIcons.fastForward;
  static const IconData gauge = LucideIcons.gauge;
  static const IconData bookmark = LucideIcons.bookmark;
  static const IconData bookmarkCheck = LucideIcons.bookmarkCheck;
}