// ============================================================
// lib/pages/profile_page.dart
// (.txt olarak verildi. Projeye eklerken adını profile_page.dart yapın.)
// Kendi profilimiz: avatar, kullanıcı adı, durum metni, hakkımda, gizlilik ve bildirim ayarları.
// ============================================================

import '../widgets/app_loader.dart';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_settings.dart';
import '../core/theme.dart';
import '../models/profile.dart';
import '../services/media_picker.dart';
import '../services/supabase_service.dart';
import '../widgets/app_toast.dart';
import '../core/data_providers.dart';

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});
  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _service = SupabaseService();
  final _usernameController = TextEditingController();
  final _statusController = TextEditingController();
  final _bioController = TextEditingController();

  Profile? _profile;
  File? _localAvatar;
  bool _isLoading = true;
  bool _isUploadingAvatar = false;
  bool _isSaving = false;

  // Gizlilik ve bildirim
  bool _showOnline = true;
  bool _showLastSeen = true;
  bool _muteAll = false;

  // İstatistikler
  int _totalMessages = 0;
  int _totalConversations = 0;

  String? get _uid => _service.currentUser?.id ?? Supabase.instance.client.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _statusController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  // ---------- Veri yükleme ----------

  Future<void> _load() async {
    try {
      // Profil veri sağlayıcıdan (data_providers.dart) yenilenir
      final p = await ref.refresh(myProfileProvider.future);
      final muted = await _loadMuteAll();
      if (!mounted) return;
      setState(() {
        _profile = p;
        _usernameController.text = p?.username ?? '';
        // Durum metni: status_text alanı (status alanı çevrimiçi durumunu tutar)
        _statusController.text = p?.statusText ?? '';
        _bioController.text = p?.fullName ?? '';
        _showOnline = p?.showOnlineStatus ?? true;
        _showLastSeen = p?.showLastSeen ?? true;
        _muteAll = muted;
        _isLoading = false;
      });
      _loadStats();
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        _snack('Profil yüklenemedi: $e', isError: true);
      }
    }
  }

  Future<bool> _loadMuteAll() async {
    try {
      final uid = _uid;
      if (uid == null) return false;
      final row = await Supabase.instance.client
          .from('profiles')
          .select('notifications_muted')
          .eq('id', uid)
          .maybeSingle();
      return row?['notifications_muted'] == true;
    } catch (_) {
      return false;
    }
  }

  /// İstatistikler: sohbet sayısı ve gönderilen mesaj sayısı (sunucudan, tüm mesajları çekmeden)
  Future<void> _loadStats() async {
    try {
      final uid = _uid;
      if (uid == null) return;
      final client = Supabase.instance.client;
      final convs = await client
          .from('conversation_members')
          .select('conversation_id')
          .eq('user_id', uid);
      final msgs = await client
          .from('messages')
          .select('id')
          .eq('sender_id', uid)
          .eq('is_deleted', false);
      if (mounted) {
        setState(() {
          _totalConversations = (convs as List).length;
          _totalMessages = (msgs as List).length;
        });
      }
    } catch (_) {
      // İstatistik olmadan da sayfa çalışır
    }
  }

  // ---------- Profil fotoğrafı ----------

  Future<void> _pickAvatar() async {
    final c = context.appColors;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: c.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Text('Profil fotoğrafı',
                style: TextStyle(color: c.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            ListTile(
              leading: Icon(AppIcons.images, color: c.primary),
              title: Text('Galeriden seç', style: TextStyle(color: c.textPrimary)),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: Icon(AppIcons.camera, color: c.primary),
              title: Text('Kamera ile çek', style: TextStyle(color: c.textPrimary)),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            if (_profile?.avatarUrl != null)
              ListTile(
                leading: Icon(AppIcons.trash2, color: c.danger),
                title: Text('Fotoğrafı kaldır', style: TextStyle(color: c.danger)),
                onTap: () {
                  Navigator.pop(ctx);
                  _removeAvatar();
                },
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      final picked = await MediaPicker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (picked == null) return;
      final uid = _uid;
      if (uid == null) return;

      setState(() {
        _localAvatar = picked;
        _isUploadingAvatar = true;
      });

      final url = await _uploadAvatar(picked, uid);
      await _service.updateProfile(uid, {'avatar_url': url});
      await _load();
      _snack('Profil fotoğrafı güncellendi');
    } catch (e) {
      _snack('Fotoğraf yüklenemedi: ${e.toString().replaceFirst('Exception: ', '')}', isError: true);
    } finally {
      if (mounted) setState(() => _isUploadingAvatar = false);
    }
  }

  /// Fotoğrafı 'avatars' deposuna yükler, herkese açık adresini döndürür.
  /// Adres değiştiği için tarayıcı önbelleğini aşmak adına zaman damgası eklenir.
  Future<String> _uploadAvatar(File file, String uid) async {
    final lower = file.path.toLowerCase();
    final ext = lower.endsWith('.png') ? 'png' : 'jpg';
    final contentType = ext == 'png' ? 'image/png' : 'image/jpeg';
    final path = '$uid/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final storage = Supabase.instance.client.storage.from('avatars');
    await storage.upload(
      path,
      file,
      fileOptions: FileOptions(contentType: contentType, upsert: true),
    );
    final base = storage.getPublicUrl(path);
    return '$base?v=${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<void> _removeAvatar() async {
    final ok = await _confirm(
      title: 'Fotoğrafı kaldır',
      content: 'Profil fotoğrafın kaldırılsın mı?',
      confirm: 'Kaldır',
      isDanger: true,
    );
    if (ok != true) return;
    try {
      final uid = _uid;
      if (uid == null) return;
      await _service.updateProfile(uid, {'avatar_url': null});
      if (mounted) setState(() => _localAvatar = null);
      await _load();
      _snack('Fotoğraf kaldırıldı');
    } catch (e) {
      _snack('Hata: $e', isError: true);
    }
  }

  void _showFullAvatar() {
    final url = _profile?.avatarUrl;
    if (url == null) return;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.contain,
                  placeholder: (_, __) => Center(
                    child: CircularProgressIndicator(color: context.appColors.primary),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 40,
              right: 20,
              child: IconButton(
                tooltip: 'Kapat',
                icon: const Icon(AppIcons.x, color: Colors.white, size: 30),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Kaydetme ----------

  Future<void> _saveProfile() async {
    final username = _usernameController.text.trim();
    if (username.length < 3) {
      _snack('Kullanıcı adı en az 3 karakter olmalı', isError: true);
      return;
    }
    if (!RegExp(r'^[a-zA-Z0-9_.]+$').hasMatch(username)) {
      _snack('Kullanıcı adında yalnızca harf, rakam, _ ve . kullanılabilir', isError: true);
      return;
    }
    final uid = _uid;
    if (uid == null) {
      _snack('Oturum bulunamadı, lütfen tekrar giriş yapın', isError: true);
      return;
    }
    setState(() => _isSaving = true);
    try {
      await _service.updateProfile(uid, {
        'username': username,
        'status_text': _statusController.text.trim(),
        'full_name': _bioController.text.trim(),
        'show_online_status': _showOnline,
        'show_last_seen': _showLastSeen,
      });
      await _load();
      _snack('Profil güncellendi');
    } on PostgrestException catch (e) {
      // Kullanıcı adı başkası tarafından alınmışsa
      final taken = e.code == '23505';
      _snack(taken ? 'Bu kullanıcı adı zaten alınmış' : 'Kaydedilemedi: ${e.message}', isError: true);
    } catch (e) {
      _snack('Kaydedilemedi: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _setMuteAll(bool v) async {
    final previous = _muteAll;
    setState(() => _muteAll = v);
    try {
      final uid = _uid;
      if (uid == null) return;
      await Supabase.instance.client
          .from('profiles')
          .update({'notifications_muted': v}).eq('id', uid);
    } catch (e) {
      if (mounted) setState(() => _muteAll = previous);
      _snack('Kaydedilemedi: $e', isError: true);
    }
  }

  Future<void> _shareProfile() async {
    final username = _profile?.username ?? '';
    final shortId = _profile?.shortId;
    final idLine = shortId != null ? '\nKısa kimlik: <@$shortId>' : '';
    await Clipboard.setData(ClipboardData(
      text: 'Gettic\'te beni bul: @$username$idLine\nhttps://gettic.com.tr',
    ));
    _snack('Profil bilgisi kopyalandı');
  }

  // ---------- Yardımcılar ----------

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    AppToast.show(context, msg, isError: isError);
  }

  Future<bool?> _confirm({
    required String title,
    required String content,
    required String confirm,
    bool isDanger = false,
  }) {
    final c = context.appColors;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text(title, style: TextStyle(color: c.textPrimary)),
        content: Text(content, style: TextStyle(color: c.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('İptal', style: TextStyle(color: c.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirm, style: TextStyle(color: isDanger ? c.danger : c.primary)),
          ),
        ],
      ),
    );
  }

  String _memberSince() {
    final createdAt = _profile?.createdAt ?? _authCreatedAt();
    if (createdAt == null) return 'Bilinmiyor';
    return DateFormat('d MMMM yyyy', 'tr_TR').format(createdAt.toLocal());
  }

  int _memberDays() {
    final createdAt = _profile?.createdAt ?? _authCreatedAt();
    if (createdAt == null) return 0;
    return DateTime.now().difference(createdAt).inDays;
  }

  DateTime? _authCreatedAt() {
    try {
      final raw = _service.currentUser?.createdAt;
      return raw == null ? null : DateTime.tryParse(raw);
    } catch (_) {
      return null;
    }
  }

  // ---------- Arayüz ----------

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    if (_isLoading) {
      return Scaffold(
        backgroundColor: c.background,
        body: Center(child: AppLoader()),
      );
    }

    return Scaffold(
      backgroundColor: c.background,
      body: CustomScrollView(
        slivers: [
          _buildHeader(c),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_profile?.fullName != null && _profile!.fullName!.isNotEmpty) ...[
                    _bioCard(c),
                    const SizedBox(height: 16),
                  ],
                  _statsCard(c),
                  const SizedBox(height: 24),

                  _sectionHeader('Kişisel bilgiler', c),
                  _card(c, [
                    _textField(c,
                        controller: _usernameController,
                        icon: AppIcons.atSign,
                        label: 'Kullanıcı adı',
                        hint: 'kullanici_adi'),
                    _divider(c),
                    _textField(c,
                        controller: _statusController,
                        icon: AppIcons.smile,
                        label: 'Durum',
                        hint: 'Örn: Kod yazıyorum...'),
                    _divider(c),
                    _textField(c,
                        controller: _bioController,
                        icon: AppIcons.info,
                        label: 'Hakkımda',
                        hint: 'Kendinden bahset...',
                        maxLines: 3),
                  ]),
                  const SizedBox(height: 24),

                  _sectionHeader('Gizlilik ve bildirimler', c),
                  _card(c, [
                    _switchTile(c,
                        icon: AppIcons.eye,
                        title: 'Çevrimiçi durumumu göster',
                        subtitle: 'Kapalıyken çevrimiçi görünmezsin',
                        value: _showOnline,
                        onChanged: (v) => setState(() => _showOnline = v)),
                    _divider(c),
                    _switchTile(c,
                        icon: AppIcons.clock,
                        title: 'Son görülmemi göster',
                        subtitle: 'Son görülme zamanın gizlenir',
                        value: _showLastSeen,
                        onChanged: (v) => setState(() => _showLastSeen = v)),
                    _divider(c),
                    _switchTile(c,
                        icon: AppIcons.checkCheck,
                        title: 'Okundu bilgisi',
                        subtitle: 'Kapalıyken mesajlar okundu işaretlenmez',
                        value: AppSettings.instance.showReadReceipts,
                        onChanged: (v) async {
                          await AppSettings.instance
                              .update(() => AppSettings.instance.showReadReceipts = v);
                          if (mounted) setState(() {});
                        }),
                    _divider(c),
                    _switchTile(c,
                        icon: AppIcons.bellOff,
                        title: 'Tüm bildirimleri sessize al',
                        subtitle: 'Açıkken sana bildirim gelmez',
                        value: _muteAll,
                        onChanged: _setMuteAll),
                  ]),
                  const SizedBox(height: 24),

                  _sectionHeader('Hesap', c),
                  _card(c, [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Icon(AppIcons.calendar, color: c.textSecondary, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Hesap oluşturma',
                                    style: TextStyle(color: c.textSecondary, fontSize: 12)),
                                const SizedBox(height: 2),
                                Text(_memberSince(),
                                    style: TextStyle(
                                        color: c.textPrimary,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ]),
                  const SizedBox(height: 28),

                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _saveProfile,
                      child: _isSaving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Text('Değişiklikleri kaydet',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(AppColors c) {
    final name = _profile?.username ?? '';
    final statusText = _profile?.statusText;
    return SliverAppBar(
      expandedHeight: 300,
      pinned: true,
      stretch: true,
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        tooltip: 'Geri',
        icon: Icon(AppIcons.arrowLeft, color: c.textPrimary),
        onPressed: () => Navigator.maybePop(context),
      ),
      actions: [
        IconButton(
          tooltip: 'Profili paylaş',
          icon: Icon(AppIcons.share2, color: c.textPrimary),
          onPressed: _shareProfile,
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [c.primary.withOpacity(0.35), c.background],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 28),
                GestureDetector(
                  onTap: _showFullAvatar,
                  child: Stack(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [c.primary, c.primary.withOpacity(0.4)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: c.primary.withOpacity(0.35),
                              blurRadius: 24,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: CircleAvatar(
                          radius: 56,
                          backgroundColor: c.surface,
                          backgroundImage: _localAvatar != null
                              ? FileImage(_localAvatar!) as ImageProvider
                              : (_profile?.avatarUrl != null
                                  ? CachedNetworkImageProvider(_profile!.avatarUrl!)
                                  : null),
                          child: (_localAvatar == null && _profile?.avatarUrl == null)
                              ? Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                                  style: const TextStyle(
                                    fontSize: 44,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                )
                              : null,
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: _isUploadingAvatar ? null : _pickAvatar,
                          child: Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: c.primary,
                              shape: BoxShape.circle,
                              border: Border.all(color: c.background, width: 3),
                            ),
                            child: _isUploadingAvatar
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const Icon(AppIcons.camera, size: 20, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  name,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text('@$name', style: TextStyle(color: c.textSecondary, fontSize: 14)),
                if (_profile?.shortId != null) ...[
                  const SizedBox(height: 2),
                  Text('<@${_profile!.shortId}>',
                      style: TextStyle(color: c.textHint, fontSize: 12)),
                ],
                if (_profile?.activityText != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: c.surface.withOpacity(0.8),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(AppIcons.gauge, size: 14, color: c.primary),
                        const SizedBox(width: 6),
                        Text(_profile!.activityText!, style: TextStyle(color: c.textPrimary, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
                if (statusText != null && statusText.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: c.surface.withOpacity(0.8),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: c.border),
                    ),
                    child: Text(statusText, style: TextStyle(color: c.textPrimary, fontSize: 13)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bioCard(AppColors c) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('HAKKIMDA',
              style: TextStyle(
                  color: c.primary, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
          const SizedBox(height: 8),
          Text(_profile!.fullName!, style: TextStyle(color: c.textPrimary, fontSize: 15, height: 1.5)),
        ],
      ),
    );
  }

  Widget _statsCard(AppColors c) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          _statItem(c, '$_totalConversations', 'Sohbet', AppIcons.messageCircle),
          _statDivider(c),
          _statItem(c, '$_totalMessages', 'Mesaj', AppIcons.messageCircle),
          _statDivider(c),
          _statItem(c, '${_memberDays()}', 'Gün', AppIcons.calendar),
        ],
      ),
    );
  }

  Widget _statItem(AppColors c, String value, String label, IconData icon) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: c.primary, size: 20),
          const SizedBox(height: 8),
          Text(value,
              style: TextStyle(color: c.textPrimary, fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: c.textSecondary, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _statDivider(AppColors c) => Container(width: 1, height: 40, color: c.border);

  Widget _sectionHeader(String text, AppColors c) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: c.textSecondary,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  Widget _card(AppColors c, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border.withOpacity(0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  Widget _textField(
    AppColors c, {
    required TextEditingController controller,
    required IconData icon,
    required String label,
    required String hint,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        style: TextStyle(color: c.textPrimary, fontSize: 15),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          labelStyle: TextStyle(color: c.textSecondary),
          hintStyle: TextStyle(color: c.textHint),
          prefixIcon: Icon(icon, color: c.textSecondary, size: 22),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
        ),
      ),
    );
  }

  Widget _switchTile(
    AppColors c, {
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      secondary: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: c.primary.withOpacity(0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: c.primary, size: 20),
      ),
      title: Text(title,
          style: TextStyle(color: c.textPrimary, fontSize: 15, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: TextStyle(color: c.textSecondary, fontSize: 12)),
      value: value,
      activeColor: c.primary,
      onChanged: onChanged,
    );
  }

  Widget _divider(AppColors c) =>
      Divider(color: c.border.withOpacity(0.6), height: 1, indent: 68, endIndent: 16);
}