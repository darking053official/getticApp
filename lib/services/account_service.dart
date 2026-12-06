// ============================================================
// lib/services/account_service.dart
// (.txt olarak verildi. Projeye eklerken adını account_service.dart yapın.)
// Hesap silme: sunucuda hesap ve depolama dosyaları silinir, ardından yerel oturum kapanır.
// ============================================================

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AccountService {
  AccountService._();
  static final AccountService instance = AccountService._();

  /// Giriş yapmış kullanıcının hesabını kalıcı olarak siler.
  Future<void> deleteMyAccount() async {
    final client = Supabase.instance.client;
    final res = await client.functions.invoke('delete-account', body: {});
    if (res.status != 200) {
      final err = res.data is Map ? (res.data as Map)['error'] : null;
      throw Exception(err?.toString() ?? 'Hesap silinemedi');
    }
    // Sunucudaki hesap silindi: bu cihazdaki yerel veriler de temizlenir
    await _wipeLocalData();
    try {
      await client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
  }

  /// Cihazdaki şifreleme anahtarları, PIN ve önbellek (şifreli değerler dahil) silinir.
  Future<void> _wipeLocalData() async {
    try {
      await const FlutterSecureStorage().deleteAll();
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    } catch (_) {}
  }
}