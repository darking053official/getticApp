// ============================================================
// lib/pages/profile_preview_page.dart
// (.txt olarak verildi. Projeye eklerken adını profile_preview_page.dart yapın.)
// Başka bir kullanıcının profili: arkadaş ekle, mesaj gönder, engelle, şikayet et.
// Engelleme sunucuda zorunludur: engelli kişiye mesaj ve arama daveti gönderilemez.
// ============================================================

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme.dart';
import '../models/profile.dart';
import '../core/design_tokens.dart';
import '../services/safety_service.dart';
import '../services/supabase_service.dart';
import '../widgets/app_toast.dart';
import '../widgets/friend_card.dart';
import 'chat_room_page.dart';

class ProfilePreviewPage extends StatefulWidget {
  final Profile profile;
  final VoidCallback? onMessageTap;

  const ProfilePreviewPage({super.key, required this.profile, this.onMessageTap});

  @override
  State<ProfilePreviewPage> createState() => _ProfilePreviewPageState();
}

class _ProfilePreviewPageState extends State<ProfilePreviewPage> {
  bool _blocked = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadBlocked();
  }

  Future<void> _loadBlocked() async {
    try {
      final b = await SafetyService.instance.iBlocked(widget.profile.id);
      if (mounted) setState(() => _blocked = b);
    } catch (_) {}
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    AppToast.show(context, msg, isError: error);
  }

  /// Sohbeti açar (yoksa oluşturur). Dışarıdan geri çağrı verilmişse onu kullanır.
  Future<void> _openChat() async {
    final cb = widget.onMessageTap;
    if (cb != null) {
      cb();
      return;
    }
    setState(() => _busy = true);
    try {
      final convId = await SupabaseService().createConversation(widget.profile.id);
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatRoomPage(
          conversationId: convId,
          otherUser: widget.profile,
        ),
      ));
    } catch (e) {
      _snack('Sohbet açılamadı: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Color _modeColor() {
    switch (widget.profile.mode) {
      case 'idle':
        return Colors.amber;
      case 'dnd':
        return Colors.redAccent;
      default:
        return Colors.green;
    }
  }

  Future<void> _toggleBlock() async {
    final c = context.appColors;
    final name = widget.profile.username;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text(_blocked ? 'Engeli kaldır' : '$name engellensin mi?',
            style: TextStyle(color: c.textPrimary)),
        content: Text(
          _blocked
              ? 'Bu kişiyle yeniden mesajlaşabilir ve arama yapabilirsiniz.'
              : 'Engellenen kişi size mesaj gönderemez ve sizi arayamaz. Arkadaşlık varsa kaldırılır.',
          style: TextStyle(color: c.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_blocked ? 'Kaldır' : 'Engelle',
                style: TextStyle(color: _blocked ? c.primary : c.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      if (_blocked) {
        await SafetyService.instance.unblock(widget.profile.id);
        _snack('Engel kaldırıldı');
      } else {
        await SafetyService.instance.block(widget.profile.id);
        _snack('Kullanıcı engellendi');
      }
      if (mounted) setState(() => _blocked = !_blocked);
    } catch (e) {
      _snack('Hata: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _report() async {
    final c = context.appColors;
    String? selected;
    final details = TextEditingController();
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Şikayet nedeni', style: TextStyle(color: c.textPrimary, fontSize: AppFont.f18, fontWeight: FontWeight.w700)),
                const SizedBox(height: AppSpace.s12),
                ...kReportReasons.map((r) => RadioListTile<String>(
                      contentPadding: EdgeInsets.zero,
                      value: r.code,
                      groupValue: selected,
                      activeColor: c.primary,
                      title: Text(r.label, style: TextStyle(color: c.textPrimary)),
                      onChanged: (v) => setS(() => selected = v),
                    )),
                const SizedBox(height: AppSpace.s8),
                TextField(
                  controller: details,
                  maxLength: 500,
                  maxLines: 3,
                  style: TextStyle(color: c.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Ek açıklama (isteğe bağlı)',
                  ),
                ),
                const SizedBox(height: AppSpace.s12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: selected == null
                        ? null
                        : () async {
                            try {
                              await SafetyService.instance.report(
                                widget.profile.id,
                                selected!,
                                details: details.text.trim(),
                              );
                              if (ctx.mounted) Navigator.pop(ctx, true);
                            } catch (e) {
                              if (ctx.mounted) Navigator.pop(ctx, false);
                              _snack('Şikayet gönderilemedi: $e', error: true);
                            }
                          },
                    child: const Text('Şikayet et'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    details.dispose();
    if (sent == true) _snack('Şikayetiniz alındı. İnceleyeceğiz.');
  }

  void _showFullImage(String url) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: CachedNetworkImage(imageUrl: url, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 40,
              right: AppSpace.s20,
              child: IconButton(
                icon: const Icon(AppIcons.x, color: Colors.white, size: 30),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final p = widget.profile;
    final hasAvatar = p.avatarUrl != null && p.avatarUrl!.isNotEmpty;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: c.textPrimary),
      ),
      extendBodyBehindAppBar: true,
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              height: 250,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [c.primary.withOpacity(0.4), c.background],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: Center(
                child: GestureDetector(
                  onTap: hasAvatar ? () => _showFullImage(p.avatarUrl!) : null,
                  child: CircleAvatar(
                    radius: 65,
                    backgroundColor: c.surface,
                    backgroundImage: hasAvatar ? CachedNetworkImageProvider(p.avatarUrl!) : null,
                    child: hasAvatar
                        ? null
                        : Text(p.initial,
                            style: const TextStyle(fontSize: 45, color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s20),
              child: Column(
                children: [
                  Text(p.username,
                      style: TextStyle(color: c.textPrimary, fontSize: 26, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center),
                  if (p.shortId != null) ...[
                    const SizedBox(height: AppSpace.s4),
                    Text('<@${p.shortId}>', style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13)),
                  ],
                  if (p.fullName != null && p.fullName!.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.s6),
                    Text(p.fullName!,
                        style: TextStyle(color: c.textSecondary, fontSize: AppFont.f16), textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: AppSpace.s14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16, vertical: AppSpace.s8),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: _modeColor(), shape: BoxShape.circle),
                        ),
                        const SizedBox(width: AppSpace.s8),
                        Text(p.modeLabel, style: TextStyle(color: c.textPrimary, fontSize: AppFont.f14, fontWeight: FontWeight.w500)),
                      ],
                    ),
                  ),
                  if (_blocked) ...[
                    const SizedBox(height: AppSpace.s14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpace.s12),
                      decoration: BoxDecoration(
                        color: c.danger.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text('Bu kişiyi engellediniz. Mesaj gönderemez ve arama yapamazsınız.',
                          style: TextStyle(color: c.danger, fontSize: AppFont.f13)),
                    ),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: (_blocked || _busy) ? null : _openChat,
                      icon: const Icon(AppIcons.messageCircle),
                      label: const Text('Mesaj gönder'),
                    ),
                  ),
                  const SizedBox(height: AppSpace.s16),
                  FriendCard(userId: p.id, shortId: p.shortId, isMe: false),
                  const SizedBox(height: AppSpace.s16),
                  Container(
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      children: [
                        ListTile(
                          enabled: !_busy,
                          leading: Icon(AppIcons.ban, color: _blocked ? c.primary : Colors.orange),
                          title: Text(_blocked ? 'Engeli kaldır' : 'Kullanıcıyı engelle',
                              style: TextStyle(color: c.textPrimary)),
                          subtitle: Text(
                            _blocked ? 'Mesajlaşma ve arama yeniden açılır' : 'Mesaj gönderemez, sizi arayamaz',
                            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12),
                          ),
                          onTap: _toggleBlock,
                        ),
                        Divider(color: c.border, height: 1, indent: 56),
                        ListTile(
                          leading: Icon(Icons.report_gmailerrorred, color: c.danger),
                          title: Text('Kullanıcıyı şikayet et', style: TextStyle(color: c.textPrimary)),
                          subtitle: Text('Neden seçin, inceleyeceğiz',
                              style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                          onTap: _report,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}