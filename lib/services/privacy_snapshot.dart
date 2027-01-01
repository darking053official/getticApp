// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

// ============================================================
// lib/services/privacy_snapshot.dart
// Gizlilik raporu için ayar ve durumları toplar. Her kaynak ayrı try/catch
// ile okunur; okunamayan kaynak rapordan çıkarılır ya da varsayılan kabul edilir.
// ============================================================

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_settings.dart';
import '../core/privacy_report.dart';
import '../models/profile.dart';
import 'app_lock.dart';
import 'e2ee_backup.dart';
import 'supabase_service.dart';

Future<PrivacySnapshot> collectPrivacySnapshot() async {
  final s = AppSettings.instance;

  var backup = false;
  Profile? profile;
  int? sessions;

  try {
    backup = await E2eeBackup.instance.isEnabled();
  } catch (_) {}

  try {
    profile = await SupabaseService().getMyProfile();
  } catch (_) {}

  try {
    final rows = await Supabase.instance.client.rpc('my_sessions');
    if (rows is List) sessions = rows.length;
  } catch (_) {}

  return PrivacySnapshot(
    appLockEnabled: AppLock.instance.enabled,
    autoLockMinutes: s.autoLockMinutes,
    messagePreviewEnabled: s.notifMessagePreview,
    readReceipts: s.showReadReceipts,
    typingIndicator: s.showTypingIndicator,
    showOnlineStatus: profile?.showOnlineStatus ?? true,
    showLastSeen: profile?.showLastSeen ?? true,
    keyBackupEnabled: backup,
    detailedLog: s.detailedLog,
    activeSessions: sessions,
  );
}
