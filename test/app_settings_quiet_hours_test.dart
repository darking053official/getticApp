// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

import 'package:flutter_test/flutter_test.dart';
import 'package:gettic/core/app_settings.dart';
import 'package:gettic/core/quiet_hours.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads quiet hours from stored preferences', () async {
    SharedPreferences.setMockInitialValues({
      'settings_quietHoursEnabled': true,
      'settings_quietHoursStart': 23 * 60,
      'settings_quietHoursEnd': 9 * 60,
    });
    final s = AppSettings.instance;
    await s.ensureLoaded();

    expect(s.quietHours, const QuietHours(enabled: true, startMinute: 23 * 60, endMinute: 9 * 60));
    expect(s.quietHours.label, '23:00 – 09:00');
    expect(s.quietHours.crossesMidnight, isTrue);
  });

  test('falls back to the current values for missing or out-of-range fields', () async {
    SharedPreferences.setMockInitialValues({
      'settings_quietHoursEnabled': true,
      'settings_quietHoursStart': 5000,
    });
    final s = AppSettings.instance;
    // importJson diğer alanlarda olduğu gibi geçersiz değerlerde mevcut değere düşer.
    await s.update(() => s.quietHours = QuietHours.defaults);
    await s.importJson({
      'quietHoursEnabled': true,
      'quietHoursStart': 5000,
      'quietHoursEnd': -1,
    });
    expect(s.quietHours.enabled, isTrue);
    expect(s.quietHours.startMinute, QuietHours.defaultStart);
    expect(s.quietHours.endMinute, QuietHours.defaultEnd);
  });

  test('persists quiet hours through update()', () async {
    final s = AppSettings.instance;
    await s.update(() => s.quietHours = const QuietHours(enabled: true, startMinute: 600, endMinute: 700));

    final p = await SharedPreferences.getInstance();
    expect(p.getBool('settings_quietHoursEnabled'), isTrue);
    expect(p.getInt('settings_quietHoursStart'), 600);
    expect(p.getInt('settings_quietHoursEnd'), 700);
    expect(s.quietHours, const QuietHours(enabled: true, startMinute: 600, endMinute: 700));
  });

  test('exports and imports quiet hours with the other preferences', () async {
    final s = AppSettings.instance;
    final json = s.toJson();
    expect(json['quietHoursEnabled'], isTrue);
    expect(json['quietHoursStart'], 600);
    expect(json['quietHoursEnd'], 700);

    await s.importJson({'quietHoursEnabled': false, 'quietHoursStart': 0, 'quietHoursEnd': 1439});
    expect(s.quietHours, const QuietHours(enabled: false, startMinute: 0, endMinute: 1439));
  });

  test('reset() turns quiet hours off with the default range', () async {
    final s = AppSettings.instance;
    await s.reset();
    expect(s.quietHours, QuietHours.defaults);
    expect(s.quietHours.enabled, isFalse);
    expect(s.isQuietNow, isFalse);
  });
}
