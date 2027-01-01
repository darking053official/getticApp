// ============================================================
// lib/pages/friends_page.dart
// (.txt olarak verildi. Projeye eklerken adını friends_page.dart yapın.)
// Arkadaşlar: arkadaş listesi, gelen istekler, kısa numara veya kullanıcı adıyla ekleme.
// ============================================================

import '../widgets/app_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme.dart';
import '../services/friend_service.dart';
import '../core/data_providers.dart';
import '../services/safety_service.dart';
import '../services/supabase_service.dart';
import '../models/profile.dart';
import '../core/design_tokens.dart';

class FriendsPage extends ConsumerStatefulWidget {
  final int initialTab;
  const FriendsPage({super.key, this.initialTab = 0});

  @override
  ConsumerState<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends ConsumerState<FriendsPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this, initialIndex: widget.initialTab);
  final _service = SupabaseService();
  final _shortCtl = TextEditingController();
  final _searchCtl = TextEditingController();

  List<Map<String, dynamic>> _friends = [];
  List<Map<String, dynamic>> _incoming = [];
  List<Profile> _results = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    // Arkadaşlık tablosu canlı dinlenir (data_providers.dart)
    ref.read(friendsRealtimeProvider);
    _loadAll();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _shortCtl.dispose();
    _searchCtl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      // Veri sağlayıcılardan (data_providers.dart) yenilenir
      final friends = await ref.refresh(myFriendsProvider.future);
      final incoming = await ref.refresh(incomingRequestsProvider.future);
      if (!mounted) return;
      setState(() {
        _friends = friends;
        _incoming = incoming;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _snack('Yüklenemedi: $e', error: true);
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    final c = context.appColors;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? c.danger : c.primary,
    ));
  }

  Future<void> _respond(String id, bool accept) async {
    try {
      await FriendService.instance.respond(id, accept);
      _snack(accept ? 'Arkadaş oldunuz' : 'İstek reddedildi');
      _loadAll();
    } catch (e) {
      _snack('Hata: $e', error: true);
    }
  }

  Future<void> _addByShort() async {
    final n = int.tryParse(_shortCtl.text.trim());
    if (n == null) {
      _snack('Geçerli bir numara girin', error: true);
      return;
    }
    await _sendRequest(n);
  }

  Future<void> _sendRequest(int shortId) async {
    try {
      final r = await FriendService.instance.requestByShortId(shortId);
      final msg = switch (r) {
        'requested' => 'İstek gönderildi',
        'accepted' => 'İstek karşılıklıydı, arkadaş oldunuz',
        'already_friends' => 'Zaten arkadaşsınız',
        'already_requested' => 'İstek zaten gönderildi',
        'self' => 'Kendinize istek gönderemezsiniz',
        'not_found' => 'Bu numarada kullanıcı yok',
        _ => 'İşlem tamamlanamadı',
      };
      _snack(msg, error: r == 'not_found' || r == 'self');
      _loadAll();
    } catch (e) {
      _snack('Hata: $e', error: true);
    }
  }

  Future<void> _search() async {
    final q = _searchCtl.text.trim();
    if (q.length < 2) return;
    try {
      final res = await _service.searchUsers(q);
      if (mounted) setState(() => _results = res);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: const Text('Arkadaşlar'),
        backgroundColor: c.background,
        elevation: 0,
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: c.primary,
          labelColor: c.primary,
          unselectedLabelColor: c.textSecondary,
          tabs: [
            const Tab(text: 'Arkadaşlar'),
            Tab(text: 'İstekler (${_incoming.length})'),
            const Tab(text: 'Ekle'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: AppLoader())
          : TabBarView(
              controller: _tabs,
              children: [
                _friendsTab(c),
                _incomingTab(c),
                _addTab(c),
              ],
            ),
    );
  }

  /// Arkadaş listesine profil kimliği ve avatar bilgisini ekler (short_id ile)
  Future<List<Map<String, dynamic>>> _withProfiles(List<Map<String, dynamic>> list) async {
    final sb = Supabase.instance.client;
    final out = <Map<String, dynamic>>[];
    for (final item in list) {
      final m = Map<String, dynamic>.from(item);
      final sid = item['short_id'];
      if (sid != null) {
        try {
          final row = await sb
              .from('profiles')
              .select('id, avatar_url')
              .eq('short_id', sid)
              .maybeSingle();
          if (row != null) {
            m['id'] = row['id'];
            m['avatar_url'] = row['avatar_url'];
          }
        } catch (_) {}
      }
      out.add(m);
    }
    return out;
  }

  Future<void> _block(String id, String name) async {
    final ok = await _confirm('$name engellensin mi?', 'Engellenen kişi size mesaj gönderemez ve sizi göremez.', 'Engelle');
    if (!ok) return;
    try {
      await SafetyService.instance.block(id);
      _toast('$name engellendi');
      await _loadAll();
    } catch (e) {
      _toast('Engellenemedi: $e');
    }
  }

  Future<void> _unfriend(String id, String name) async {
    final ok = await _confirm('Arkadaşlıktan çıkarılsın mı?', '$name arkadaş listenizden çıkarılacak.', 'Çıkar');
    if (!ok) return;
    try {
      await FriendService.instance.remove(id);
      _toast('$name arkadaşlıktan çıkarıldı');
      await _loadAll();
    } catch (e) {
      _toast('Hata: $e');
    }
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return res == true;
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Widget _friendsTab(AppColors c) {
    if (_friends.isEmpty) {
      return Center(
        child: Text('Henüz arkadaşınız yok. "Ekle" sekmesinden kısa numara ile istek gönderin.',
            textAlign: TextAlign.center, style: TextStyle(color: c.textSecondary)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(AppSpace.s12),
      itemCount: _friends.length,
      itemBuilder: (_, i) {
        final f = _friends[i];
        final name = (f['username'] ?? '').toString();
        final url = f['avatar_url'] as String?;
        final hasPhoto = url != null && url.isNotEmpty;
        final id = f['id']?.toString();
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s4),
          leading: CircleAvatar(
            radius: 22,
            backgroundColor: c.surfaceVariant,
            backgroundImage: hasPhoto ? NetworkImage(url) : null,
            child: hasPhoto
                ? null
                : Text(
                    name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
                    style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
                  ),
          ),
          title: Text(name, style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
          subtitle: Text('<@${f['short_id']}>', style: TextStyle(color: c.textSecondary)),
          trailing: id == null
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Engelle',
                      icon: Icon(AppIcons.ban, color: c.danger),
                      onPressed: () => _block(id, name),
                    ),
                    IconButton(
                      tooltip: 'Arkadaşlıktan çıkar',
                      icon: Icon(AppIcons.userMinus, color: c.textSecondary),
                      onPressed: () => _unfriend(id, name),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget _incomingTab(AppColors c) {
    if (_incoming.isEmpty) {
      return Center(child: Text('Bekleyen istek yok', style: TextStyle(color: c.textSecondary)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(AppSpace.s12),
      itemCount: _incoming.length,
      itemBuilder: (_, i) {
        final r = _incoming[i];
        return Container(
          margin: const EdgeInsets.only(bottom: AppSpace.s10),
          padding: const EdgeInsets.all(AppSpace.s14),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text((r['username'] ?? '').toString(),
                    style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
              ),
              TextButton(
                onPressed: () => _respond(r['request_id'].toString(), false),
                child: Text('Reddet', style: TextStyle(color: c.danger)),
              ),
              ElevatedButton(
                onPressed: () => _respond(r['request_id'].toString(), true),
                child: const Text('Kabul et'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _addTab(AppColors c) {
    return ListView(
      padding: const EdgeInsets.all(AppSpace.s16),
      children: [
        Text('KISA NUMARA İLE', style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700)),
        const SizedBox(height: AppSpace.s8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _shortCtl,
                keyboardType: TextInputType.number,
                style: TextStyle(color: c.textPrimary),
                decoration: const InputDecoration(hintText: 'Örn: 12'),
              ),
            ),
            const SizedBox(width: AppSpace.s10),
            ElevatedButton(onPressed: _addByShort, child: const Text('İstek gönder')),
          ],
        ),
        const SizedBox(height: AppSpace.s24),
        Text('KULLANICI ADI İLE', style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700)),
        const SizedBox(height: AppSpace.s8),
        TextField(
          controller: _searchCtl,
          style: TextStyle(color: c.textPrimary),
          decoration: const InputDecoration(hintText: 'Kullanıcı adı (en az 2 harf)'),
          onChanged: (_) => _search(),
        ),
        const SizedBox(height: AppSpace.s8),
        ..._results.map((p) => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(p.username, style: TextStyle(color: c.textPrimary)),
              subtitle: Text(p.shortId != null ? '<@${p.shortId}>' : '', style: TextStyle(color: c.textSecondary)),
              trailing: TextButton(
                onPressed: p.shortId == null ? null : () => _sendRequest(p.shortId!),
                child: const Text('İstek gönder'),
              ),
            )),
      ],
    );
  }
}