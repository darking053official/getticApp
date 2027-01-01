// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

// ============================================================
// lib/core/privacy_report.dart
// Gizlilik raporu: kullanıcının güvenlik ve gizlilik ayarlarını tek bakışta
// özetler, her öğe için iyi / tercih / dikkat düzeyi verir ve bir puan hesaplar.
// Saf Dart; ekran ve testler buradan okur. Ayarları toplayan kısım
// services/privacy_snapshot.dart içindedir.
// ============================================================

/// Bir kontrolün sonucu.
enum PrivacyLevel {
  /// Koruma açık.
  good,

  /// Kullanıcının tercihi; paylaşım var ama bilinçli bir seçim.
  neutral,

  /// Kapatılması önerilen bir paylaşım ya da eksik bir koruma.
  attention,
}

class PrivacyCheck {
  final String id;
  final String title;
  final String detail;
  final PrivacyLevel level;

  /// İlgili ayarın ayarlar ekranındaki yolu (öneri için).
  final String? settingsPath;

  const PrivacyCheck({
    required this.id,
    required this.title,
    required this.detail,
    required this.level,
    this.settingsPath,
  });

  bool get isGood => level == PrivacyLevel.good;
  bool get needsAttention => level == PrivacyLevel.attention;

  @override
  bool operator ==(Object other) =>
      other is PrivacyCheck &&
      other.id == id &&
      other.title == title &&
      other.detail == detail &&
      other.level == level &&
      other.settingsPath == settingsPath;

  @override
  int get hashCode => Object.hash(id, title, detail, level, settingsPath);

  @override
  String toString() => 'PrivacyCheck($id, ${level.name})';
}

/// Raporu hesaplamak için gereken ayar ve durumların anlık fotoğrafı.
class PrivacySnapshot {
  final bool appLockEnabled;

  /// Uygulama arka planda kaç dakika kalınca kasa kilitlenir; 0 = kapalı.
  final int autoLockMinutes;
  final bool messagePreviewEnabled;
  final bool readReceipts;
  final bool typingIndicator;
  final bool showOnlineStatus;
  final bool showLastSeen;

  /// E2EE anahtar yedeği (yedek parolası) belirlenmiş mi.
  final bool keyBackupEnabled;
  final bool detailedLog;

  /// Hesaba bağlı açık oturum sayısı; bilinmiyorsa null (kontrol atlanır).
  final int? activeSessions;

  const PrivacySnapshot({
    required this.appLockEnabled,
    required this.autoLockMinutes,
    required this.messagePreviewEnabled,
    required this.readReceipts,
    required this.typingIndicator,
    required this.showOnlineStatus,
    required this.showLastSeen,
    required this.keyBackupEnabled,
    required this.detailedLog,
    this.activeSessions,
  });

  /// Her şeyin korumalı olduğu örnek fotoğraf (testler için).
  static const PrivacySnapshot lockedDown = PrivacySnapshot(
    appLockEnabled: true,
    autoLockMinutes: 2,
    messagePreviewEnabled: false,
    readReceipts: false,
    typingIndicator: false,
    showOnlineStatus: false,
    showLastSeen: false,
    keyBackupEnabled: true,
    detailedLog: false,
    activeSessions: 1,
  );
}

class PrivacyReport {
  final List<PrivacyCheck> checks;

  const PrivacyReport(this.checks);

  int get goodCount => checks.where((c) => c.isGood).length;
  int get attentionCount => checks.where((c) => c.needsAttention).length;

  /// 0-100 arası puan: iyi 1, tercih 0.5, dikkat 0 puan.
  int get score {
    if (checks.isEmpty) return 0;
    var points = 0.0;
    for (final c in checks) {
      points += switch (c.level) {
        PrivacyLevel.good => 1,
        PrivacyLevel.neutral => 0.5,
        PrivacyLevel.attention => 0,
      };
    }
    return (points / checks.length * 100).round();
  }

  String get summary {
    final s = score;
    if (s >= 80) return 'Gizlilik ayarların iyi görünüyor.';
    if (s >= 50) return 'Birkaç ayarı gözden geçirebilirsin.';
    return 'Gizlilik ayarlarının çoğu açık değil.';
  }

  PrivacyCheck? byId(String id) {
    for (final c in checks) {
      if (c.id == id) return c;
    }
    return null;
  }

  @override
  String toString() => 'PrivacyReport(score: $score, checks: ${checks.length})';
}

PrivacyLevel _lvl(bool ok) => ok ? PrivacyLevel.good : PrivacyLevel.attention;

/// Fotoğraftan rapor üretir. Kontrollerin sırası ekranda görünen sıradır.
PrivacyReport buildPrivacyReport(PrivacySnapshot s) {
  final presenceShared = s.showOnlineStatus || s.showLastSeen;
  final sessions = s.activeSessions;
  return PrivacyReport([
    const PrivacyCheck(
      id: 'e2ee',
      title: 'Uçtan uca şifreleme',
      detail: 'Mesajların cihazında şifrelenir; sunucu içeriği göremez.',
      level: PrivacyLevel.good,
    ),
    PrivacyCheck(
      id: 'backup',
      title: 'Anahtar yedeği',
      detail: s.keyBackupEnabled
          ? 'Yedek parolan belirlenmiş; yeni cihazda eski mesajları okuyabilirsin.'
          : 'Yedek yoksa yeni cihazda eski mesajlarını okuyamazsın.',
      level: _lvl(s.keyBackupEnabled),
      settingsPath: 'Ayarlar > Güvenlik > Anahtar yedeği',
    ),
    PrivacyCheck(
      id: 'applock',
      title: 'Uygulama kilidi',
      detail: s.appLockEnabled ? 'PIN açık.' : 'Uygulama PIN olmadan açılıyor.',
      level: _lvl(s.appLockEnabled),
      settingsPath: 'Ayarlar > Güvenlik > Uygulama kilidi',
    ),
    PrivacyCheck(
      id: 'autolock',
      title: 'Otomatik kilit',
      detail: s.autoLockMinutes > 0
          ? 'Uygulama ${s.autoLockMinutes} dakika arka planda kalınca kilitlenir.'
          : 'Uygulama arka planda kaldığında kasa kilitlenmez.',
      level: _lvl(s.autoLockMinutes > 0),
      settingsPath: 'Ayarlar > Güvenlik > Otomatik kilit',
    ),
    PrivacyCheck(
      id: 'preview',
      title: 'Bildirim önizlemesi',
      detail: s.messagePreviewEnabled
          ? 'Kilit ekranındaki bildirimde gönderen görünebilir.'
          : 'Bildirimlerde içerik gösterilmiyor.',
      level: _lvl(!s.messagePreviewEnabled),
      settingsPath: 'Ayarlar > Bildirimler > Mesaj önizlemesi',
    ),
    PrivacyCheck(
      id: 'receipts',
      title: 'Okundu bilgisi',
      detail: s.readReceipts
          ? 'Karşı taraf mesajlarını ne zaman okuduğunu görür.'
          : 'Karşı taraf mesajlarının okunduğunu görmüyor.',
      level: s.readReceipts ? PrivacyLevel.neutral : PrivacyLevel.good,
      settingsPath: 'Ayarlar > Gizlilik > Okundu bilgisi',
    ),
    PrivacyCheck(
      id: 'typing',
      title: 'Yazıyor göstergesi',
      detail: s.typingIndicator
          ? 'Yazarken karşı tarafa gösterilir.'
          : 'Yazarken kimseye gösterilmiyor.',
      level: s.typingIndicator ? PrivacyLevel.neutral : PrivacyLevel.good,
      settingsPath: 'Ayarlar > Gizlilik > Yazıyor göstergesi',
    ),
    PrivacyCheck(
      id: 'presence',
      title: 'Çevrimiçi durumu ve son görülme',
      detail: presenceShared
          ? (s.showOnlineStatus && s.showLastSeen
              ? 'Çevrimiçi durumun ve son görülmen herkese görünür.'
              : s.showOnlineStatus
                  ? 'Çevrimiçi durumun görünüyor, son görülmen gizli.'
                  : 'Son görülmen görünüyor, çevrimiçi durumun gizli.')
          : 'Çevrimiçi durumun ve son görülmen gizli.',
      level: presenceShared ? PrivacyLevel.neutral : PrivacyLevel.good,
      settingsPath: 'Ayarlar > Gizlilik',
    ),
    PrivacyCheck(
      id: 'log',
      title: 'Ayrıntılı log',
      detail: s.detailedLog
          ? 'Görüşme ve bildirim olayları bu cihazda kaydediliyor.'
          : 'Olay günlüğü kapalı.',
      level: _lvl(!s.detailedLog),
      settingsPath: 'Ayarlar > Tanılama > Ayrıntılı log',
    ),
    if (sessions != null)
      PrivacyCheck(
        id: 'sessions',
        title: 'Açık oturumlar',
        detail: sessions <= 1
            ? 'Yalnızca bu cihaz bağlı.'
            : '$sessions cihaz bağlı; tanımadıklarını kapat.',
        level: sessions <= 1 ? PrivacyLevel.good : PrivacyLevel.neutral,
        settingsPath: 'Ayarlar > Gizlilik > Açık oturumlar',
      ),
  ]);
}
