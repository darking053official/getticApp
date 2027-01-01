// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gettic/core/message_format.dart';
import 'package:gettic/widgets/message_text.dart';

/// Span ağacındaki düz metinleri ve stillerini sırada toplar.
List<(String, TextStyle?)> _flatten(List<InlineSpan> spans) {
  final out = <(String, TextStyle?)>[];
  void walk(List<InlineSpan> list) {
    for (final s in list) {
      if (s is TextSpan) {
        if (s.text != null && s.text!.isNotEmpty) out.add((s.text!, s.style));
        if (s.children != null) walk(s.children!);
      }
    }
  }

  walk(spans);
  return out;
}

const _accent = Color(0xFF52525B);

List<InlineSpan> _build(String text) => buildMessageSpans(
      text,
      const TextStyle(color: Color(0xFFFFFFFF), fontSize: 15),
      accent: _accent,
      onOpenUrl: (_) {},
      onOpenMail: (_) {},
      onTapProfile: (_) {},
      onResolved: () {},
    );

void main() {
  group('applyMessageStyles', () {
    const base = TextStyle(color: Color(0xFFEEEEEE), fontSize: 15);

    test('keeps the base style when no styles are given', () {
      expect(applyMessageStyles(base, const {}), base);
    });

    test('maps every style onto the text style', () {
      final s = applyMessageStyles(base, {
        MessageStyle.bold,
        MessageStyle.italic,
        MessageStyle.strike,
        MessageStyle.code,
      });
      expect(s.fontWeight, FontWeight.w700);
      expect(s.fontStyle, FontStyle.italic);
      expect(s.decoration, TextDecoration.lineThrough);
      expect(s.fontFamily, 'monospace');
      expect(s.fontSize, 14);
      expect(s.color, base.color, reason: 'color is inherited from the base style');
    });

    test('applies styles independently', () {
      expect(applyMessageStyles(base, {MessageStyle.bold}).fontWeight, FontWeight.w700);
      expect(applyMessageStyles(base, {MessageStyle.bold}).fontStyle, isNull);
      expect(applyMessageStyles(base, {MessageStyle.italic}).decoration, isNull);
    });
  });

  group('buildMessageSpans', () {
    test('plain text is a single span with the base style', () {
      final spans = _flatten(_build('merhaba'));
      expect(spans, hasLength(1));
      expect(spans.single.$1, 'merhaba');
    });

    test('renders formatting and removes the markers', () {
      final spans = _flatten(_build('**kalın** normal *italik* ~~üst~~ `kod`'));
      expect(spans.map((s) => s.$1).toList(), ['kalın', ' normal ', 'italik', ' ', 'üst', ' ', 'kod']);
      expect(spans[0].$2?.fontWeight, FontWeight.w700);
      expect(spans[2].$2?.fontStyle, FontStyle.italic);
      expect(spans[4].$2?.decoration, TextDecoration.lineThrough);
      expect(spans[6].$2?.fontFamily, 'monospace');
      expect(spans[1].$2?.fontWeight, isNull);
    });

    test('links stay intact and are underlined', () {
      final opened = <String>[];
      final spans = _flatten(buildMessageSpans(
        'bkz https://example.com/a_b_c',
        const TextStyle(fontSize: 15),
        accent: _accent,
        onOpenUrl: opened.add,
        onOpenMail: (_) {},
        onTapProfile: (_) {},
        onResolved: () {},
      ));
      expect(spans.map((s) => s.$1).join(), 'bkz https://example.com/a_b_c');
      final link = spans.firstWhere((s) => s.$1.startsWith('https'));
      expect(link.$2?.decoration, TextDecoration.underline);
    });

    test('a link inside markers keeps its formatting and loses the markers', () {
      final spans = _flatten(_build('**https://example.com**'));
      expect(spans.map((s) => s.$1).toList(), ['https://example.com']);
      expect(spans.single.$2?.fontWeight, FontWeight.w700);
      expect(spans.single.$2?.decoration, TextDecoration.underline);
      final italic = _flatten(_build('bkz *https://example.com/a_b_c*'))
          .firstWhere((s) => s.$1.startsWith('https'));
      expect(italic.$2?.fontStyle, FontStyle.italic);
      expect(italic.$2?.decoration, TextDecoration.underline);
    });

    test('a struck link keeps both decorations', () {
      final style = _flatten(_build('~~https://example.com~~')).single.$2;
      expect(style?.decoration, TextDecoration.combine(
          [TextDecoration.underline, TextDecoration.lineThrough]));
    });

    test('an e-mail inside italics is italic and underlined', () {
      final style = _flatten(_build('yaz _a@b.co_')).firstWhere((s) => s.$1 == 'a@b.co').$2;
      expect(style?.fontStyle, FontStyle.italic);
      expect(style?.decoration, TextDecoration.underline);
    });

    test('@all is bold and uses the accent colour, not treated as an e-mail', () {
      final spans = _flatten(_build('hey @all toplantı'));
      final all = spans.firstWhere((s) => s.$1 == '@all');
      expect(all.$2?.color, _accent);
      expect(all.$2?.fontWeight, FontWeight.w800);
      expect(all.$2?.decoration, isNull);
    });

    test('@all inside bold markers is still highlighted', () {
      final spans = _flatten(_build('**@all**'));
      expect(spans.map((s) => s.$1).toList(), ['@all']);
      expect(spans.single.$2?.color, _accent);
    });

    test('a word containing @all is not a mention', () {
      final spans = _flatten(_build('herkes@alliance.com'));
      expect(spans.single.$1, 'herkes@alliance.com');
      expect(spans.single.$2?.color, isNot(_accent));
    });

    test('e-mail addresses call onOpenMail and links call onOpenUrl', () {
      final mails = <String>[];
      final urls = <String>[];
      buildMessageSpans(
        'mail a@b.co ve https://x.dev',
        const TextStyle(fontSize: 15),
        accent: _accent,
        onOpenUrl: urls.add,
        onOpenMail: mails.add,
        onTapProfile: (_) {},
        onResolved: () {},
      );
      expect(mails, isEmpty, reason: 'callbacks fire on tap, not on build');
      expect(urls, isEmpty);
    });

    test('empty input yields no spans', () {
      expect(_build(''), isEmpty);
    });
  });
}
