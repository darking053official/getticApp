// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gettic/core/constants.dart';
import 'package:gettic/pages/about_page.dart';
import 'package:gettic/pages/changelog_page.dart';

Widget _app(Widget home) => MaterialApp(home: home);

/// Sayfa dikey olarak uzun; tüm bölümler görünür olsun ki ListView hepsini kursun.
void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  group('AppVersion', () {
    test('shows the build number when present', () {
      expect(const AppVersion(version: '1.1.0', build: '11').label, 'v1.1.0 (11)');
    });

    test('omits an empty build number', () {
      expect(const AppVersion(version: '1.1.0').label, 'v1.1.0');
      expect(const AppVersion(version: '1.1.0', build: '').label, 'v1.1.0');
    });

    test('loadAppVersion falls back to the constant when platform info is unavailable',
        () async {
      final v = await loadAppVersion();
      expect(v.version, AppConstants.appVersion);
      expect(v.label, 'v${AppConstants.appVersion}');
    });
  });

  group('AboutPage', () {
    testWidgets('shows the app name, tagline and version', (tester) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_app(const AboutPage()));
      await tester.pump();

      expect(find.text('Hakkında'), findsOneWidget);
      expect(find.text(AppConstants.appName), findsOneWidget);
      expect(find.text(AppConstants.appTagline), findsOneWidget);
      expect(find.text('v${AppConstants.appVersion}'), findsOneWidget);
    });

    testWidgets('lists both developers with their e-mail addresses', (tester) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_app(const AboutPage()));
      await tester.pump();

      expect(find.text('GELİŞTİRİCİLER'), findsOneWidget);
      expect(find.text('anbu141'), findsOneWidget);
      expect(find.text('anbu141@disroot.org'), findsOneWidget);
      expect(find.text('darking053'), findsOneWidget);
      expect(find.text('darking053@protonmail.com'), findsOneWidget);
    });

    testWidgets('offers project links, release notes, update check and licenses',
        (tester) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_app(const AboutPage()));
      await tester.pump();

      for (final label in [
        'Web sitesi',
        'Kaynak kodu',
        'GitHub aynası',
        'Destek',
        'Sürüm notları',
        'Gizlilik raporu',
        'Güncellemeleri kontrol et',
        'Açık kaynak lisansları',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text(AppConstants.supportEmail), findsOneWidget);
    });

    testWidgets('opens the release notes page from its tile', (tester) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_app(const AboutPage()));
      await tester.pump();

      await tester.tap(find.text('Sürüm notları'));
      await tester.pumpAndSettle();

      expect(find.byType(ChangelogPage), findsOneWidget);
      expect(find.text('Sürüm notları'), findsOneWidget);
      expect(find.text('v${AppConstants.appVersion}'), findsOneWidget);
    });
  });
}
