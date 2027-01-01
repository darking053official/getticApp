// ============================================================
// lib/pages/blocked_users_page.dart
// (.txt olarak verildi. Projeye eklerken adını blocked_users_page.dart yapın.)
// Engellenen kullanıcılar: listele, engeli kaldır.
// ============================================================

import '../widgets/app_loader.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/data_providers.dart';

import '../core/theme.dart';
import '../services/safety_service.dart';
import '../core/design_tokens.dart';

class BlockedUsersPage extends ConsumerStatefulWidget {
  const BlockedUsersPage({super.key});

  @override
  ConsumerState<BlockedUsersPage> createState() => _BlockedUsersPageState();
}

class _BlockedUsersPageState extends ConsumerState<BlockedUsersPage> {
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
      // Liste veri sağlayıcıdan yenilenir
      final list = await ref.refresh(blockedUsersProvider.future);
      if (mounted) setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() {
        _error = 'Liste yüklenemedi: $e';
        _loading = false;
      });
    }
  }

  Future<void> _unblock(Map<String, dynamic> u) async {
    try {
      await SafetyService.instance.unblock(u['id'].toString());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${u['username']} engeli kaldırıldı')),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Hata: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: const Text('Engellenenler'),
        backgroundColor: c.background,
        elevation: 0,
      ),
      body: _loading
          ? Center(child: AppLoader())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.s24),
                    child: Text(_error!, style: TextStyle(color: c.danger)),
                  ),
                )
              : _items.isEmpty
                  ? Center(
                      child: Text('Engellediğiniz kimse yok.',
                          style: TextStyle(color: c.textSecondary)),
                    )
                  : Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: ListView.builder(
                          padding: const EdgeInsets.all(AppSpace.s12),
                          itemCount: _items.length,
                          itemBuilder: (_, i) {
                            final u = _items[i];
                            final url = u['avatar_url'] as String?;
                            final name = (u['username'] ?? '').toString();
                            return Container(
                              margin: const EdgeInsets.only(bottom: AppSpace.s10),
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: c.border),
                              ),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: c.primary,
                                  backgroundImage:
                                      url != null ? CachedNetworkImageProvider(url) : null,
                                  child: url == null
                                      ? Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                                          style: const TextStyle(color: Colors.white))
                                      : null,
                                ),
                                title: Text(name,
                                    style: TextStyle(
                                        color: c.textPrimary, fontWeight: FontWeight.w600)),
                                subtitle: Text(
                                  u['short_id'] != null ? '<@${u['short_id']}>' : '',
                                  style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12),
                                ),
                                trailing: TextButton(
                                  onPressed: () => _unblock(u),
                                  child: Text('Engeli kaldır',
                                      style: TextStyle(color: c.primary)),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
    );
  }
}