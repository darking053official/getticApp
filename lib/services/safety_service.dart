// ============================================================
// lib/services/safety_service.dart
// (.txt olarak verildi. Projeye eklerken adını safety_service.dart yapın.)
// Engelleme ve şikayet işlemleri. Engel, sunucuda mesaj ve arama tarafında zorunludur.
// ============================================================

import 'package:supabase_flutter/supabase_flutter.dart';

class ReportReason {
  final String code;
  final String label;
  const ReportReason(this.code, this.label);
}

const List<ReportReason> kReportReasons = [
  ReportReason('spam', 'Spam veya istenmeyen mesajlar'),
  ReportReason('harassment', 'Taciz veya zorbalık'),
  ReportReason('inappropriate', 'Uygunsuz içerik'),
  ReportReason('impersonation', 'Kimliğe bürünme'),
  ReportReason('threat', 'Tehdit veya şiddet'),
  ReportReason('other', 'Diğer'),
];

class SafetyService {
  SafetyService._();
  static final SafetyService instance = SafetyService._();

  SupabaseClient get _sb => Supabase.instance.client;

  /// Bu kişiyi ben engelledim mi?
  Future<bool> iBlocked(String userId) async {
    final r = await _sb.rpc('i_blocked', params: {'p_user': userId});
    return r == true;
  }

  /// Engeller. Arkadaşlıksa arkadaşlık da kaldırılır.
  Future<void> block(String userId) => _sb.rpc('block_user', params: {'p_user': userId});

  Future<void> unblock(String userId) => _sb.rpc('unblock_user', params: {'p_user': userId});

  Future<void> report(String userId, String reasonCode, {String? details}) =>
      _sb.rpc('report_user', params: {
        'p_user': userId,
        'p_reason': reasonCode,
        'p_details': details ?? '',
      });
}
