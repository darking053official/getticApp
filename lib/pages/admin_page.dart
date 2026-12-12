// ============================================================
// lib/pages/admin_page.dart
// (.txt olarak verildi. Projeye eklerken adını admin_page.dart yapın.)
// Yönetici paneli: iki sekme.
//  - Kullanıcılar: ara, banla, ban kaldır (admin-users fonksiyonu)
//  - Şikayetler: kullanıcıya göre gruplanmış açık şikayetler, ayrıntı, incelendi / reddet, banla
// Yetki sunucuda kontrol edilir (profiles.role = 'admin'). Bu sayfa yalnızca görünüm ve çağrılar.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/design_tokens.dart';
import '../core/theme.dart';
import '../widgets/app_toast.dart';

/// admin-users fonksiyonunu çağırır. Hata varsa exception fırlatır.
Future<dynamic> adminCall(Map<String, dynamic> body) async {
  final res = await Supabase.instance.client.functions.invoke('admin-users', body: body);
  final data = res.data;
  if (data is Map && data['error'] != null) {
    throw Exception(data['error'].toString());
  }
  return data;
}

class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: c.background,
        appBar: AppBar(
          title: const Text('Yönetici paneli'),
          backgroundColor: c.background,
          elevation: 0,
          bottom: TabBar(
            indicatorColor: c.primary,
            labelColor: c.primary,
            unselectedLabelColor: c.textSecondary,
            tabs: const [
              Tab(text: 'Kullanıcılar'),
              Tab(text: 'Şikayetler'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _UsersTab(),
            _ReportsTab(),
          ],
        ),
      ),
    );
  }
}

// ---------- Kullanıcılar sekmesi ----------

class _UsersTab extends StatefulWidget {
  const _UsersTab();

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  final _searchCtl = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = [];
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtl.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(v));
  }

  Future<void> _search(String q) async {
    if (q.trim().length < 2) {
      setState(() => _results = []);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await adminCall({'action': 'search', 'query': q.trim()});
      final list = (data['results'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() => _results = list);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleBan(Map<String, dynamic> u) async {
    final c = context.appColors;
    final banned = u['banned'] == true;
    final name = u['username']?.toString() ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text(banned ? 'Banı kaldır' : 'Kullanıcıyı banla',
            style: TextStyle(color: c.textPrimary)),
        content: Text(
          banned
              ? '$name kullanıcısının banı kaldırılsın mı?'
              : '$name banlansın mı? Kullanıcı giriş yapamaz ve açık oturumları kapanır.',
          style: TextStyle(color: c.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(banned ? 'Kaldır' : 'Banla',
                style: TextStyle(color: banned ? c.primary : c.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await adminCall({
        'action': banned ? 'unban' : 'ban',
        'userId': u['id'],
      });
      if (!mounted) return;
      setState(() => u['banned'] = !banned);
      AppToast.show(context, banned ? 'Ban kaldırıldı' : '$name banlandı');
    } catch (e) {
      if (mounted) AppToast.show(context, 'Hata: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpace.s16),
          child: TextField(
            controller: _searchCtl,
            style: TextStyle(color: c.textPrimary),
            decoration: InputDecoration(
              hintText: 'Kullanıcı adı ara (en az 2 harf)',
              prefixIcon: Icon(Icons.search, color: c.textSecondary),
            ),
            onChanged: _onChanged,
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
            child: Text(_error!, style: TextStyle(color: c.danger)),
          ),
        Expanded(
          child: _loading
              ? Center(child: CircularProgressIndicator(color: c.primary))
              : ListView.builder(
                  itemCount: _results.length,
                  itemBuilder: (_, i) {
                    final u = _results[i];
                    final banned = u['banned'] == true;
                    final isAdmin = u['role'] == 'admin';
                    final name = (u['username'] ?? '?').toString();
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: c.primary,
                        child: Text(
                          name.isNotEmpty ? name[0].toUpperCase() : '?',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      title: Text(name, style: TextStyle(color: c.textPrimary)),
                      subtitle: Text(
                        [
                          if (isAdmin) 'Yönetici',
                          if (banned) 'Banlı',
                        ].join(' · '),
                        style: TextStyle(color: banned ? c.danger : c.textSecondary),
                      ),
                      trailing: isAdmin
                          ? null
                          : TextButton(
                              onPressed: () => _toggleBan(u),
                              child: Text(banned ? 'Ban kaldır' : 'Banla',
                                  style: TextStyle(color: banned ? c.primary : c.danger)),
                            ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ---------- Şikayetler sekmesi ----------

class _ReportsTab extends StatefulWidget {
  const _ReportsTab();

  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<_ReportsTab> {
  List<Map<String, dynamic>> _items = [];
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
      final res = await Supabase.instance.client.rpc('admin_list_reports');
      final list = (res as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (mounted) setState(() => _items = list);
    } catch (e) {
      if (mounted) setState(() => _error = 'Şikayetler yüklenemedi: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _open(Map<String, dynamic> item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surface,
      builder: (_) => _ReportDetailSheet(item: item, onChanged: _load),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: c.primary));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s24),
          child: Text(_error!, style: TextStyle(color: c.danger)),
        ),
      );
    }
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            const SizedBox(height: 120),
            Icon(Icons.verified_user_outlined, size: 48, color: c.textHint),
            const SizedBox(height: AppSpace.s12),
            Center(
              child: Text('Bekleyen şikayet yok.',
                  style: TextStyle(color: c.textSecondary, fontSize: AppFont.f15)),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(AppSpace.s12),
        itemCount: _items.length,
        itemBuilder: (_, i) {
          final it = _items[i];
          final name = (it['username'] ?? 'Bilinmeyen').toString();
          final count = (it['open_count'] as num?)?.toInt() ?? 0;
          final banned = it['banned'] == true;
          final reasons = (it['reasons'] as List? ?? []).map((e) => e.toString()).toList();
          final last = DateTime.tryParse(it['last_at']?.toString() ?? '')?.toLocal();
          return Container(
            margin: const EdgeInsets.only(bottom: AppSpace.s10),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: AppR.r16,
              border: Border.all(color: c.border),
            ),
            child: ListTile(
              onTap: () => _open(it),
              leading: CircleAvatar(
                backgroundColor: count >= 3 ? c.danger : c.primary,
                child: Text('$count',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
              title: Row(
                children: [
                  Flexible(
                    child: Text(name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700)),
                  ),
                  if (banned) ...[
                    const SizedBox(width: AppSpace.s8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s6, vertical: 2),
                      decoration: BoxDecoration(
                        color: c.danger.withOpacity(0.15),
                        borderRadius: AppR.r6,
                      ),
                      child: Text('Banlı',
                          style: TextStyle(color: c.danger, fontSize: AppFont.f11, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ],
              ),
              subtitle: Text(
                '${reasons.map(_reasonLabel).join(', ')}'
                '${last != null ? '\nSon: ${last.day}.${last.month}.${last.year}' : ''}',
                style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12, height: 1.4),
              ),
              isThreeLine: true,
              trailing: Icon(Icons.chevron_right, color: c.textSecondary),
            ),
          );
        },
      ),
    );
  }
}

String _reasonLabel(String code) {
  switch (code) {
    case 'spam':
      return 'Spam';
    case 'harassment':
      return 'Taciz';
    case 'inappropriate':
      return 'Uygunsuz';
    case 'impersonation':
      return 'Sahte hesap';
    case 'threat':
      return 'Tehdit';
    default:
      return 'Diğer';
  }
}

/// Bir kullanıcının açık şikayetlerinin ayrıntısı ve işlemleri
class _ReportDetailSheet extends StatefulWidget {
  final Map<String, dynamic> item;
  final Future<void> Function() onChanged;
  const _ReportDetailSheet({required this.item, required this.onChanged});

  @override
  State<_ReportDetailSheet> createState() => _ReportDetailSheetState();
}

class _ReportDetailSheetState extends State<_ReportDetailSheet> {
  List<Map<String, dynamic>> _details = [];
  bool _loading = true;
  bool _busy = false;

  String get _userId => widget.item['reported_id'].toString();
  String get _name => (widget.item['username'] ?? 'Bilinmeyen').toString();
  bool get _banned => widget.item['banned'] == true;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    try {
      final res = await Supabase.instance.client
          .rpc('admin_list_report_details', params: {'p_user': _userId});
      final list = (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (mounted) setState(() => _details = list);
    } catch (e) {
      if (mounted) AppToast.show(context, 'Ayrıntılar yüklenemedi: $e', isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setStatus(String status, String done) async {
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.rpc('admin_set_report_status',
          params: {'p_user': _userId, 'p_status': status});
      if (!mounted) return;
      AppToast.show(context, done);
      await widget.onChanged();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) AppToast.show(context, 'Hata: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ban() async {
    final c = context.appColors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('$_name banlansın mı?', style: TextStyle(color: c.textPrimary)),
        content: Text(
          'Kullanıcı giriş yapamaz, açık oturumları kapanır. Şikayetler incelendi olarak işaretlenir.',
          style: TextStyle(color: c.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Banla', style: TextStyle(color: c.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await adminCall({'action': 'ban', 'userId': _userId});
      await Supabase.instance.client.rpc('admin_set_report_status',
          params: {'p_user': _userId, 'p_status': 'reviewed'});
      if (!mounted) return;
      AppToast.show(context, '$_name banlandı');
      await widget.onChanged();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) AppToast.show(context, 'Hata: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            AppSpace.s20, AppSpace.s12, AppSpace.s20, MediaQuery.of(context).viewInsets.bottom + AppSpace.s20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_name,
                style: TextStyle(color: c.textPrimary, fontSize: AppFont.f18, fontWeight: FontWeight.w800)),
            const SizedBox(height: AppSpace.s4),
            Text('${_details.length} açık şikayet',
                style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13)),
            const SizedBox(height: AppSpace.s12),
            if (_loading)
              Center(child: CircularProgressIndicator(color: c.primary))
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final d in _details)
                      Container(
                        margin: const EdgeInsets.only(bottom: AppSpace.s8),
                        padding: const EdgeInsets.all(AppSpace.s12),
                        decoration: BoxDecoration(
                          color: c.surfaceVariant,
                          borderRadius: AppR.r12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${_reasonLabel(d['reason'].toString())} · ${d['reporter_name'] ?? 'Bilinmeyen'}',
                              style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600),
                            ),
                            if ((d['details'] ?? '').toString().isNotEmpty) ...[
                              const SizedBox(height: AppSpace.s4),
                              Text(d['details'].toString(),
                                  style: TextStyle(color: c.textSecondary, height: 1.4)),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: AppSpace.s12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => _setStatus('dismissed', 'Şikayetler reddedildi'),
                    child: const Text('Reddet'),
                  ),
                ),
                const SizedBox(width: AppSpace.s8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => _setStatus('reviewed', 'Şikayetler incelendi'),
                    child: const Text('İncelendi'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: _banned ? c.primary : c.danger),
                onPressed: _busy || _banned ? null : _ban,
                child: Text(_banned ? 'Zaten banlı' : 'Banla'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}