// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

// ============================================================
// lib/pages/privacy_report_page.dart
// Gizlilik raporu: güvenlik ve gizlilik ayarlarının puanı ve kontrol listesi.
// Rapor yalnızca bu cihazdaki ayarları ve hesabı okur; hiçbir yere gönderilmez.
// ============================================================

import 'package:flutter/material.dart';

import '../core/design_tokens.dart';
import '../core/privacy_report.dart';
import '../core/theme.dart';
import '../services/privacy_snapshot.dart';
import '../widgets/settings_widgets.dart';

class PrivacyReportPage extends StatefulWidget {
  /// Testlerde yerine geçmek için; varsayılan collectPrivacySnapshot.
  final Future<PrivacySnapshot> Function()? loadSnapshot;

  const PrivacyReportPage({super.key, this.loadSnapshot});

  @override
  State<PrivacyReportPage> createState() => _PrivacyReportPageState();
}

class _PrivacyReportPageState extends State<PrivacyReportPage> {
  late Future<PrivacyReport> _report = _load();

  Future<PrivacyReport> _load() async =>
      buildPrivacyReport(await (widget.loadSnapshot ?? collectPrivacySnapshot)());

  /// Kapanışı bir Future döndürmesin diye blok gövdeli: setState(() => expr)
  /// biçiminde ifade Future olsa Flutter assertion fırlatır.
  void _retry() => setState(() {
        _report = _load();
      });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return SettingsScaffold(
      title: 'Gizlilik raporu',
      children: [
        FutureBuilder<PrivacyReport>(
          future: _report,
          builder: (context, snap) {
            if (snap.hasError) {
              return Padding(
                padding: const EdgeInsets.all(AppSpace.s20),
                child: SettingsCard(
                  children: [
                    ListTile(
                      leading: SettingsIconBox(AppIcons.circleAlert, color: c.danger),
                      title: Text('Rapor hazırlanamadı',
                          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
                      trailing: TextButton(onPressed: _retry, child: const Text('Yeniden dene')),
                    ),
                  ],
                ),
              );
            }
            final r = snap.data;
            if (r == null) {
              return const Padding(
                padding: EdgeInsets.all(AppSpace.s32),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              );
            }
            return Column(
              children: [
                _scoreCard(c, r),
                SettingsSection('Kontroller (${r.checks.length})'),
                SettingsCard(
                  children: [
                    for (var i = 0; i < r.checks.length; i++) ...[
                      if (i > 0) const SettingsDivider(),
                      _checkTile(c, r.checks[i]),
                    ],
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.s20, AppSpace.s16, AppSpace.s20, 0),
                  child: Text(
                    'Rapor yalnızca bu cihazdaki ayarlarını ve hesabını okur; hiçbir yere gönderilmez.',
                    style: TextStyle(color: c.textHint, fontSize: AppFont.f11, height: 1.35),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _scoreCard(AppColors c, PrivacyReport r) {
    final score = r.score;
    final color = score >= 80 ? c.online : (score >= 50 ? c.primary : c.danger);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.s16, AppSpace.s20, AppSpace.s16, AppSpace.s4),
      child: Container(
        padding: const EdgeInsets.all(AppSpace.s20),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: AppR.r20,
          border: Border.all(color: c.border.withOpacity(0.6)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 72,
              height: 72,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: score / 100,
                    strokeWidth: 7,
                    backgroundColor: color.withOpacity(0.15),
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                  Center(
                    child: Text(
                      '$score',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: AppFont.f20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.s16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.summary,
                      style: TextStyle(
                          color: c.textPrimary,
                          fontSize: AppFont.f15,
                          fontWeight: FontWeight.w700,
                          height: 1.3)),
                  const SizedBox(height: AppSpace.s6),
                  Text(
                    '${r.goodCount} koruma açık · ${r.attentionCount} ayar gözden geçirilebilir',
                    style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12, height: 1.3),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _checkTile(AppColors c, PrivacyCheck check) {
    final (icon, color) = switch (check.level) {
      PrivacyLevel.good => (AppIcons.circleCheck, c.online),
      PrivacyLevel.neutral => (AppIcons.circle, c.textSecondary),
      PrivacyLevel.attention => (AppIcons.circleAlert, c.danger),
    };
    final detail = check.settingsPath == null
        ? check.detail
        : '${check.detail}\n${check.settingsPath}';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s16, vertical: AppSpace.s6),
      leading: SettingsIconBox(icon, color: color),
      title: Text(
        check.title,
        style: TextStyle(
          color: c.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        detail,
        style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12, height: 1.35),
      ),
    );
  }
}
