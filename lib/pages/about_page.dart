// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

// ============================================================
// lib/pages/about_page.dart
// Ayarlar > Hakkında: uygulama, geliştiriciler, proje bağlantıları,
// sürüm notları, güncelleme kontrolü ve lisanslar.
// ============================================================

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/constants.dart';
import '../core/design_tokens.dart';
import '../core/developers.dart';
import '../core/links.dart';
import '../core/theme.dart';
import '../services/update_service.dart';
import '../widgets/app_toast.dart';
import '../widgets/developer_card.dart';
import '../widgets/settings_widgets.dart';
import 'changelog_page.dart';
import 'privacy_report_page.dart';
import 'update_page.dart';

/// Yüklü paketin sürümü ve derleme numarası.
class AppVersion {
  final String version;
  final String? build;

  const AppVersion({required this.version, this.build});

  /// "v1.1.0 (11)"; derleme numarası yoksa "v1.1.0".
  String get label {
    final b = build;
    return (b == null || b.isEmpty) ? 'v$version' : 'v$version ($b)';
  }

  @override
  bool operator ==(Object other) =>
      other is AppVersion && other.version == version && other.build == build;

  @override
  int get hashCode => Object.hash(version, build);

  @override
  String toString() => 'AppVersion($label)';
}

/// Sürümü paket bilgisinden okur. Paket bilgisi okunamazsa (ör. test ortamı)
/// AppConstants.appVersion'a düşer.
Future<AppVersion> loadAppVersion() async {
  try {
    final pkg = await PackageInfo.fromPlatform();
    if (pkg.version.isEmpty) return const AppVersion(version: AppConstants.appVersion);
    return AppVersion(version: pkg.version, build: pkg.buildNumber);
  } catch (_) {
    return const AppVersion(version: AppConstants.appVersion);
  }
}

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  AppVersion _version = const AppVersion(version: AppConstants.appVersion);
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    loadAppVersion().then((v) {
      if (mounted) setState(() => _version = v);
    });
  }

  /// Ayarlarla aynı akış: yeni sürüm varsa güncelleme sayfasını açar.
  Future<void> _checkUpdates() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final info = await UpdateService.instance.checkForUpdate();
      if (!mounted) return;
      if (info == null) {
        AppToast.show(context, 'En son sürümü kullanıyorsunuz');
      } else {
        await Navigator.of(context).push(MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => UpdatePage(info: info),
        ));
      }
    } catch (e) {
      if (mounted) AppToast.show(context, 'Güncelleme kontrolü başarısız: $e', isError: true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _showLicenses() {
    showLicensePage(
      context: context,
      applicationName: AppConstants.appName,
      applicationVersion: _version.label,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return SettingsScaffold(
      title: 'Hakkında',
      children: [
        _header(c),
        const SettingsSection('Geliştiriciler'),
        SettingsCard(
          children: [
            for (var i = 0; i < kDevelopers.length; i++) ...[
              if (i > 0) const SettingsDivider(),
              DeveloperCard(developer: kDevelopers[i]),
            ],
          ],
        ),
        const SettingsSection('Proje'),
        SettingsCard(
          children: [
            SettingsTile(
              icon: AppIcons.globe,
              title: 'Web sitesi',
              subtitle: 'gettic.com.tr',
              onTap: () => openExternalUrl(
                context,
                AppConstants.websiteUrl,
                copyFallback: AppConstants.websiteUrl,
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: AppIcons.code,
              title: 'Kaynak kodu',
              subtitle: 'git.disroot.org/darking053/getticApp',
              onTap: () => openExternalUrl(
                context,
                AppConstants.sourceUrl,
                copyFallback: AppConstants.sourceUrl,
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: AppIcons.code,
              title: 'GitHub aynası',
              subtitle: 'github.com/darking053official/getticApp',
              onTap: () => openExternalUrl(
                context,
                AppConstants.sourceMirrorUrl,
                copyFallback: AppConstants.sourceMirrorUrl,
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: AppIcons.mail,
              title: 'Destek',
              subtitle: AppConstants.supportEmail,
              onTap: () => openMailTo(context, AppConstants.supportEmail, subject: 'Gettic destek'),
            ),
          ],
        ),
        const SettingsSection('Uygulama'),
        SettingsCard(
          children: [
            SettingsTile(
              icon: AppIcons.sparkles,
              title: 'Sürüm notları',
              subtitle: 'Bu sürümdeki yenilikler',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ChangelogPage()),
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: AppIcons.shieldCheck,
              title: 'Gizlilik raporu',
              subtitle: 'Güvenlik ve gizlilik ayarlarının özeti ve puanı',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PrivacyReportPage()),
              ),
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: AppIcons.download,
              title: 'Güncellemeleri kontrol et',
              subtitle: _checking ? 'Kontrol ediliyor...' : 'Yeni sürüm varsa indirip kurabilirsiniz',
              onTap: _checking ? null : _checkUpdates,
              trailing: _checking
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
            ),
            const SettingsDivider(),
            SettingsTile(
              icon: AppIcons.newspaper,
              title: 'Açık kaynak lisansları',
              subtitle: 'GNU GPL v3',
              onTap: _showLicenses,
            ),
          ],
        ),
        _footer(c),
      ],
    );
  }

  Widget _header(AppColors c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.s16, AppSpace.s24, AppSpace.s16, AppSpace.s4),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: AppR.r20,
            child: Image.asset('assets/main_logo.png', width: 88, height: 88),
          ),
          const SizedBox(height: AppSpace.s14),
          Text(
            AppConstants.appName,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: AppFont.f24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: AppSpace.s4),
          Text(
            AppConstants.appTagline,
            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f14),
          ),
          const SizedBox(height: AppSpace.s12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s6),
            decoration: BoxDecoration(
              color: c.primary.withOpacity(0.12),
              borderRadius: AppR.r20,
            ),
            child: Text(
              _version.label,
              style: TextStyle(
                color: c.primary,
                fontSize: AppFont.f12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _footer(AppColors c) {
    final hint = TextStyle(color: c.textHint, fontSize: AppFont.f11);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s28),
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(AppIcons.heart, size: 13, color: c.danger),
              const SizedBox(width: AppSpace.s6),
              Text("Türkiye'de sevgiyle yapıldı", style: hint),
            ],
          ),
          const SizedBox(height: AppSpace.s6),
          Text('Flutter ve Supabase ile geliştirildi', style: hint),
          const SizedBox(height: AppSpace.s6),
          Text('© ${DateTime.now().year} ${AppConstants.appName} · GNU GPL v3', style: hint),
        ],
      ),
    );
  }
}
