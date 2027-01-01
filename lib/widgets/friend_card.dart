// ============================================================
// lib/widgets/friend_card.dart
// (.txt olarak verildi. Projeye eklerken adını friend_card.dart yapın.)
// Profil sayfasına eklenir: arkadaşlık düğmesi + ortak gruplar listesi.
// Kullanım: FriendCard(userId: profile.id, shortId: profile.shortId, ...)
// ============================================================

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme.dart';
import '../pages/chat_room_page.dart';
import '../models/profile.dart';
import '../services/friend_service.dart';
import '../core/design_tokens.dart';

class FriendCard extends StatefulWidget {
  final String userId;
  final int? shortId;
  final bool isMe;
  final VoidCallback? onOpenFriends;

  const FriendCard({
    super.key,
    required this.userId,
    required this.shortId,
    this.isMe = false,
    this.onOpenFriends,
  });

  @override
  State<FriendCard> createState() => _FriendCardState();
}

class _FriendCardState extends State<FriendCard> {
  String _status = 'none';
  List<Map<String, dynamic>> _groups = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (!widget.isMe) _load();
  }

  Future<void> _load() async {
    try {
      final st = await FriendService.instance.status(widget.userId);
      final gr = await FriendService.instance.commonGroups(widget.userId);
      if (!mounted) return;
      setState(() {
        _status = st;
        _groups = gr;
      });
    } catch (_) {}
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    final c = context.appColors;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? c.danger : c.primary,
    ));
  }

  Future<void> _add() async {
    if (widget.shortId == null) return;
    setState(() => _busy = true);
    try {
      final r = await FriendService.instance.requestByShortId(widget.shortId!);
      final msg = switch (r) {
        'requested' => 'Arkadaşlık isteği gönderildi',
        'accepted' => 'İstek karşılıklıydı, arkadaş oldunuz',
        'already_friends' => 'Zaten arkadaşsınız',
        'already_requested' => 'İstek zaten gönderildi',
        _ => 'İşlem tamamlanamadı',
      };
      _snack(msg);
      await _load();
    } catch (e) {
      _snack('Hata: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Arkadaşlıktan çıkar'),
        content: const Text('Bu kişi arkadaş listenizden çıkarılacak.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Çıkar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await FriendService.instance.remove(widget.userId);
      _snack('Arkadaşlıktan çıkarıldı');
      await _load();
    } catch (e) {
      _snack('Hata: $e', error: true);
    }
  }

  void _openGroup(Map<String, dynamic> g) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatRoomPage(
          conversationId: g['id'].toString(),
          otherUser: Profile(id: '', username: (g['name'] ?? 'Grup').toString()),
          isGroup: true,
          groupName: g['name'] as String?,
        ),
      ),
    );
  }

  Widget _friendButton(AppColors c) {
    switch (_status) {
      case 'friends':
        return OutlinedButton.icon(
          onPressed: _busy ? null : _remove,
          icon: Icon(AppIcons.userCheck, color: c.online),
          label: Text('Arkadaşsınız', style: TextStyle(color: c.textPrimary)),
        );
      case 'pending_out':
        return OutlinedButton.icon(
          onPressed: null,
          icon: Icon(AppIcons.clock, color: c.textSecondary),
          label: Text('İstek gönderildi', style: TextStyle(color: c.textSecondary)),
        );
      case 'pending_in':
        return ElevatedButton.icon(
          onPressed: widget.onOpenFriends,
          icon: const Icon(AppIcons.inbox),
          label: const Text('Gelen isteği yanıtla'),
        );
      default:
        return ElevatedButton.icon(
          onPressed: (_busy || widget.shortId == null) ? null : _add,
          icon: const Icon(AppIcons.userPlus),
          label: const Text('Arkadaş ekle'),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isMe) return const SizedBox.shrink();
    final c = context.appColors;
    return Container(
      padding: const EdgeInsets.all(AppSpace.s16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _friendButton(c),
          const SizedBox(height: AppSpace.s16),
          Text('ORTAK GRUPLAR',
              style: TextStyle(
                  color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
          const SizedBox(height: AppSpace.s8),
          if (_groups.isEmpty)
            Text('Ortak grubunuz yok', style: TextStyle(color: c.textSecondary, fontSize: AppFont.f14))
          else
            ..._groups.map((g) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: c.primary,
                    child: const Icon(AppIcons.users, color: Colors.white, size: 20),
                  ),
                  title: Text((g['name'] ?? 'Grup').toString(),
                      style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
                  subtitle: Text('${g['member_count'] ?? 0} üye',
                      style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13)),
                  trailing: Icon(AppIcons.chevronRight, color: c.textSecondary),
                  onTap: () => _openGroup(g),
                )),
        ],
      ),
    );
  }
}