// ============================================================
// lib/pages/accessibility_page.dart
// (.txt olarak verildi. Projeye eklerken adını accessibility_page.dart yapın.)
// Erişilebilirlik ayarları: yazı boyutu, kalın yazı, yüksek kontrast, hareketi azalt.
// Ayarlar hesaba bağlı saklanır (AppSettings).
// ============================================================

import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/theme.dart';
import '../core/design_tokens.dart';

class AccessibilityPage extends StatelessWidget {
  const AccessibilityPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final s = AppSettings.instance;

    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: c.background,
          appBar: AppBar(
            title: const Text('Erişilebilirlik'),
            backgroundColor: c.background,
            elevation: 0,
          ),
          body: ListView(
            padding: const EdgeInsets.all(AppSpace.s16),
            children: [
              _label(c, 'YAZI BOYUTU'),
              Container(
                decoration: _box(c),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      child: Row(
                        children: [
                          Text('Yazı boyutu', style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
                          const Spacer(),
                          Text('${(s.fontScale * 100).round()}%',
                              style: TextStyle(color: c.textSecondary)),
                        ],
                      ),
                    ),
                    Slider(
                      value: s.fontScale,
                      min: 0.8,
                      max: 1.5,
                      divisions: 7,
                      activeColor: c.primary,
                      onChanged: (v) => s.update(() => s.fontScale = v),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Text(
                        'Bu bir örnek mesajdır. Yazı boyutunu buradan ayarlayabilirsiniz.',
                        style: TextStyle(color: c.textPrimary, fontSize: AppFont.f16 * s.fontScale, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              _label(c, 'GÖRÜNÜM VE HAREKET'),
              Container(
                decoration: _box(c),
                child: Column(
                  children: [
                    SwitchListTile(
                      activeColor: c.primary,
                      title: Text('Kalın yazı', style: TextStyle(color: c.textPrimary)),
                      subtitle: Text('Metinleri daha belirgin gösterir',
                          style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                      value: s.boldText,
                      onChanged: (v) => s.update(() => s.boldText = v),
                    ),
                    Divider(color: c.border, height: 1, indent: 16, endIndent: 16),
                    SwitchListTile(
                      activeColor: c.primary,
                      title: Text('Yüksek kontrast', style: TextStyle(color: c.textPrimary)),
                      subtitle: Text('Metin ve arka plan arasındaki farkı artırır',
                          style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                      value: s.highContrast,
                      onChanged: (v) => s.update(() => s.highContrast = v),
                    ),
                    Divider(color: c.border, height: 1, indent: 16, endIndent: 16),
                    SwitchListTile(
                      activeColor: c.primary,
                      title: Text('Hareketi azalt', style: TextStyle(color: c.textPrimary)),
                      subtitle: Text('Geçiş ve animasyonları kısaltır ya da kapatır',
                          style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                      value: s.reduceMotion,
                      onChanged: (v) => s.update(() => s.reduceMotion = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.s16),
              Text(
                'Bu ayarlar hesabınıza bağlıdır ve tüm cihazlarınızda uygulanır.',
                style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12, height: 1.4),
              ),
              const SizedBox(height: AppSpace.s12),
              Center(
                child: TextButton(
                  onPressed: () => s.update(() {
                    s.fontScale = 1.0;
                    s.boldText = false;
                    s.highContrast = false;
                    s.reduceMotion = false;
                  }),
                  child: Text('Varsayılana dön', style: TextStyle(color: c.primary)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _label(AppColors c, String t) => Padding(
        padding: const EdgeInsets.only(left: AppSpace.s4, bottom: AppSpace.s8),
        child: Text(t,
            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
      );

  BoxDecoration _box(AppColors c) => BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
      );
}