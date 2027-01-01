// ============================================================
// lib/services/presence_service.dart
// (.txt olarak verildi. Projeye eklerken adını presence_service.dart yapın.)
// Uygulama açıkken (ön plandayken) 30 sn'de bir "aktif" bilgisi gönderir.
// Sunucu, aktif cihazı olan kullanıcıya aynı anda bildirim göndermez.
// ============================================================

import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

class PresenceService {
  PresenceService._();
  static final PresenceService instance = PresenceService._();

  Timer? _timer;

  String get _platform {
    if (Platform.isAndroid) return 'android';
    if (Platform.isWindows) return 'windows';
    if (Platform.isLinux) return 'linux';
    return 'other';
  }

  /// Uygulama ön plana gelince çağrılır
  void start() {
    _touch();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _touch());
  }

  /// Uygulama arka plana gidince çağrılır
  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _touch() async {
    try {
      if (Supabase.instance.client.auth.currentUser == null) return;
      await Supabase.instance.client.rpc(
        'touch_presence',
        params: {'p_platform': _platform},
      );
    } catch (_) {
      // Ağ yoksa sessizce geç, bir sonraki turda tekrar dene
    }
  }
}