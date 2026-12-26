// ============================================================
// lib/pages/sessions_page.dart
// (.txt olarak verildi. Projeye eklerken adını sessions_page.dart yapın.)
// Açık oturumlar: hangi cihazlarda giriş yapıldığını gösterir, uzaktan çıkış yaptırır.
// Sunucu: my_sessions() ve revoke_my_session(p_session) RPC'leri.
// ============================================================

import '../widgets/app_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/data_providers.dart';

import '../core/theme.dart';
import '../core/design_tokens.dart';

class SessionsPage extends ConsumerStatefulWidget {
  const SessionsPage({super.key});

  @override
  ConsumerState<SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends ConsumerState<SessionsPage> {
  List<Map<String, dynamic>> _sessions = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Oturum listesi veri sağlayıcıdan yenilenir
      final rows = await ref.refresh(mySessionsProvider.future);
      if (!mounted) return;
      setState(() {
        _sessions = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Oturumlar yüklenemedi: $e';
        _loading = false;
      });
    }
  }

  /// Kullanıcı agent metninden cihaz adını çıkarır.
  String _deviceName(String? ua) {
    final s = (ua ?? '').toLowerCase();
    if (s.contains('android')) return 'Android';
    if (s.contains('windows')) return 'Windows';
    if (s.contains('linux')) return 'Linux';
    if (s.contains('iphone') || s.contains('ios')) return 'iPhone';
    if (s.contains('macintosh') || s.contains('mac os')) return 'macOS';
    return 'Bilinmeyen cihaz';
  }

  IconData _deviceIcon(String? ua) {
    final s = (ua ?? '').toLowerCase();
    if (s.contains('android') || s.contains('iphone') || s.contains('ios')) {
      return AppIcons.smartphone;
    }
    return AppIcons.monitor;
  }

  Future<bool> _confirm(String text) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Emin misiniz?'),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Çıkış yap')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _revoke(String id) async {
    if (!await _confirm('Bu cihazdaki oturum kapatılacak.')) return;
    try {
      await Supabase.instance.client.rpc('revoke_my_session', params: {'p_session': id});
      _snack('Oturum kapatıldı');
      _load();
    } catch (e) {
      _snack('Hata: $e', error: true);
    }
  }

  Future<void> _revokeOthers() async {
    final others = _sessions.where((s) => s['is_current'] != true).toList();
    if (others.isEmpty) {
      _snack('Kapatılacak başka oturum yok');
      return;
    }
    if (!await _confirm('${others.length} oturum kapatılacak. Bu cihaz açık kalacak.')) return;
    for (final s in others) {
      try {
        await Supabase.instance.client.rpc('revoke_my_session', params: {'p_session': s['id']});
      } catch (_) {}
    }
    _snack('Diğer oturumlar kapatıldı');
    _load();
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    final c = context.appColors;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? c.danger : c.primary,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final fmt = DateFormat('d MMM yyyy HH:mm', 'tr_TR');
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: const Text('Açık oturumlar'),
        backgroundColor: c.background,
        elevation: 0,
        actions: [
          IconButton(onPressed: _load, icon: const Icon(AppIcons.refreshCw)),
        ],
      ),
      body: _loading
          ? Center(child: AppLoader())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(AppSpace.s24), child: Text(_error!, style: TextStyle(color: c.danger))))
              : ListView(
                  padding: const EdgeInsets.all(AppSpace.s16),
                  children: [
                    Text(
                      'Hesabınızın açık olduğu cihazlar. Tanımadığınız bir oturum görürseniz kapatın ve hesap parolanızı değiştirin.',
                      style: TextStyle(color: c.textSecondary, height: 1.4),
                    ),
                    const SizedBox(height: AppSpace.s16),
                    ..._sessions.map((s) {
                      final current = s['is_current'] == true;
                      final ua = s['user_agent'] as String?;
                      final updated = DateTime.tryParse('${s['updated_at']}')?.toLocal();
                      return Container(
                        margin: const EdgeInsets.only(bottom: AppSpace.s12),
                        padding: const EdgeInsets.all(AppSpace.s16),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: current ? c.primary : c.border),
                        ),
                        child: Row(
                          children: [
                            Icon(_deviceIcon(ua), color: c.primary, size: 28),
                            const SizedBox(width: AppSpace.s14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Text(_deviceName(ua),
                                        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700)),
                                    if (current) ...[
                                      const SizedBox(width: AppSpace.s8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s8, vertical: AppSpace.s2),
                                        decoration: BoxDecoration(
                                          color: c.primary.withOpacity(0.15),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text('Bu cihaz',
                                            style: TextStyle(color: c.primary, fontSize: AppFont.f11, fontWeight: FontWeight.w700)),
                                      ),
                                    ],
                                  ]),
                                  const SizedBox(height: AppSpace.s4),
                                  Text(
                                    updated == null ? 'Son etkinlik bilinmiyor' : 'Son etkinlik: ${fmt.format(updated)}',
                                    style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13),
                                  ),
                                ],
                              ),
                            ),
                            if (!current)
                              TextButton(
                                onPressed: () => _revoke(s['id'].toString()),
                                child: Text('Çıkış', style: TextStyle(color: c.danger)),
                              ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: AppSpace.s8),
                    OutlinedButton.icon(
                      onPressed: _revokeOthers,
                      icon: Icon(AppIcons.logOut, color: c.danger),
                      label: Text('Diğer tüm oturumları kapat', style: TextStyle(color: c.danger)),
                    ),
                  ],
                ),
    );
  }
}