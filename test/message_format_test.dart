// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

import 'package:flutter_test/flutter_test.dart';
import 'package:gettic/core/message_format.dart';

MessageRun _r(String text, [List<MessageStyle> styles = const []]) =>
    MessageRun(text, Set.unmodifiable(styles));

/// Testlerde karşılaştırmayı kolaylaştırmak için parçaları "metin|biçimler" dizisine çevirir.
List<String> _describe(List<MessageRun> runs) => runs
    .map((r) => '${r.text}|${(r.styles.map((s) => s.name).toList()..sort()).join(',')}')
    .toList();

List<String> _parse(String s) => _describe(parseMessageFormatting(s));

void main() {
  group('parseMessageFormatting', () {
    test('returns nothing for empty input and one plain run for plain text', () {
      expect(parseMessageFormatting(''), isEmpty);
      expect(parseMessageFormatting('merhaba'), [_r('merhaba')]);
      expect(parseMessageFormatting('iki satır\nikinci satır'), [_r('iki satır\nikinci satır')]);
    });

    test('bold with double asterisks or double underscores', () {
      expect(parseMessageFormatting('**kalın**'), [_r('kalın', [MessageStyle.bold])]);
      expect(parseMessageFormatting('a __b__ c'), [
        _r('a '),
        _r('b', [MessageStyle.bold]),
        _r(' c'),
      ]);
    });

    test('italic with single asterisks or underscores', () {
      expect(parseMessageFormatting('*italik*'), [_r('italik', [MessageStyle.italic])]);
      expect(parseMessageFormatting('_italik_'), [_r('italik', [MessageStyle.italic])]);
    });

    test('strikethrough needs double tildes; a single tilde is literal', () {
      expect(parseMessageFormatting('~~üst~~'), [_r('üst', [MessageStyle.strike])]);
      expect(parseMessageFormatting('a ~ b'), [_r('a ~ b')]);
    });

    test('inline code keeps its content verbatim and ignores markers inside', () {
      expect(parseMessageFormatting('`kod`'), [_r('kod', [MessageStyle.code])]);
      expect(parseMessageFormatting('a `**x**` b'), [
        _r('a '),
        _r('**x**', [MessageStyle.code]),
        _r(' b'),
      ]);
      expect(parseMessageFormatting('``'), [_r('``')], reason: 'empty code span is literal');
    });

    test('nested and combined styles', () {
      expect(parseMessageFormatting('**kalın *ve italik***'), [
        _r('kalın ', [MessageStyle.bold]),
        _r('ve italik', [MessageStyle.bold, MessageStyle.italic]),
      ]);
      expect(_parse('***üçlü***'), ['üçlü|bold,italic']);
      expect(_parse('~~**her ikisi**~~'), ['her ikisi|bold,strike']);
      expect(_parse('**_a_**'), ['a|bold,italic']);
    });

    test('backslash escapes a marker', () {
      expect(parseMessageFormatting(r'\*a\*'), [_r('*a*')]);
      expect(parseMessageFormatting(r'a\\b'), [_r(r'a\b')]);
      expect(parseMessageFormatting(r'\`\`\`'), [_r('```')]);
      expect(parseMessageFormatting(r'\n'), [_r(r'\n')], reason: 'only markers are escapable');
    });

    test('underscores inside words are literal (snake_case, file names, URLs)', () {
      expect(parseMessageFormatting('snake_case_word'), [_r('snake_case_word')]);
      expect(parseMessageFormatting('https://example.com/a_b_c'), [_r('https://example.com/a_b_c')]);
      expect(parseMessageFormatting('1_000_000'), [_r('1_000_000')]);
    });

    test('asterisks inside words do emphasise', () {
      expect(parseMessageFormatting('foo*bar*baz'), [
        _r('foo'),
        _r('bar', [MessageStyle.italic]),
        _r('baz'),
      ]);
    });

    test('markers next to whitespace do not open or close', () {
      expect(parseMessageFormatting('** boş **'), [_r('** boş **')]);
      expect(parseMessageFormatting('a * b * c'), [_r('a * b * c')]);
      expect(parseMessageFormatting('x _ y _ z'), [_r('x _ y _ z')]);
      expect(_parse('*a *b*'), ['a *b|italic'],
          reason: 'the second marker follows a space, so it is literal and the run stays whole');
    });

    test('unclosed markers stay in the text where they were typed', () {
      expect(parseMessageFormatting('*a'), [_r('*a')]);
      expect(parseMessageFormatting('a *'), [_r('a *')]);
      expect(parseMessageFormatting('**a*b**'), [
        _r('a*b', [MessageStyle.bold]),
      ], reason: 'the inner marker cannot open, so it is kept inside the bold run');
      expect(parseMessageFormatting('**_a'), [_r('**_a')]);
      expect(parseMessageFormatting('***'), [_r('***')]);
      expect(parseMessageFormatting('a `b'), [_r('a `b')]);
    });

    test('a stray unclosed marker does not swallow later groups', () {
      expect(parseMessageFormatting('*a **b** c'), [
        _r('*a '),
        _r('b', [MessageStyle.bold]),
        _r(' c'),
      ]);
      expect(_parse('**kalın *ve **ikinci**'), ['kalın *ve **ikinci|bold'],
          reason: 'literal markers stay, the whole group is bold');
    });

    test('closer for underscore must not be followed by a letter', () {
      expect(parseMessageFormatting('_a_b_'), [_r('a_b', [MessageStyle.italic])]);
    });

    test('adjacent groups of the same style', () {
      expect(parseMessageFormatting('*a* *b*'), [
        _r('a', [MessageStyle.italic]),
        _r(' '),
        _r('b', [MessageStyle.italic]),
      ]);
      expect(parseMessageFormatting('~~a~~b~~c~~'), [
        _r('a', [MessageStyle.strike]),
        _r('b'),
        _r('c', [MessageStyle.strike]),
      ]);
    });

    test('works with Turkish letters and emoji', () {
      expect(parseMessageFormatting('**Merhaba dünya şüphe**'), [
        _r('Merhaba dünya şüphe', [MessageStyle.bold]),
      ]);
      expect(parseMessageFormatting('*🙂*'), [_r('🙂', [MessageStyle.italic])]);
      expect(parseMessageFormatting('ığşçöü_ğ'), [_r('ığşçöü_ğ')], reason: 'intraword underscore');
    });

    test('closer is not matched inside a code span', () {
      expect(parseMessageFormatting('*a `*` b*'), [
        _r('a ', [MessageStyle.italic]),
        _r('*', [MessageStyle.italic, MessageStyle.code]),
        _r(' b', [MessageStyle.italic]),
      ]);
    });

    test('runs are immutable value objects', () {
      final run = parseMessageFormatting('**x**').single;
      expect(run.styles, isA<Set<MessageStyle>>());
      expect(() => run.styles.add(MessageStyle.code), throwsUnsupportedError);
      expect(run, _r('x', [MessageStyle.bold]));
      expect(run.hasStyles, isTrue);
      expect(_r('x').hasStyles, isFalse);
    });
  });

  group('stripMessageFormatting', () {
    test('removes markers and resolves escapes', () {
      expect(stripMessageFormatting('**kalın** ve *italik*'), 'kalın ve italik');
      expect(stripMessageFormatting('~~üst~~ `kod` __b__'), 'üst kod b');
      expect(stripMessageFormatting(r'\*a\*'), '*a*');
    });

    test('keeps unclosed and literal markers', () {
      expect(stripMessageFormatting('*a'), '*a');
      expect(stripMessageFormatting('snake_case a ~ b'), 'snake_case a ~ b');
    });

    test('passes through empty and plain text', () {
      expect(stripMessageFormatting(''), '');
      expect(stripMessageFormatting('düz metin'), 'düz metin');
    });

    test('round-trips: stripped output equals the concatenation of run texts', () {
      const samples = ['**a** *b* ~~c~~ `d`', '*a*b**', '_x_', '', '```', r'\*'];
      for (final s in samples) {
        final joined = parseMessageFormatting(s).map((r) => r.text).join();
        expect(stripMessageFormatting(s), joined, reason: s);
      }
    });
  });
}
