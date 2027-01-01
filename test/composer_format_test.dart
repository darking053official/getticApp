// Geliştiren: anbu141 <anbu141@disroot.org> — Ocak 2027
// Lisans: GNU GPL v3, bkz. LICENSE

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gettic/widgets/composer_format.dart';

TextEditingValue _v(String text, int base, [int? extent]) => TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: base, extentOffset: extent ?? base),
    );

void main() {
  group('applyFormatMarker', () {
    test('wraps a selection and keeps the inner text selected', () {
      final out = applyFormatMarker(_v('merhaba dünya', 0, 7), '**');
      expect(out.text, '**merhaba** dünya');
      expect(out.selection.baseOffset, 2);
      expect(out.selection.extentOffset, 9);
    });

    test('works with a reversed selection and multi-line text', () {
      final out = applyFormatMarker(_v('a\nb\nc', 5, 1), '*');
      expect(out.text, 'a*\nb\nc*');
      expect(out.selection.baseOffset, 2);
      expect(out.selection.extentOffset, 6);
    });

    test('inserts an empty pair at the caret and places the caret between', () {
      final out = applyFormatMarker(_v('abc', 1), '`');
      expect(out.text, 'a``bc');
      expect(out.selection.isCollapsed, isTrue);
      expect(out.selection.baseOffset, 2);
    });

    test('inserts at the end when there is no valid selection', () {
      final out = applyFormatMarker(const TextEditingValue(text: 'abc'), '~~');
      expect(out.text, 'abc~~~~');
      expect(out.selection.baseOffset, 5);
    });

    test('a second press on a wrapped selection removes the markers', () {
      final once = applyFormatMarker(_v('x kalın y', 2, 7), '**');
      expect(once.text, 'x **kalın** y');
      final twice = applyFormatMarker(once, '**');
      expect(twice.text, 'x kalın y');
      expect(twice.selection.baseOffset, 2);
      expect(twice.selection.extentOffset, 7);
    });

    test('clamps an out-of-range selection instead of throwing', () {
      final out = applyFormatMarker(_v('ab', 1, 99), '*');
      expect(out.text, 'a*b*');
    });

    test('every composer format marker round-trips', () {
      for (final f in kComposerFormats) {
        final once = applyFormatMarker(_v('a kelime b', 2, 8), f.marker);
        expect(once.text, 'a ${f.marker}kelime${f.marker} b', reason: f.label);
        final twice = applyFormatMarker(once, f.marker);
        expect(twice.text, 'a kelime b', reason: f.label);
      }
    });
  });
}
