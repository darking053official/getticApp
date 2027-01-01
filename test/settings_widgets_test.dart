// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gettic/widgets/settings_widgets.dart';

Widget _app(Widget home) => MaterialApp(home: home);

void main() {
  group('turkishUpperCase', () {
    test('upper-cases with Turkish dotted/dotless i rules', () {
      expect(turkishUpperCase('Geliştiriciler'), 'GELİŞTİRİCİLER');
      expect(turkishUpperCase('Gizlilik'), 'GİZLİLİK');
      expect(turkishUpperCase('Sessiz saatler'), 'SESSİZ SAATLER');
      expect(turkishUpperCase('değişen'), 'DEĞİŞEN');
      expect(turkishUpperCase('silinen'), 'SİLİNEN');
      expect(turkishUpperCase('yıllık'), 'YILLIK');
    });

    test('is idempotent and leaves non-letters alone', () {
      expect(turkishUpperCase(turkishUpperCase('Geliştiriciler')), 'GELİŞTİRİCİLER');
      expect(turkishUpperCase('abc 123 - x'), 'ABC 123 - X');
      expect(turkishUpperCase(''), '');
    });
  });

  testWidgets('SettingsSection upper-cases its title', (tester) async {
    await tester.pumpWidget(_app(const Scaffold(body: SettingsSection('Geliştiriciler'))));
    expect(find.text('GELİŞTİRİCİLER'), findsOneWidget);
  });

  testWidgets('SettingsTile shows icon, title and subtitle and reports taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_app(Scaffold(
      body: SettingsCard(
        children: [
          SettingsTile(
            icon: Icons.info,
            title: 'Başlık',
            subtitle: 'Alt yazı',
            onTap: () => taps++,
          ),
        ],
      ),
    )));

    expect(find.byIcon(Icons.info), findsOneWidget);
    expect(find.text('Başlık'), findsOneWidget);
    expect(find.text('Alt yazı'), findsOneWidget);

    await tester.tap(find.text('Başlık'));
    expect(taps, 1);
  });

  testWidgets('SettingsTile without onTap is inert and shows no chevron', (tester) async {
    await tester.pumpWidget(_app(const Scaffold(
      body: SettingsTile(icon: Icons.lock, title: 'Kapalı'),
    )));

    expect(find.byIcon(Icons.lock), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
  });

  testWidgets('SettingsSwitchTile reflects and reports its value', (tester) async {
    bool? changed;
    await tester.pumpWidget(_app(Scaffold(
      body: SettingsSwitchTile(
        icon: Icons.notifications,
        title: 'Bildirimler',
        value: false,
        onChanged: (v) => changed = v,
      ),
    )));

    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.tap(find.byType(Switch));
    expect(changed, isTrue);
  });

  testWidgets('SettingsScaffold renders a back arrow and the page title', (tester) async {
    await tester.pumpWidget(_app(const SettingsScaffold(title: 'Test', children: [])));
    expect(find.text('Test'), findsOneWidget);
    expect(find.byTooltip('Geri'), findsOneWidget);
  });
}
