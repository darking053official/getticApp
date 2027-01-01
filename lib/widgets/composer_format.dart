// ============================================================
// lib/widgets/composer_format.dart
// Mesaj yazma alanında seçili metni biçim işaretiyle saran yardımcı
// (masaüstünde Ctrl+B / Ctrl+I / Ctrl+Shift+X / Ctrl+Shift+C).
// Geliştiren: anbu141 <anbu141@disroot.org> — Ocak 2027
// Lisans: GNU GPL v3, bkz. LICENSE
// ============================================================

import 'package:flutter/services.dart';

/// [value] içindeki seçimi [marker] ile sarar. Seçim yoksa boş bir çift ekler
/// ve imleci araya koyar. Seçim zaten bu işaretle sarılıysa işaretleri kaldırır
/// (ikinci basış biçimi geri alır). İç metin seçili kalır.
TextEditingValue applyFormatMarker(TextEditingValue value, String marker) {
  final text = value.text;
  final sel = value.selection;

  // Geçersiz ya da boş seçim (imleç): boş çift ekle, imleci araya koy.
  if (!sel.isValid || sel.isCollapsed) {
    final at = sel.isValid ? sel.baseOffset.clamp(0, text.length) : text.length;
    final next = '${text.substring(0, at)}$marker$marker${text.substring(at)}';
    return TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: at + marker.length),
    );
  }

  final start = sel.start.clamp(0, text.length);
  final end = sel.end.clamp(0, text.length);
  final inner = text.substring(start, end);

  // Zaten sarılı mı? (Ctrl+B iki kez: biçimi kaldır)
  final before = start >= marker.length ? text.substring(start - marker.length, start) : '';
  final after = end + marker.length <= text.length ? text.substring(end, end + marker.length) : '';
  if (before == marker && after == marker) {
    final next =
        '${text.substring(0, start - marker.length)}$inner${text.substring(end + marker.length)}';
    return TextEditingValue(
      text: next,
      selection: TextSelection(
        baseOffset: start - marker.length,
        extentOffset: start - marker.length + inner.length,
      ),
    );
  }

  final next = '${text.substring(0, start)}$marker$inner$marker${text.substring(end)}';
  return TextEditingValue(
    text: next,
    selection: TextSelection(
      baseOffset: start + marker.length,
      extentOffset: start + marker.length + inner.length,
    ),
  );
}

/// Biçim işaretleri ve kısayolları. Sıra: kalın, italik, üstü çizik, kod.
const List<({String marker, String label})> kComposerFormats = [
  (marker: '**', label: 'kalın'),
  (marker: '*', label: 'italik'),
  (marker: '~~', label: 'üstü çizik'),
  (marker: '`', label: 'kod'),
];
