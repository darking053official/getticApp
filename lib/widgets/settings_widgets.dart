// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

// ============================================================
// lib/widgets/settings_widgets.dart
// Ayarlar ekranındaki satır/kart/bölüm görünümünü başka sayfalarda da
// kullanmak için paylaşılan parçalar. Görsel dil SettingsPage ile aynıdır:
// yuvarlak köşeli kart, renkli ikon kutusu, bölüm başlığında renkli çizgi.
// ============================================================

import 'package:flutter/material.dart';

import '../core/design_tokens.dart';
import '../core/theme.dart';

/// Türkçe kurallarına göre büyük harfe çevirir: 'i' -> 'İ', 'ı' -> 'I'.
/// Dart'ın varsayılan toUpperCase() dil bilmez ve 'i'yi 'I' yapar.
String turkishUpperCase(String text) {
  final buf = StringBuffer();
  for (final ch in text.codeUnits) {
    // 'i' (U+0069) öncesine nokta koyar; diğer harfler toUpperCase'a bırakılır.
    buf.writeCharCode(ch == 0x69 ? 0x130 : ch);
  }
  return buf.toString().toUpperCase();
}

/// Bölüm başlığı: solda kısa renkli çizgi, yanında büyük harfli başlık.
class SettingsSection extends StatelessWidget {
  final String title;
  final Color? color;

  const SettingsSection(this.title, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final accent = color ?? c.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 14,
            decoration: BoxDecoration(color: accent, borderRadius: AppR.r2),
          ),
          const SizedBox(width: AppSpace.s8),
          Text(
            turkishUpperCase(title),
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Ayar satırlarını saran yuvarlak köşeli kart.
class SettingsCard extends StatelessWidget {
  final List<Widget> children;

  const SettingsCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: AppR.r20,
          border: Border.all(color: c.border.withOpacity(0.6)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      ),
    );
  }
}

/// Kart içindeki satırları birbirinden ayıran çizgi (ikon kutusundan başlar).
class SettingsDivider extends StatelessWidget {
  const SettingsDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Divider(
      color: c.border.withOpacity(0.6),
      height: 1,
      indent: 68,
      endIndent: 16,
    );
  }
}

/// Ayar satırı: solda renkli ikon kutusu, başlık ve isteğe bağlı alt yazı,
/// tıklanabilirse sağda ok.
class SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Color? titleColor;
  final Widget? trailing;

  const SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.iconColor,
    this.titleColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final enabled = onTap != null;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s16,
        vertical: AppSpace.s4,
      ),
      leading: SettingsIconBox(icon, color: iconColor ?? c.primary),
      title: Text(
        title,
        style: TextStyle(
          color: titleColor ?? (enabled ? c.textPrimary : c.textHint),
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            )
          : null,
      trailing: trailing ??
          ((enabled) ? Icon(AppIcons.chevronRight, color: c.textHint, size: 22) : null),
      onTap: onTap,
    );
  }
}

/// Satır ikonu: yarı saydam renkli, yuvarlatılmış kutu.
class SettingsIconBox extends StatelessWidget {
  final IconData icon;
  final Color color;

  const SettingsIconBox(this.icon, {super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: AppR.r10,
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }
}

/// Anahtarlı ayar satırı.
class SettingsSwitchTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const SettingsSwitchTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s16,
        vertical: AppSpace.s4,
      ),
      secondary: SettingsIconBox(icon, color: c.primary),
      title: Text(
        title,
        style: TextStyle(
          color: c.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: subtitle != null
          ? Text(subtitle!, style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12))
          : null,
      value: value,
      activeColor: c.primary,
      onChanged: onChanged,
    );
  }
}

/// Ayarlar tarzı sayfa çerçevesi: başlık çubuğu ve kaydırılabilir gövde.
class SettingsScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const SettingsScaffold({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Geri',
          icon: const Icon(AppIcons.arrowLeft),
          onPressed: () => Navigator.maybePop(context),
        ),
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: c.background,
        title: Text(
          title,
          style: TextStyle(
            color: c.textPrimary,
            fontSize: AppFont.f18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpace.s32),
        children: children,
      ),
    );
  }
}
