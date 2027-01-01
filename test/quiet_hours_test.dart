// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

import 'package:flutter_test/flutter_test.dart';
import 'package:gettic/core/quiet_hours.dart';

DateTime _at(int h, int m) => DateTime(2027, 1, 1, h, m);

void main() {
  group('QuietHours.isActiveAt', () {
    const overnight = QuietHours(enabled: true, startMinute: 22 * 60, endMinute: 8 * 60);

    test('an overnight range covers late evening and early morning', () {
      expect(overnight.isActiveAt(_at(23, 0)), isTrue);
      expect(overnight.isActiveAt(_at(23, 59)), isTrue);
      expect(overnight.isActiveAt(_at(0, 0)), isTrue);
      expect(overnight.isActiveAt(_at(3, 30)), isTrue);
      expect(overnight.isActiveAt(_at(7, 59)), isTrue);
    });

    test('an overnight range excludes the day', () {
      expect(overnight.isActiveAt(_at(8, 0)), isFalse, reason: 'end is exclusive');
      expect(overnight.isActiveAt(_at(12, 0)), isFalse);
      expect(overnight.isActiveAt(_at(21, 59)), isFalse);
    });

    test('the start is inclusive', () {
      expect(overnight.isActiveAt(_at(22, 0)), isTrue);
    });

    test('a daytime range does not cross midnight', () {
      const day = QuietHours(enabled: true, startMinute: 13 * 60, endMinute: 17 * 60);
      expect(day.crossesMidnight, isFalse);
      expect(day.isActiveAt(_at(13, 0)), isTrue);
      expect(day.isActiveAt(_at(15, 0)), isTrue);
      expect(day.isActiveAt(_at(16, 59)), isTrue);
      expect(day.isActiveAt(_at(17, 0)), isFalse);
      expect(day.isActiveAt(_at(12, 59)), isFalse);
      expect(day.isActiveAt(_at(2, 0)), isFalse);
    });

    test('is never active when disabled', () {
      const off = QuietHours(enabled: false, startMinute: 22 * 60, endMinute: 8 * 60);
      expect(off.isActiveAt(_at(23, 0)), isFalse);
      expect(off.isActiveAt(_at(3, 0)), isFalse);
    });

    test('equal start and end means an empty range', () {
      const empty = QuietHours(enabled: true, startMinute: 300, endMinute: 300);
      expect(empty.isEmpty, isTrue);
      expect(empty.isNotEmpty, isFalse);
      for (var h = 0; h < 24; h++) {
        expect(empty.isActiveAt(_at(h, 0)), isFalse, reason: '$h:00');
      }
    });

    test('defaults are off, 22:00 to 08:00', () {
      expect(QuietHours.defaults.enabled, isFalse);
      expect(QuietHours.defaults.label, '22:00 – 08:00');
      expect(QuietHours.defaults.crossesMidnight, isTrue);
      expect(const QuietHours().isActiveAt(_at(23, 0)), isFalse);
    });

    test('a range from 00:00 to 23:59 covers almost the whole day', () {
      const wholeDay = QuietHours(enabled: true, startMinute: 0, endMinute: 1439);
      expect(wholeDay.isActiveAt(_at(0, 0)), isTrue);
      expect(wholeDay.isActiveAt(_at(12, 0)), isTrue);
      expect(wholeDay.isActiveAt(_at(23, 58)), isTrue);
      expect(wholeDay.isActiveAt(_at(23, 59)), isFalse);
    });
  });

  group('QuietHours.formatMinute', () {
    test('pads hours and minutes', () {
      expect(QuietHours.formatMinute(0), '00:00');
      expect(QuietHours.formatMinute(8 * 60 + 5), '08:05');
      expect(QuietHours.formatMinute(22 * 60), '22:00');
      expect(QuietHours.formatMinute(23 * 60 + 59), '23:59');
    });

    test('wraps out-of-range values into the day', () {
      expect(QuietHours.formatMinute(24 * 60), '00:00');
      expect(QuietHours.formatMinute(-1), '23:59');
      expect(QuietHours.formatMinute(1440 + 90), '01:30');
    });
  });

  group('QuietHours JSON', () {
    test('round-trips through toJson', () {
      const q = QuietHours(enabled: true, startMinute: 21 * 60 + 30, endMinute: 6 * 60 + 15);
      expect(QuietHours.fromJson(q.toJson()), q);
      expect(q.label, '21:30 – 06:15');
    });

    test('falls back field by field on bad input', () {
      final q = QuietHours.fromJson({'enabled': true, 'start': 5000, 'end': -3});
      expect(q.enabled, isTrue);
      expect(q.startMinute, QuietHours.defaultStart);
      expect(q.endMinute, QuietHours.defaultEnd);
    });

    test('rejects non-integers and non-numeric values', () {
      expect(QuietHours.fromJson({'start': 12.5}).startMinute, QuietHours.defaultStart);
      expect(QuietHours.fromJson({'start': '600'}).startMinute, QuietHours.defaultStart);
      expect(QuietHours.fromJson({'start': 600.0}).startMinute, 600, reason: 'whole doubles are fine');
    });

    test('uses the fallback when the input is not a map and when a field is missing', () {
      const fb = QuietHours(enabled: true, startMinute: 100, endMinute: 200);
      expect(QuietHours.fromJson(null, fallback: fb), fb);
      expect(QuietHours.fromJson('x', fallback: fb), fb);
      expect(QuietHours.fromJson({}, fallback: fb), fb);
      expect(QuietHours.fromJson({'enabled': false}, fallback: fb),
          const QuietHours(enabled: false, startMinute: 100, endMinute: 200));
    });
  });

  group('QuietHours value semantics', () {
    test('copyWith changes only the given fields', () {
      const q = QuietHours(enabled: true, startMinute: 600, endMinute: 700);
      expect(q.copyWith(enabled: false), const QuietHours(enabled: false, startMinute: 600, endMinute: 700));
      expect(q.copyWith(startMinute: 1), const QuietHours(enabled: true, startMinute: 1, endMinute: 700));
      expect(q.copyWith(), q);
    });

    test('compares by value', () {
      const a = QuietHours(enabled: true, startMinute: 1, endMinute: 2);
      const b = QuietHours(enabled: true, startMinute: 1, endMinute: 2);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == const QuietHours(enabled: false, startMinute: 1, endMinute: 2), isFalse);
      expect(a.toString(), 'QuietHours(on, 00:01 – 00:02)');
    });
  });
}
