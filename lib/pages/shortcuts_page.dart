// ============================================================
// lib/pages/shortcuts_page.dart
// (.txt olarak verildi. Projeye eklerken adını shortcuts_page.dart yapın.)
// Masaüstü klavye kısayolları tablosu. Ayarlar > Klavye kısayolları ile açılır.
// ============================================================

import 'package:flutter/material.dart';

import '../core/design_tokens.dart';
import '../core/theme.dart';

class ShortcutsPage extends StatelessWidget {
  const ShortcutsPage({super.key});

  // Her satır: (tuşlar, açıklama). Birden çok tuş seçeneği " / " ile ayrılır.
  static const List<_Section> _sections = [
    _Section('Genel', [
      ('Ctrl + K  /  Alt + K', 'Sohbet ara'),
      ('Ctrl + N  /  Alt + N', 'Yeni sohbet'),
      ('Ctrl + Shift + N', 'Yeni grup'),
      ('Ctrl + ,  /  Alt + S', 'Ayarları aç'),
      ('Ctrl + W  /  Esc', 'Açık sohbeti kapat'),
      ('Alt + L', 'Uygulamayı kilitle'),
      ('Ctrl + /  /  F1', 'Kısayol listesini göster'),
      ('Ctrl + =  /  Ctrl + -  /  Ctrl + 0', 'Yakınlaştır / uzaklaştır / sıfırla'),
    ]),
    _Section('Sohbet listesi', [
      ('Ctrl + [  /  Ctrl + ]  /  Ctrl + PgUp  PgDn', 'Önceki / sonraki sohbet'),
      ('Ctrl + 1 … 9', 'Listedeki n. sohbeti aç'),
      ('Alt + 1 … 5', 'Sekmeler: Sohbetler, Durum, Meet, Arşiv, Ayarlar'),
      ('Ctrl + Shift + A', 'Seçili sohbeti arşivle'),
      ('Ctrl + Shift + P', 'Seçili sohbeti sabitle'),
      ('Ctrl + Shift + M', 'Seçili sohbeti sessize al'),
      ('Ctrl + Shift + B', 'Seçili kişiyi engelle'),
      ('Ctrl + Shift + U', 'Okunmadı olarak işaretle'),
    ]),
    _Section('Sohbet ekranı', [
      ('Enter  /  Shift + Enter', 'Gönder / yeni satır'),
      ('Ctrl + B  /  Ctrl + I', 'Seçili metni kalın / italik yap'),
      ('Ctrl + Shift + X  /  Ctrl + Shift + C', 'Seçili metni üstü çizik / kod yap'),
      ('Ctrl + F  /  Ctrl + Shift + F', 'Mesajlarda ara'),
      ('Ctrl + E  /  Alt + E', 'Emoji paneli'),
      ('Alt + T', 'Çıkartma paneli'),
      ('Alt + G', 'GIF paneli'),
      ('Alt + A', 'Ek menüsü'),
      ('Alt + R', 'Son gelen mesajı yanıtla'),
      ('Alt + D', 'Son mesajı ilet'),
      ('Ctrl + ↑', 'Son mesajımı düzenle'),
      ('Alt + I  /  Alt + P', 'Sohbet bilgisi'),
      ('Alt + 8', 'Son mesajı yıldızla'),
      ('Shift + .  /  Shift + ,', 'Sesli mesaj hızını artır / azalt'),
      ('Esc', 'Emoji panelini veya yanıtı kapat'),
    ]),
    _Section('Görüşme (Meet)', [
      ('Alt + M', 'Mikrofonu aç / kapat'),
      ('Alt + V', 'Kamerayı aç / kapat'),
      ('Alt + Y', 'Ekran paylaşımı'),
      ('Alt + W', 'Görüşmeyi bitir'),
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: const Text('Klavye kısayolları'),
        backgroundColor: c.background,
        elevation: 0,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.all(AppSpace.s20),
            children: [
              for (final sec in _sections) ...[
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s12, bottom: AppSpace.s8, left: 4),
                  child: Text(
                    sec.title.toUpperCase(),
                    style: TextStyle(
                      color: c.primary,
                      fontSize: AppFont.f12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: AppR.r16,
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < sec.rows.length; i++) ...[
                        _row(c, sec.rows[i].$1, sec.rows[i].$2),
                        if (i < sec.rows.length - 1)
                          Divider(height: 1, color: c.border.withOpacity(0.6)),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.s24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(AppColors c, String keys, String desc) {
    // Seçenekleri ayır: "A  /  B" -> ["A", "B"]; her seçenek kendi içinde "+" ile tuşlara bölünür
    final options = keys.split('  /  ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16, vertical: AppSpace.s12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 5,
            child: Wrap(
              spacing: AppSpace.s8,
              runSpacing: AppSpace.s6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (var i = 0; i < options.length; i++) ...[
                  if (i > 0)
                    Text('veya', style: TextStyle(color: c.textHint, fontSize: AppFont.f12)),
                  for (final k in options[i].split(' + ')) _key(c, k.trim()),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            flex: 6,
            child: Text(
              desc,
              style: TextStyle(color: c.textPrimary, fontSize: AppFont.f14, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _key(AppColors c, String k) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s8, vertical: AppSpace.s4),
      decoration: BoxDecoration(
        color: c.surfaceVariant,
        borderRadius: AppR.r6,
        border: Border.all(color: c.border),
      ),
      child: Text(
        k,
        style: TextStyle(
          color: c.textPrimary,
          fontSize: AppFont.f12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Section {
  final String title;
  final List<(String, String)> rows;
  const _Section(this.title, this.rows);
}