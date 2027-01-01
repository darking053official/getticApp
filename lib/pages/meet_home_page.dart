// ============================================================
// lib/pages/meet_home_page.dart
// (.txt olarak verildi. Projeye eklerken adını meet_home_page.dart yapın.)
//
// Gettic Meet ana ekranı:
//  - Arama kutusu (son aramalarda isme göre süz)
//  - Son aramalar: gelen/giden, cevaplanan/cevapsız, tekrar ara
// ============================================================

import '../widgets/app_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/data_providers.dart';

import '../core/theme.dart';
import '../services/meet_service.dart';
import '../services/supabase_service.dart';
import '../core/design_tokens.dart';

const String _kMeetLogo = 'assets/getticmeet_logo.png';

class MeetHomePage extends ConsumerStatefulWidget {
  const MeetHomePage({super.key});

  @override
  ConsumerState<MeetHomePage> createState() => _MeetHomePageState();
}

class _MeetHomePageState extends ConsumerState<MeetHomePage> {
  final SupabaseService _service = SupabaseService();
  SupabaseClient get _sb => Supabase.instance.client;

  bool _loading = true;
  String _query = '';
  String? _error;
  List<Map<String, dynamic>> _history = [];
  final Map<String, String> _names = {};

  String? get _me => _sb.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final me = _me;
    if (me == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Son aramalar
      // Son aramalar veri sağlayıcıdan yenilenir
      final history = await ref.refresh(callHistoryProvider.future);

      // Geçmişte olup kişiler listesinde olmayan karşı tarafların adlarını getir
      final unknown = <String>{};
      for (final r in history) {
        final other = r['from_id'] == me ? r['to_id'] : r['from_id'];
        final id = other.toString();
        if (!_names.containsKey(id)) unknown.add(id);
      }
      if (unknown.isNotEmpty) {
        final profiles = await _sb
            .from('profiles')
            .select('id,username')
            .inFilter('id', unknown.toList());
        for (final p in profiles) {
          _names[p['id'].toString()] = (p['username'] ?? '').toString();
        }
      }

      if (!mounted) return;
      setState(() {
        _history = history;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Yüklenemedi. Bağlantını kontrol et.';
        _loading = false;
      });
    }
  }

  String _nameOf(String id) => _names[id] ?? 'Bilinmeyen';

  String _otherIdOf(Map<String, dynamic> h) =>
      (h['from_id'] == _me ? h['to_id'] : h['from_id']).toString();

  bool _matches(String name) =>
      _query.isEmpty || name.toLowerCase().contains(_query.toLowerCase());


  List<Map<String, dynamic>> get _filteredHistory =>
      _history.where((h) => _matches(_nameOf(_otherIdOf(h)))).toList();

  Future<void> _call(String toId, {required bool video}) async {
    try {
      await MeetService.instance.startCall(
        toId: toId,
        toName: _nameOf(toId),
        video: video,
      );
    } catch (_) {
      if (!mounted) return;
      final c = context.appColors;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Arama başlatılamadı'),
        backgroundColor: c.danger,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset(_kMeetLogo, width: 28, height: 28,
                errorBuilder: (_, __, ___) => Icon(AppIcons.video, color: c.primary)),
            const SizedBox(width: AppSpace.s10),
            const Text('Gettic Meet'),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: c.primary,
        child: _loading
            ? Center(child: AppLoader())
            : _error != null
                ? ListView(children: [
                    const SizedBox(height: 120),
                    Center(child: Text(_error!, style: TextStyle(color: c.textSecondary))),
                    const SizedBox(height: AppSpace.s12),
                    Center(child: ElevatedButton(onPressed: _load, child: const Text('Tekrar dene'))),
                  ])
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      TextField(
                        onChanged: (v) => setState(() => _query = v.trim()),
                        decoration: const InputDecoration(
                          hintText: 'Kişi veya arama ara',
                          prefixIcon: Icon(AppIcons.search),
                        ),
                      ),
                      const SizedBox(height: AppSpace.s16),
                      _sectionTitle('Son aramalar', c),
                      if (_history.isEmpty)
                        _empty('Henüz arama yok.', c)
                      else if (_filteredHistory.isEmpty)
                        _empty('Eşleşen arama yok.', c)
                      else
                        for (final h in _filteredHistory) _historyTile(h, c),
                    ],
                  ),
      ),
    );
  }

  Widget _sectionTitle(String t, AppColors c) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        child: Text(
          t.toUpperCase(),
          style: TextStyle(
            color: c.textSecondary,
            fontSize: AppFont.f11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
      );

  Widget _empty(String t, AppColors c) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
        child: Text(t, style: TextStyle(color: c.textSecondary)),
      );


  Widget _historyTile(Map<String, dynamic> h, AppColors c) {
    final me = _me;
    final outgoing = h['from_id'] == me;
    final otherId = (outgoing ? h['to_id'] : h['from_id']).toString();
    final video = h['kind'] == 'video';
    final status = (h['status'] ?? '').toString();

    String statusText;
    Color statusColor;
    switch (status) {
      case 'accepted':
      case 'ended':
        statusText = 'Görüşme yapıldı';
        statusColor = c.online;
        break;
      case 'declined':
        statusText = 'Reddedildi';
        statusColor = c.danger;
        break;
      default: // ringing, cancelled
        statusText = outgoing ? 'Cevapsız' : 'Cevapsız arama';
        statusColor = c.danger;
    }

    final when = DateTime.tryParse(h['created_at'].toString())?.toLocal();
    final whenText = when == null ? '' : DateFormat('d MMM HH:mm', 'tr_TR').format(when);

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.s8),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: ListTile(
        leading: Icon(
          outgoing ? AppIcons.phoneOutgoing : AppIcons.phoneIncoming,
          color: statusColor,
        ),
        title: Text(_nameOf(otherId),
            style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
        subtitle: Text(
          '${video ? 'Görüntülü' : 'Sesli'} · $statusText · $whenText',
          style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12),
        ),
        trailing: IconButton(
          tooltip: 'Tekrar ara',
          icon: Icon(video ? AppIcons.video : AppIcons.phone, color: c.primary),
          onPressed: () => _call(otherId, video: video),
        ),
      ),
    );
  }
}