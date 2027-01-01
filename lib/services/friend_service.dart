// ============================================================
// lib/services/friend_service.dart
// (.txt olarak verildi. Projeye eklerken adını friend_service.dart yapın.)
// Arkadaşlık işlemleri: istek gönder (kısa numara ile), kabul/reddet, arkadaş listesi,
// gelen istekler, ortak gruplar, ilişki durumu. Tüm işlemler sunucu fonksiyonlarıdır.
// ============================================================

import 'package:supabase_flutter/supabase_flutter.dart';

class FriendService {
  FriendService._();
  static final FriendService instance = FriendService._();

  SupabaseClient get _sb => Supabase.instance.client;

  /// Dönüş: requested | accepted | already_friends | already_requested | self | not_found
  Future<String> requestByShortId(int shortId) async {
    final r = await _sb.rpc('request_friend_by_short_id', params: {'p_short': shortId});
    return r.toString();
  }

  Future<void> respond(String requestId, bool accept) =>
      _sb.rpc('respond_friend_request', params: {'p_id': requestId, 'p_accept': accept});

  Future<void> remove(String userId) => _sb.rpc('remove_friend', params: {'p_user': userId});

  Future<List<Map<String, dynamic>>> friends() async => _list(await _sb.rpc('my_friends'));

  Future<List<Map<String, dynamic>>> suggested({int limit = 10}) async =>
      _list(await _sb.rpc('suggested_friends', params: {'p_limit': limit}));

  Future<List<Map<String, dynamic>>> incoming() async =>
      _list(await _sb.rpc('incoming_friend_requests'));

  Future<List<Map<String, dynamic>>> commonGroups(String userId) async =>
      _list(await _sb.rpc('common_groups', params: {'p_user': userId}));

  /// none | pending_out | pending_in | friends
  Future<String> status(String userId) async =>
      (await _sb.rpc('friend_status', params: {'p_user': userId})).toString();

  List<Map<String, dynamic>> _list(dynamic r) =>
      (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
}
