// ============================================================
// lib/services/qr_login_service.dart
// (.txt olarak verildi. Projeye eklerken adını qr_login_service.dart yapın.)
// QR ile giriş: PC giriş isteği oluşturur, telefon onaylar, PC onaylanınca oturum açar.
// Sunucu fonksiyonları: qr-login-create, qr-login-approve, qr-login-poll.
// ============================================================

import 'package:supabase_flutter/supabase_flutter.dart';

class QrLoginTicket {
  final String id;
  final String nonce;
  final DateTime expiresAt;
  const QrLoginTicket(this.id, this.nonce, this.expiresAt);

  /// QR içeriği: telefondaki Gettic bu adresi okur
  String get uri => 'gettic://qr-login?id=$id&nonce=$nonce';
}

class QrPollResult {
  final String status; // pending | approved | expired | used
  final String? tokenHash;
  final String? email;
  const QrPollResult(this.status, {this.tokenHash, this.email});
}

class QrLoginService {
  QrLoginService._();
  static final QrLoginService instance = QrLoginService._();

  SupabaseClient get _sb => Supabase.instance.client;

  /// PC: yeni giriş isteği (QR'da gösterilecek)
  Future<QrLoginTicket> createTicket() async {
    final res = await _sb.functions.invoke('qr-login-create', body: {});
    final m = res.data as Map;
    return QrLoginTicket(
      m['id'] as String,
      m['nonce'] as String,
      DateTime.parse(m['expires_at'] as String),
    );
  }

  /// Telefon: QR'daki isteği onaylar (telefonda oturum açık olmalı)
  Future<void> approve(String id, String nonce) async {
    final res = await _sb.functions.invoke('qr-login-approve', body: {'id': id, 'nonce': nonce});
    if (res.status != 200) {
      final err = res.data is Map ? (res.data as Map)['error'] : null;
      throw Exception(err?.toString() ?? 'Giriş onaylanamadı');
    }
  }

  /// PC: onay geldi mi diye sorar
  Future<QrPollResult> poll(String id, String nonce) async {
    final res = await _sb.functions.invoke('qr-login-poll', body: {'id': id, 'nonce': nonce});
    final m = res.data as Map;
    final status = (m['status'] ?? 'pending').toString();
    return QrPollResult(
      status,
      tokenHash: m['token_hash'] as String?,
      email: m['email'] as String?,
    );
  }

  /// PC: onaylanan token ile oturum açar
  Future<void> completeLogin(String tokenHash) async {
    await _sb.auth.verifyOTP(type: OtpType.magiclink, tokenHash: tokenHash);
  }
}