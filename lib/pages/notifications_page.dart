// ============================================================
// lib/pages/notifications_page.dart
// (.txt olarak verildi. Projeye eklerken adını notifications_page.dart yapın.)
// Bildirimler: beğeni ve yorum. Tek tek ya da tümünü okundu işaretleme.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/data_providers.dart';
import '../core/design_tokens.dart';
import '../core/theme.dart';

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  String _when(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> _markAll(WidgetRef ref) async {
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (me == null) return;
    try {
      await Supabase.instance.client
          .from('notifications')
          .update({'is_read': true})
          .eq('user_id', me)
          .eq('is_read', false);
      ref.invalidate(notificationsProvider);
    } catch (_) {}
  }

  Future<void> _markOne(WidgetRef ref, String id) async {
    try {
      await Supabase.instance.client.from('notifications').update({'is_read': true}).eq('id', id);
      ref.invalidate(notificationsProvider);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.appColors;
    ref.watch(notificationsRealtimeProvider); // canlı bildirim
    final list = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadNotificationsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.s16, AppSpace.s16, AppSpace.s8, AppSpace.s8),
          child: Row(
            children: [
              Expanded(
                child: Text('Bildirimler',
                    style: TextStyle(color: c.textPrimary, fontSize: AppFont.f20, fontWeight: FontWeight.w800)),
              ),
              if (unread > 0)
                TextButton(
                  onPressed: () => _markAll(ref),
                  child: Text('Tümünü okundu say',
                      style: TextStyle(color: c.primary, fontWeight: FontWeight.w700)),
                ),
            ],
          ),
        ),
        Divider(color: c.border, height: 1),
        Expanded(
          child: list.when(
            loading: () => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            error: (e, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s16),
                child: Text('Bildirimler yüklenemedi:\n$e',
                    textAlign: TextAlign.center, style: TextStyle(color: c.danger, fontSize: AppFont.f12)),
              ),
            ),
            data: (items) {
              if (items.isEmpty) {
                return Center(child: Text('Henüz bildirim yok', style: TextStyle(color: c.textSecondary)));
              }
              return ListView.separated(
                itemCount: items.length,
                separatorBuilder: (_, __) => Divider(color: c.border.withOpacity(0.5), height: 1),
                itemBuilder: (_, i) {
                  final n = items[i];
                  final actor = (n['actor'] is Map) ? Map<String, dynamic>.from(n['actor'] as Map) : <String, dynamic>{};
                  final name = (actor['username'] ?? 'Biri').toString();
                  final avatar = actor['avatar_url'] as String?;
                  final hasAvatar = avatar != null && avatar.isNotEmpty;
                  final isRead = n['is_read'] == true;
                  final text = n['kind'] == 'like'
                      ? '$name gönderini beğendi'
                      : n['kind'] == 'comment'
                          ? '$name gönderine yorum yaptı'
                          : n['kind'] == 'post_shared'
                              ? '$name seninle bir gönderi paylaştı'
                              : '$name bir etkileşimde bulundu';
                  return ListTile(
                    tileColor: isRead ? null : c.primary.withOpacity(0.08),
                    leading: CircleAvatar(
                      radius: 20,
                      backgroundColor: c.surfaceVariant,
                      backgroundImage: hasAvatar ? NetworkImage(avatar) : null,
                      child: hasAvatar
                          ? null
                          : Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                              style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700)),
                    ),
                    title: Text(text, style: TextStyle(color: c.textPrimary, fontWeight: isRead ? FontWeight.w400 : FontWeight.w700)),
                    subtitle: Text(_when(n['created_at']?.toString()),
                        style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11)),
                    trailing: isRead ? null : Container(
                      width: 8, height: 8,
                      decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
                    ),
                    onTap: isRead ? null : () => _markOne(ref, n['id'].toString()),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}