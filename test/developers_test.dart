// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

import 'package:flutter_test/flutter_test.dart';
import 'package:gettic/core/developers.dart';

void main() {
  group('kDevelopers', () {
    test('lists exactly anbu141 and darking053 with their public addresses', () {
      expect(kDevelopers.map((d) => d.name).toList(), ['anbu141', 'darking053']);
      expect(kDevelopers.map((d) => d.email).toList(),
          ['anbu141@disroot.org', 'darking053@protonmail.com']);
    });

    test('every developer has a non-empty name and a syntactically valid email', () {
      expect(kDevelopers, isNotEmpty);
      for (final d in kDevelopers) {
        expect(d.name.trim(), isNotEmpty, reason: 'name of $d');
        expect(d.hasValidEmail, isTrue, reason: 'email of $d');
      }
    });

    test('names and addresses are unique', () {
      expect(kDevelopers.map((d) => d.name).toSet().length, kDevelopers.length);
      expect(kDevelopers.map((d) => d.email.toLowerCase()).toSet().length, kDevelopers.length);
    });
  });

  group('Developer', () {
    const d = Developer(name: 'anbu141', email: 'anbu141@disroot.org');

    test('builds a mailto URI for the address', () {
      expect(d.mailto.toString(), 'mailto:anbu141@disroot.org');
    });

    test('uses the first character, upper-cased, as initials', () {
      expect(d.initials, 'A');
      expect(const Developer(name: ' darking053 ', email: 'x@y.z').initials, 'D');
      expect(const Developer(name: '   ', email: 'x@y.z').initials, '?');
    });

    test('rejects malformed addresses', () {
      for (final bad in ['', 'anbu141', 'anbu141@', '@disroot.org', 'a b@x.y', 'a@x@y']) {
        expect(Developer(name: 'n', email: bad).hasValidEmail, isFalse, reason: bad);
      }
      expect(const Developer(name: 'n', email: 'a@sub.domain.co').hasValidEmail, isTrue);
    });

    test('compares by name and email', () {
      expect(d, const Developer(name: 'anbu141', email: 'anbu141@disroot.org'));
      expect(d == const Developer(name: 'anbu141', email: 'other@disroot.org'), isFalse);
      expect(d.hashCode, const Developer(name: 'anbu141', email: 'anbu141@disroot.org').hashCode);
    });
  });

  group('developerNamesSummary', () {
    test('joins names with a comma', () {
      expect(developerNamesSummary(), 'anbu141, darking053');
    });

    test('skips blank names and tolerates an empty list', () {
      expect(
        developerNamesSummary(const [
          Developer(name: 'a', email: 'a@b.c'),
          Developer(name: '  ', email: 'x@y.z'),
          Developer(name: 'b', email: 'b@b.c'),
        ]),
        'a, b',
      );
      expect(developerNamesSummary(const []), '');
    });
  });
}
