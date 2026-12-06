// ============================================================
// lib/pages/palette_picker_page.dart
// (.txt olarak verildi. Projeye eklerken adını palette_picker_page.dart yapın.)
// Koyu tema paleti seçimi. Her palet kendi renkleriyle önizlenir.
// ============================================================

import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/theme.dart';

class PalettePickerPage extends StatelessWidget {
  const PalettePickerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final s = AppSettings.instance;
    final ids = AppColors.darkPalettes.keys.toList();

    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: c.background,
          appBar: AppBar(
            title: const Text('Koyu tema paleti'),
            backgroundColor: c.background,
            elevation: 0,
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: ids.length,
                itemBuilder: (_, i) {
                  final id = ids[i];
                  final p = AppColors.darkPalettes[id]!;
                  final selected = s.darkPalette == id;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => s.update(() => s.darkPalette = id),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: p.background,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: selected ? p.primary : p.border,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            // Önizleme: yüzey kutusu ve vurgu noktası
                            Container(
                              width: 44,
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: p.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: p.border),
                              ),
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                AppColors.darkPaletteNames[id] ?? id,
                                style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (selected) Icon(Icons.check_circle, color: p.primary),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}