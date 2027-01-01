// ============================================================
// lib/widgets/message_text.dart
// Mesaj metnini satır içi parçalara (InlineSpan) çeviren, widget'tan bağımsız mantık:
//  1. biçimlendirme dış katmandır (**kalın**, *italik*, ~~üstü çizik~~, `kod`)
//  2. her parçanın içinde bağlantılar, e-posta, @all ve etiketler (<@id>, @kullanıcı)
// Geliştiren: anbu141 <anbu141@disroot.org> — Ocak 2027
// Lisans: GNU GPL v3, bkz. LICENSE
// ============================================================

import 'package:flutter/gestures.dart';
import 'package:flutter/painting.dart';

import '../core/message_format.dart';
import '../services/mention_ref.dart';

/// [base] üzerine [styles] biçimlerini uygular. Renk gibi mevcut özellikler korunur.
TextStyle applyMessageStyles(TextStyle base, Set<MessageStyle> styles) {
  var s = base;
  if (styles.contains(MessageStyle.bold)) {
    s = s.copyWith(fontWeight: FontWeight.w700);
  }
  if (styles.contains(MessageStyle.italic)) {
    s = s.copyWith(fontStyle: FontStyle.italic);
  }
  if (styles.contains(MessageStyle.strike)) {
    s = s.copyWith(decoration: TextDecoration.lineThrough, decorationColor: base.color);
  }
  if (styles.contains(MessageStyle.code)) {
    final size = base.fontSize ?? 15;
    s = s.copyWith(
      fontFamily: 'monospace',
      fontSize: size - 1,
      backgroundColor: base.color?.withOpacity(0.12),
    );
  }
  return s;
}

/// Bağlantı, @all ve e-posta adreslerini bulur.
final RegExp kMessageLinkRe = RegExp(
  r'https?://[^\s]+|(?<=^|\s)@all\b|[\w.+-]+@[\w-]+(?:\.[\w-]+)+',
  caseSensitive: false,
);

/// [style] üzerine alt çizgi ekler; varsa üstü çizgiyi korur.
TextStyle _underlined(TextStyle style) {
  final deco = <TextDecoration>[
    TextDecoration.underline,
    if (style.decoration == TextDecoration.lineThrough) TextDecoration.lineThrough,
  ];
  return style.copyWith(decoration: TextDecoration.combine(deco));
}

/// Mesaj metnini satır içi parçalara çevirir:
///  - **kalın**, *italik*, ~~üstü çizik~~, `kod` biçimlendirmesi
///  - bağlantılar ve e-posta adresleri altı çizilir; tıklanınca [onOpenUrl] / [onOpenMail]
///  - @all kalın ve [accent] renkli
///  - <@id> ve @kullanıcı etiketleri (buildMentionSpans)
List<InlineSpan> buildMessageSpans(
  String text,
  TextStyle base, {
  required Color accent,
  required void Function(String url) onOpenUrl,
  required void Function(String email) onOpenMail,
  required void Function(int id) onTapProfile,
  required void Function() onResolved,
}) {
  final spans = <InlineSpan>[];

  /// Bir biçimli parçanın içindeki düz metni etiketlerle ekler.
  void addPlain(String part, TextStyle style) {
    spans.addAll(buildMentionSpans(
      part,
      style,
      onTapProfile: onTapProfile,
      onResolved: onResolved,
    ));
  }

  for (final run in parseMessageFormatting(text)) {
    final style = run.styles.isEmpty ? base : applyMessageStyles(base, run.styles);
    var last = 0;
    for (final m in kMessageLinkRe.allMatches(run.text)) {
      if (m.start > last) addPlain(run.text.substring(last, m.start), style);
      final hit = m.group(0)!;
      if (hit.toLowerCase() == '@all') {
        // @all etiketi: kalın, ana renk (e-posta dalından önce bakılmalı)
        spans.add(TextSpan(
          text: hit,
          style: style.copyWith(color: accent, fontWeight: FontWeight.w800),
        ));
      } else if (hit.startsWith('http')) {
        spans.add(TextSpan(
          text: hit,
          style: _underlined(style),
          recognizer: TapGestureRecognizer()..onTap = () => onOpenUrl(hit),
        ));
      } else {
        // E-posta adresi: mail uygulamasında yeni mesaj
        spans.add(TextSpan(
          text: hit,
          style: _underlined(style),
          recognizer: TapGestureRecognizer()..onTap = () => onOpenMail(hit),
        ));
      }
      last = m.end;
    }
    if (last < run.text.length) addPlain(run.text.substring(last), style);
  }
  return spans;
}
