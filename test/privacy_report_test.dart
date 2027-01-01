// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gettic/core/privacy_report.dart';
import 'package:gettic/pages/privacy_report_page.dart';

/// lockedDown'un belirli alanlarını değiştiren yeni bir fotoğraf.
PrivacySnapshot _snap({
  bool? appLockEnabled,
  int? autoLockMinutes,
  bool? messagePreviewEnabled,
  bool? readReceipts,
  bool? typingIndicator,
  bool? showOnlineStatus,
  bool? showLastSeen,
  bool? keyBackupEnabled,
  bool? detailedLog,
  int? activeSessions,
  bool keepSessions = true,
}) =>
    PrivacySnapshot(
      appLockEnabled: appLockEnabled ?? PrivacySnapshot.lockedDown.appLockEnabled,
      autoLockMinutes: autoLockMinutes ?? PrivacySnapshot.lockedDown.autoLockMinutes,
      messagePreviewEnabled: messagePreviewEnabled ?? PrivacySnapshot.lockedDown.messagePreviewEnabled,
      readReceipts: readReceipts ?? PrivacySnapshot.lockedDown.readReceipts,
      typingIndicator: typingIndicator ?? PrivacySnapshot.lockedDown.typingIndicator,
      showOnlineStatus: showOnlineStatus ?? PrivacySnapshot.lockedDown.showOnlineStatus,
      showLastSeen: showLastSeen ?? PrivacySnapshot.lockedDown.showLastSeen,
      keyBackupEnabled: keyBackupEnabled ?? PrivacySnapshot.lockedDown.keyBackupEnabled,
      detailedLog: detailedLog ?? PrivacySnapshot.lockedDown.detailedLog,
      activeSessions: keepSessions ? (activeSessions ?? PrivacySnapshot.lockedDown.activeSessions) : null,
    );

void main() {
  group('buildPrivacyReport', () {
    test('a locked down snapshot scores 100 with every check good', () {
      final r = buildPrivacyReport(PrivacySnapshot.lockedDown);
      expect(r.score, 100);
      expect(r.checks, isNotEmpty);
      expect(r.checks.every((c) => c.isGood), isTrue);
      expect(r.attentionCount, 0);
      expect(r.summary, 'Gizlilik ayarların iyi görünüyor.');
    });

    test('always lists end-to-end encryption as good', () {
      final e2ee = buildPrivacyReport(_snap()).byId('e2ee');
      expect(e2ee, isNotNull);
      expect(e2ee!.isGood, isTrue);
      expect(e2ee.settingsPath, isNull);
    });

    test('missing protections are flagged for attention', () {
      final r = buildPrivacyReport(_snap(
        appLockEnabled: false,
        autoLockMinutes: 0,
        keyBackupEnabled: false,
        messagePreviewEnabled: true,
        detailedLog: true,
      ));
      for (final id in ['applock', 'autolock', 'backup', 'preview', 'log']) {
        expect(r.byId(id)!.needsAttention, isTrue, reason: id);
        expect(r.byId(id)!.settingsPath, isNotNull, reason: 'a hint where to fix $id');
      }
    });

    test('sharing features are neutral choices when on and good when off', () {
      final on = buildPrivacyReport(_snap(readReceipts: true, typingIndicator: true));
      expect(on.byId('receipts')!.level, PrivacyLevel.neutral);
      expect(on.byId('typing')!.level, PrivacyLevel.neutral);

      final off = buildPrivacyReport(_snap(readReceipts: false, typingIndicator: false));
      expect(off.byId('receipts')!.level, PrivacyLevel.good);
      expect(off.byId('typing')!.level, PrivacyLevel.good);
    });

    test('presence detail distinguishes both, one and none', () {
      String detail({required bool online, required bool last}) =>
          buildPrivacyReport(_snap(showOnlineStatus: online, showLastSeen: last))
              .byId('presence')!
              .detail;
      expect(detail(online: true, last: true), 'Çevrimiçi durumun ve son görülmen herkese görünür.');
      expect(detail(online: true, last: false), 'Çevrimiçi durumun görünüyor, son görülmen gizli.');
      expect(detail(online: false, last: true), 'Son görülmen görünüyor, çevrimiçi durumun gizli.');
      expect(detail(online: false, last: false), 'Çevrimiçi durumun ve son görülmen gizli.');
      expect(buildPrivacyReport(_snap(showOnlineStatus: false, showLastSeen: false)).byId('presence')!.level,
          PrivacyLevel.good);
      expect(buildPrivacyReport(_snap(showOnlineStatus: true, showLastSeen: false)).byId('presence')!.level,
          PrivacyLevel.neutral);
    });

    test('the sessions check is skipped when unknown and neutral for extra devices', () {
      expect(buildPrivacyReport(_snap(keepSessions: false)).byId('sessions'), isNull);
      expect(buildPrivacyReport(_snap(activeSessions: 1)).byId('sessions')!.level, PrivacyLevel.good);
      final many = buildPrivacyReport(_snap(activeSessions: 3)).byId('sessions')!;
      expect(many.level, PrivacyLevel.neutral);
      expect(many.detail, contains('3 cihaz'));
    });

    test('score weighs good=1, neutral=0.5, attention=0 and rounds', () {
      // Varsayılan fotoğraf: 10 kontrol, hepsi iyi -> 100
      // Bir tercih (0.5) ve bir dikkat (0): (8 + 0.5) / 10 = 85
      final r = buildPrivacyReport(_snap(readReceipts: true, appLockEnabled: false));
      expect(r.checks.length, 10);
      expect(r.score, 85);
      expect(r.goodCount, 8);
      expect(r.attentionCount, 1);
    });

    test('summary bands follow the score', () {
      expect(buildPrivacyReport(_snap()).summary, 'Gizlilik ayarların iyi görünüyor.');
      expect(
        buildPrivacyReport(_snap(
          appLockEnabled: false,
          autoLockMinutes: 0,
          keyBackupEnabled: false,
          messagePreviewEnabled: true,
          detailedLog: true,
        )).summary,
        'Birkaç ayarı gözden geçirebilirsin.',
      );
    });

    test('an empty report scores zero', () {
      const empty = PrivacyReport([]);
      expect(empty.score, 0);
      expect(empty.summary, 'Gizlilik ayarlarının çoğu açık değil.');
      expect(empty.toString(), 'PrivacyReport(score: 0, checks: 0)');
    });

    test('checks are value objects', () {
      const a = PrivacyCheck(id: 'x', title: 'T', detail: 'D', level: PrivacyLevel.good);
      const b = PrivacyCheck(id: 'x', title: 'T', detail: 'D', level: PrivacyLevel.good);
      const c = PrivacyCheck(id: 'x', title: 'T', detail: 'D', level: PrivacyLevel.attention);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == c, isFalse);
      expect(a.needsAttention, isFalse);
      expect(c.needsAttention, isTrue);
      expect(a.toString(), 'PrivacyCheck(x, good)');
    });
  });

  group('PrivacyReportPage', () {
    testWidgets('renders the score, summary and every check from the loader', (tester) async {
      tester.view.physicalSize = const Size(800, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        home: PrivacyReportPage(
          loadSnapshot: () async => _snap(readReceipts: true, appLockEnabled: false),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Gizlilik raporu'), findsOneWidget);
      expect(find.text('85'), findsOneWidget);
      expect(find.text('Gizlilik ayarların iyi görünüyor.'),
          findsOneWidget, reason: '85 is in the >= 80 band');
      for (final title in ['Uçtan uca şifreleme', 'Uygulama kilidi', 'Anahtar yedeği',
          'Otomatik kilit', 'Bildirim önizlemesi', 'Okundu bilgisi', 'Yazıyor göstergesi',
          'Çevrimiçi durumu ve son görülme', 'Ayrıntılı log', 'Açık oturumlar']) {
        expect(find.text(title), findsOneWidget, reason: title);
      }
      expect(find.textContaining('Ayarlar > Güvenlik > Uygulama kilidi'), findsOneWidget);
      expect(find.text('KONTROLLER (10)'), findsOneWidget);
    });

    testWidgets('shows a retry button when loading fails, then recovers', (tester) async {
      var calls = 0;
      await tester.pumpWidget(MaterialApp(
        home: PrivacyReportPage(
          loadSnapshot: () async {
            calls++;
            if (calls == 1) throw StateError('offline');
            return PrivacySnapshot.lockedDown;
          },
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Rapor hazırlanamadı'), findsOneWidget);

      await tester.tap(find.text('Yeniden dene'));
      await tester.pumpAndSettle();
      expect(find.text('100'), findsOneWidget);
      expect(calls, 2);
    });
  });
}
