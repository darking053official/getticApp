// ============================================================
// lib/services/session_alerts.dart
// (.txt olarak verildi. Projeye eklerken adını session_alerts.dart yapın.)
// Yeni oturum uyarısı: daha önce görülmemiş bir oturum (bu cihaz dışında) görünürse
// bildirim gösterir. İlk kurulumda mevcut oturumlar sessizce kaydedilir.
// Sunucuya tetikleyici gerekmez; oturum listesi (my_sessions) istemcide kontrol edilir.
// ============================================================

import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'notification_service.dart';

class SessionAlerts {
  SessionAlerts._();

  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/known_sessions.txt');
  }

  /// Oturum listesini kontrol eder. Yeni (bu cihaz dışında) oturum varsa bildirir.
  static Future<void> check(List<Map<String, dynamic>> sessions) async {
    final ids = sessions.map((s) => s['id'].toString()).toSet();
    final f = await _file();

    // İlk kurulum: mevcut oturumları kaydet, bildirim gösterme
    if (!await f.exists()) {
      await f.writeAsString(ids.join('\n'));
      return;
    }

    final known = (await f.readAsString())
        .split('\n')
        .where((e) => e.isNotEmpty)
        .toSet();
    final fresh = sessions.where((s) =>
        !known.contains(s['id'].toString()) && s['is_current'] != true);

    // Bir sonraki kontrol için şimdiki listeyi kaydet (kapatılan oturumlar da düşer)
    await f.writeAsString(ids.join('\n'));

    if (fresh.isEmpty) return;
    await NotificationService().showMessage(
      key: 'session-alert',
      title: 'Gettic',
      body: 'Hesabınıza yeni bir cihazdan giriş yapıldı. '
          'Tanımıyorsanız Ayarlar > Oturumlar bölümünden kapatın.',
    );
  }
}