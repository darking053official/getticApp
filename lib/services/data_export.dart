// ============================================================
// lib/services/data_export.dart
// (.txt olarak verildi. Projeye eklerken adını data_export.dart yapın.)
// Hesap verisi dışa aktarma (KVKK/GDPR talebi): profil, arkadaşlar, engellenenler,
// oturumlar, gönderiler, kaydedilenler. Uçtan uca şifreli mesajlar sunucuda yalnızca
// şifreli tutulduğu için dışa aktarılmaz (cihaz anahtarı olmadan okunamazlar).
// ============================================================

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'friend_service.dart';

class DataExport {
  DataExport._();

  static Future<File> export() async {
    final sb = Supabase.instance.client;
    final me = sb.auth.currentUser?.id;
    if (me == null) throw Exception('Giriş yapmalısınız');

    final profile = await sb.from('profiles').select().eq('id', me).maybeSingle();
    final friends = await FriendService.instance.friends();
    final blocked = await sb.rpc('my_blocked_users');
    final sessions = await sb.rpc('my_sessions');
    final posts = await sb
        .from('posts')
        .select('id, caption, audio_title, visibility, created_at, edited_at')
        .eq('author_id', me)
        .order('created_at', ascending: false);
    final saved = await sb.from('post_saves').select('post_id, created_at').eq('user_id', me);

    final data = {
      'dışa_aktarma_zamanı': DateTime.now().toUtc().toIso8601String(),
      'not':
          'Uçtan uca şifreli mesajlar bu dosyada yer almaz. Sunucuda yalnızca şifreli hâlleri bulunur.',
      'profil': profile,
      'arkadaşlar': friends.map((f) => {'kullanıcı_adı': f['username'], 'short_id': f['short_id']}).toList(),
      'engellenenler': blocked,
      'oturumlar': sessions,
      'gönderiler': posts,
      'kaydedilen_gönderiler': saved,
    };

    final dir = await getApplicationDocumentsDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final file = File('${dir.path}/gettic_verilerim_$stamp.json');
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
    return file;
  }
}