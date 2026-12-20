// ============================================================
// lib/pages/audio_settings_page.dart
// (.txt olarak verildi. Projeye eklerken adını audio_settings_page.dart yapın.)
// Ayarlar > Ses ayarları: bildirim sesleri, titreşim ve görüşme sesi tercihleri.
// Tercihler AppSettings.app_prefs içinde saklanır ve hesapla senkron olur.
// ============================================================

import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/design_tokens.dart';
import '../core/theme.dart';

class AudioSettingsPage extends StatefulWidget {
  const AudioSettingsPage({super.key});

  @override
  State<AudioSettingsPage> createState() => _AudioSettingsPageState();
}

class _AudioSettingsPageState extends State<AudioSettingsPage> {
  AppSettings get _s => AppSettings.instance;

  Future<void> _set(void Function() change) async {
    await _s.update(change);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: const Text('Ses ayarları'),
        backgroundColor: c.background,
        elevation: 0,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(AppSpace.s16),
            children: [
              _header(c, 'Bildirim sesleri'),
              _card(c, [
                _switch(c, 'Mesaj sesi', 'Yeni mesajda ses çal',
                    _s.notifMessageSound, (v) => _s.notifMessageSound = v),
                _divider(c),
                _switch(c, 'Mesaj titreşimi', 'Yeni mesajda titret',
                    _s.notifMessageVibrate, (v) => _s.notifMessageVibrate = v),
                _divider(c),
                _switch(c, 'Arama zil sesi', 'Gelen aramada zil çal',
                    _s.notifCallSound, (v) => _s.notifCallSound = v),
                _divider(c),
                _switch(c, 'Arama titreşimi', 'Gelen aramada titret',
                    _s.notifCallVibrate, (v) => _s.notifCallVibrate = v),
              ]),
              const SizedBox(height: AppSpace.s24),
              _header(c, 'Görüşme'),
              _card(c, [
                _switch(c, 'Gürültü engelleme', 'Görüşmeler gürültü engellemeyle başlar',
                    _s.callNoiseSuppression, (v) => _s.callNoiseSuppression = v),
              ]),
              const SizedBox(height: AppSpace.s16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.s8),
                child: Text(
                  'Görüşme sırasında gürültü engelleme düğmesiyle istediğiniz zaman açıp kapatabilirsiniz. '
                  'Buradaki ayar yalnızca yeni görüşmelerin başlangıç durumunu belirler.',
                  style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(AppColors c, String text) => Padding(
        padding: const EdgeInsets.only(left: AppSpace.s4, bottom: AppSpace.s8),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            color: c.textSecondary,
            fontSize: AppFont.f11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        ),
      );

  Widget _card(AppColors c, List<Widget> children) => Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: AppR.r16,
          border: Border.all(color: c.border.withOpacity(0.6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      );

  Widget _divider(AppColors c) =>
      Divider(color: c.border.withOpacity(0.6), height: 1, indent: 16, endIndent: 16);

  Widget _switch(AppColors c, String title, String subtitle, bool value, void Function(bool) set) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s16, vertical: 2),
      title: Text(title, style: TextStyle(color: c.textPrimary, fontSize: AppFont.f15, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
      value: value,
      onChanged: (v) => _set(() => set(v)),
    );
  }
}
