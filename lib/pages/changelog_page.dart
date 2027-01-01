// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

// ============================================================
// lib/pages/changelog_page.dart
// Yüklü sürümün değişiklik listesi. version.json uygulama içine gömülüdür;
// güncelleme akışındaki changelog ile aynı biçimi okur.
// ============================================================

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/design_tokens.dart';
import '../core/theme.dart';
import '../services/update_service.dart';
import '../widgets/settings_widgets.dart';

/// Gömülü sürüm kütüğü.
const String kChangelogAsset = 'version.json';

/// Sürüm kütüğünden okunan değişiklik listesi.
class ChangelogData {
  final String version;
  final String notes;
  final Map<String, List<String>> changelog;

  const ChangelogData({
    required this.version,
    required this.notes,
    this.changelog = const {},
  });

  static const ChangelogData empty = ChangelogData(version: '', notes: '');

  /// JSON'u okur; alan eksik ya da bozuksa boş kalan kısımlarla döner.
  factory ChangelogData.fromJson(Object? raw) {
    if (raw is! Map) return empty;
    return ChangelogData(
      version: raw['version']?.toString() ?? '',
      notes: raw['notes']?.toString() ?? '',
      changelog: parseChangelog(raw['changelog']),
    );
  }

  /// Gömülü sürüm kütüğünü okur. Okunamazsa [empty] döner.
  static Future<ChangelogData> load() async {
    try {
      final text = await rootBundle.loadString(kChangelogAsset);
      return ChangelogData.fromJson(jsonDecode(text));
    } catch (_) {
      return empty;
    }
  }

  /// Değişiklik grubu; yoksa boş liste.
  List<String> group(String key) => changelog[key] ?? const [];
}

/// Grup anahtarının ekrandaki sırası, başlığı ve simgesi.
const List<(String, String, IconData)> kChangelogGroups = [
  ('yeni', 'Yeni', AppIcons.sparkles),
  ('değişen', 'Değişen', AppIcons.rotateCcw),
  ('silinen', 'Kaldırılan', AppIcons.trash2),
];

class ChangelogPage extends StatefulWidget {
  const ChangelogPage({super.key});

  @override
  State<ChangelogPage> createState() => _ChangelogPageState();
}

class _ChangelogPageState extends State<ChangelogPage> {
  ChangelogData? _data;

  @override
  void initState() {
    super.initState();
    ChangelogData.load().then((d) {
      if (mounted) setState(() => _data = d);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final data = _data;
    final groups = kChangelogGroups.where((g) => data != null && data.group(g.$1).isNotEmpty).toList();

    return SettingsScaffold(
      title: 'Sürüm notları',
      children: [
        if (data == null)
          const Padding(
            padding: EdgeInsets.all(AppSpace.s32),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.s20, AppSpace.s20, AppSpace.s20, AppSpace.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (data.version.isNotEmpty)
                  Text(
                    'v${data.version}',
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: AppFont.f22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                if (data.notes.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.s8),
                  Text(data.notes, style: TextStyle(color: c.textSecondary, fontSize: AppFont.f14, height: 1.4)),
                ],
              ],
            ),
          ),
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpace.s20),
              child: Text('Bu sürüm için değişiklik listesi yok.',
                  style: TextStyle(color: c.textHint, fontSize: AppFont.f13)),
            )
          else
            for (final (key, title, icon) in groups) ...[
              SettingsSection(title),
              SettingsCard(
                children: [
                  for (var i = 0; i < data.group(key).length; i++) ...[
                    if (i > 0) const SettingsDivider(),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.s16,
                        vertical: AppSpace.s6,
                      ),
                      leading: SettingsIconBox(icon, color: c.primary),
                      title: Text(
                        data.group(key)[i],
                        style: TextStyle(color: c.textPrimary, fontSize: 14, height: 1.35),
                      ),
                    ),
                  ],
                ],
              ),
            ],
        ],
      ],
    );
  }
}
