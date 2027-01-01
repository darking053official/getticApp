// ============================================================
// lib/pages/settings_page.dart
// (.txt olarak verildi. Projeye eklerken adını settings_page.dart yapın.)
//
// Her seçenek çalışır:
//  - Hesap / gizlilik (online, son görülme): sunucudaki profil
//  - Güvenlik: kasa şifresi değiştirme, otomatik kilit, senkron yönetimi
//  - Görünüm / medya / bildirim: AppSettings (uygulama genelinde etkili)
//  - Veri: şifreli dışa aktarma, ayar yedekleme, önbellek yönetimi
// ============================================================

import '../widgets/app_loader.dart';
import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'accessibility_page.dart';
import 'about_page.dart';
import 'privacy_report_page.dart';
import '../core/developers.dart';
import '../widgets/developer_card.dart';
import '../services/account_service.dart';
import 'blocked_users_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_settings.dart';
import '../core/constants.dart';
import '../core/security.dart';
import '../core/theme.dart';
import '../core/data_providers.dart';
import '../core/design_tokens.dart';
import '../services/update_service.dart';
import '../widgets/desktop_title_bar.dart';
import 'qr_scan_page.dart';
import 'sessions_page.dart';
import 'shortcuts_page.dart';
import 'audio_settings_page.dart';
import '../widgets/app_toast.dart';
import 'update_page.dart';
import '../models/profile.dart';
import '../services/cloud_notebook.dart';
import '../services/cloud_pass.dart';
import '../services/cloud_vaults.dart';
import '../services/app_lock.dart';
import '../services/e2ee_backup.dart';
import 'admin_page.dart';
import '../services/notification_privacy.dart';
import '../services/captcha_gate.dart';
import 'password_reset_page.dart';
import '../services/web_crypto.dart';
import '../services/supabase_service.dart';
import 'profile_page.dart';

const String _kExportPrefix = 'GETTIC-EXPORT-1:';

class SettingsPage extends ConsumerStatefulWidget {
  /// Sekme olarak gösterildiğinde geri tuşu bu callback'i çağırır.
  /// Push ile açıldığında boş bırakılır.
  final VoidCallback? onBack;

  const SettingsPage({super.key, this.onBack});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _service = SupabaseService();
  final AppSettings _s = AppSettings.instance;

  Profile? _profile;
  bool _loadingProfile = true;
  bool _muteAll = false;
  bool _showOnline = true;
  bool _showLastSeen = true;
  int _cacheBytes = -1; // -1: hesaplanıyor
  bool _busy = false;

  static const Map<int, String> _lockOptions = {
    0: 'Kapalı',
    1: '1 dakika',
    2: '2 dakika',
    5: '5 dakika',
    15: '15 dakika',
  };

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadMuteAll();
    _refreshCacheSize();
  }

  // ==========================================
  // VERİ
  // ==========================================
  Future<void> _loadMuteAll() async {
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid == null) return;
      final row = await Supabase.instance.client
          .from('profiles')
          .select('notifications_muted')
          .eq('id', uid)
          .maybeSingle();
      if (mounted) setState(() => _muteAll = row?['notifications_muted'] == true);
    } catch (_) {}
  }

  Future<void> _setMuteAll(bool v) async {
    setState(() => _muteAll = v);
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid == null) return;
      await Supabase.instance.client
          .from('profiles')
          .update({'notifications_muted': v}).eq('id', uid);
    } catch (e) {
      if (mounted) setState(() => _muteAll = !v);
      _snack('Kaydedilemedi: $e', isError: true);
    }
  }

  Future<void> _loadProfile() async {
    try {
      // Profil veri sağlayıcıdan yenilenir
      final p = await ref.refresh(myProfileProvider.future);
      if (!mounted) return;
      setState(() {
        _profile = p;
        _showOnline = p?.showOnlineStatus ?? true;
        _showLastSeen = p?.showLastSeen ?? true;
        _loadingProfile = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  Future<void> _savePrivacy() async {
    try {
      await _service.updatePrivacySettings(
        showOnline: _showOnline,
        showLastSeen: _showLastSeen,
      );
    } catch (e) {
      _snack('Ayar kaydedilemedi: $e', isError: true);
    }
  }

  /// flutter_cache_manager'ın varsayılan klasörü (cached_network_image bunu kullanır)
  Future<int> _measureCache() async {
    try {
      final tmp = await getTemporaryDirectory();
      final dir = Directory('${tmp.path}/libCachedImageData');
      var total = 0;
      if (await dir.exists()) {
        await for (final f in dir.list(recursive: true)) {
          if (f is File) total += await f.length();
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _refreshCacheSize() async {
    final bytes = await _measureCache();
    if (mounted) setState(() => _cacheBytes = bytes);
  }

  Future<void> _clearCache() async {
    final ok = await _confirm(
      title: 'Önbelleği temizle',
      content: 'İndirilmiş resim ve medya önbelleği silinecek. Mesajlar etkilenmez.',
      confirm: 'Temizle',
    );
    if (ok != true) return;
    try {
      await DefaultCacheManager().emptyCache();
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      await _refreshCacheSize();
      _snack('Önbellek temizlendi');
    } catch (e) {
      _snack('Hata: $e', isError: true);
    }
  }

  // ==========================================
  // HESAP
  // ==========================================
  Future<void> _changeEmail() async {
    final controller =
        TextEditingController(text: _service.currentUser?.email ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final c = ctx.appColors;
        return AlertDialog(
          backgroundColor: c.surface,
          title: Text('E-posta değiştir', style: TextStyle(color: c.textPrimary)),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(hintText: 'Yeni e-posta'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('İptal'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('Kaydet'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (result == null || !result.contains('@')) return;
    try {
      await Supabase.instance.client.auth
          .updateUser(UserAttributes(email: result));
      _snack('Doğrulama e-postası gönderildi');
    } catch (e) {
      _snack('Hata: $e', isError: true);
    }
  }

  Future<void> _sendPasswordResetEmail() async {
    final email = _service.currentUser?.email;
    if (email == null || email.isEmpty) {
      _snack('E-posta bulunamadı', isError: true);
      return;
    }
    final ok = await _confirm(
      title: 'Şifre sıfırla',
      content: '$email adresine sıfırlama bağlantısı gönderilsin mi?',
      confirm: 'Gönder',
    );
    if (ok != true) return;

    // Güvenlik doğrulaması (Turnstile), giriş ekranıyla aynı akış
    if (!mounted) return;
    final captchaToken = await CaptchaGate.solve(context);
    if (!mounted) return;
    if (captchaToken == null) {
      _snack('Güvenlik doğrulaması tamamlanmadı', isError: true);
      return;
    }

    try {
      await Supabase.instance.client.auth
          .resetPasswordForEmail(email, captchaToken: captchaToken);
      _snack('Doğrulama kodu e-postanıza gönderildi');
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PasswordResetPage(email: email),
          ),
        );
      }
    } catch (e) {
      _snack('Hata: $e', isError: true);
    }
  }


  Future<void> _signOut() async {
    final ok = await _confirm(
      title: 'Çıkış yap',
      content: 'Çıkış yapmak istediğine emin misin?',
      confirm: 'Çıkış',
    );
    if (ok == true) {
      CloudVaults.lockAll();
      await _service.signOut();
    }
  }

  Future<void> _deleteAccount() async {
    final c = context.appColors;
    final email = Supabase.instance.client.auth.currentUser?.email;
    if (email == null) {
      _snack('E-posta adresi bulunamadı', isError: true);
      return;
    }

    // Adım 1: kod gönder
    setState(() => _busy = true);
    try {
      await AccountService.instance.requestDeleteCode();
    } catch (e) {
      if (mounted) _snack('Kod gönderilemedi: $e', isError: true);
      if (mounted) setState(() => _busy = false);
      return;
    }
    if (mounted) setState(() => _busy = false);
    if (!mounted) return;

    // Adım 2: kodu iste
    final ctl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('Doğrulama kodu', style: TextStyle(color: c.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$email adresine gönderilen kodu girin. Hesabınız, mesajlarınız ve verileriniz kalıcı olarak silinir.',
              style: TextStyle(color: c.textSecondary, height: 1.4),
            ),
            const SizedBox(height: AppSpace.s12),
            TextField(
              controller: ctl,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 8,
              decoration: const InputDecoration(hintText: 'Kod', counterText: ''),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
            child: Text('Hesabımı sil', style: TextStyle(color: c.danger)),
          ),
        ],
      ),
    );
    ctl.dispose();
    if (code == null || code.isEmpty || !mounted) return;

    // Adım 3: doğrula ve sil
    setState(() => _busy = true);
    try {
      CloudVaults.lockAll();
      await AccountService.instance.confirmDeleteCode(email, code);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) _snack('Silinemedi: ${e.toString().replaceFirst('Exception: ', '')}', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ==========================================
  // GÜVENLİK
  // ==========================================
  /// Ürün kasasının parolasını değiştirir (Pass ya da Notebook).
  Future<void> _changeProductPassword(CloudVault vault, String label) async {
    final old = await _askPassword(
      title: '$label: mevcut şifre',
      hint: 'Mevcut şifren',
    );
    if (old == null) return;

    final neu = await _askPassword(
      title: '$label: yeni şifre',
      hint: 'En az 8 karakter',
      withConfirm: true,
    );
    if (neu == null) return;

    setState(() => _busy = true);
    try {
      await vault.changePassword(old, neu);
      _snack('$label şifresi değiştirildi');
    } on SecurityException catch (e) {
      _snack(e.message, isError: true);
    } catch (e) {
      _snack('Hata: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _lockVaultNow() {
    CloudVaults.lockAll();
    _snack('Kasa kilitlendi');
  }

  // ==========================================
  // VERİ DIŞA / İÇE AKTARMA
  // ==========================================
  /// Profil + mesajlar + ayarlar, parolayla şifrelenip panoya kopyalanır.
  Future<void> _exportEncrypted() async {
    final pw = await _askPassword(
      title: 'Dışa aktarma şifresi',
      hint: 'Dosyayı açmak için bu şifre gerekir',
      withConfirm: true,
    );
    if (pw == null) return;

    setState(() => _busy = true);
    try {
      final uid = _service.currentUser?.id;
      if (uid == null) throw Exception('Oturum bulunamadı');

      final profile = await Supabase.instance.client
          .from(AppConstants.tableProfiles)
          .select()
          .eq('id', uid)
          .single();

      final members = await Supabase.instance.client
          .from(AppConstants.tableConversationMembers)
          .select('conversation_id')
          .eq('user_id', uid);

      final messages = <Map<String, dynamic>>[];
      for (final m in members) {
        final rows = await Supabase.instance.client
            .from(AppConstants.tableMessages)
            .select()
            .eq('conversation_id', m['conversation_id'])
            .order('created_at');
        messages.addAll(List<Map<String, dynamic>>.from(rows));
      }

      final payload = jsonEncode({
        'app': 'gettic',
        'version': AppConstants.appVersion,
        'exported_at': DateTime.now().toIso8601String(),
        'email': _service.currentUser?.email,
        'profile': profile,
        'settings': _s.toJson(),
        'messages': messages,
      });

      final enc = await Crypto.encryptStringWithPassword(payload, pw);
      await Clipboard.setData(ClipboardData(text: '$_kExportPrefix$enc'));
      _snack('Şifreli dışa aktarım kopyalandı (${messages.length} mesaj)');
    } catch (e) {
      _snack('Dışa aktarılamadı: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportSettings() async {
    await Clipboard.setData(
        ClipboardData(text: jsonEncode({'app': 'gettic', 'settings': _s.toJson()})));
    _snack('Ayarlar panoya kopyalandı');
  }

  Future<void> _importSettings() async {
    final ctrl = TextEditingController();
    final c = context.appColors;
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('Ayarları içe aktar', style: TextStyle(color: c.textPrimary)),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          decoration: InputDecoration(
            hintText: 'Dışa aktarılmış ayar metnini buraya yapıştır',
            suffixIcon: IconButton(
              tooltip: 'Panodan yapıştır',
              icon: const Icon(AppIcons.clipboard),
              onPressed: () async {
                final d = await Clipboard.getData(Clipboard.kTextPlain);
                if (d?.text != null) ctrl.text = d!.text!;
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Uygula'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (text == null || text.trim().isEmpty) return;

    try {
      final map = jsonDecode(text) as Map<String, dynamic>;
      final settings = map['settings'];
      if (map['app'] != 'gettic' || settings is! Map) {
        throw const FormatException('Geçersiz ayar dosyası');
      }
      await _s.importJson(Map<String, dynamic>.from(settings));
      _snack('Ayarlar uygulandı');
    } catch (_) {
      _snack('Geçersiz ayar metni', isError: true);
    }
  }

  Future<void> _resetSettings() async {
    final ok = await _confirm(
      title: 'Ayarları sıfırla',
      content: 'Tüm uygulama ayarları varsayılan değerlere döner. Hesabın ve mesajların etkilenmez.',
      confirm: 'Sıfırla',
      isDanger: true,
    );
    if (ok != true) return;
    await _s.reset();
    _snack('Ayarlar sıfırlandı');
  }

  // ==========================================
  // DESTEK / HAKKINDA
  // ==========================================
  /// Varsayılan e-posta uygulamasında destek adresine yeni mail açar.
  /// Açılamazsa adresi panoya kopyalar.
  Future<void> _openMail({required String subject, required String body}) async {
    const address = AppConstants.supportEmail;
    final uri = Uri(
      scheme: 'mailto',
      path: address,
      queryParameters: {'subject': subject, if (body.isNotEmpty) 'body': body},
    );
    bool ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    if (!ok) {
      await Clipboard.setData(const ClipboardData(text: address));
      _snack('Mail uygulaması açılamadı. Adres kopyalandı: $address');
    }
  }

  Future<void> _copy(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    _snack(message);
  }

  void _showLicenses() {
    showLicensePage(
      context: context,
      applicationName: AppConstants.appName,
      applicationVersion: AppConstants.appVersion,
    );
  }

  // anbu141 <anbu141@disroot.org> — Ayarlar > Hakkında bölümü ve geliştirici listesi (GPL v3)
  /// Ayarlar > Hakkında: tam sayfa (geliştiriciler, bağlantılar, sürüm notları).
  void _openAbout() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutPage()));
  }

  /// Geliştirici listesini alt sayfa olarak açar. Kartta dokunma e-posta yazar,
  /// uzun basma adresi kopyalar (bkz. DeveloperCard).
  void _showDevelopers() {
    final c = context.appColors;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: AppSpace.s12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
              child: Text('Geliştiriciler',
                  style: TextStyle(
                      color: c.textPrimary,
                      fontSize: AppFont.f16,
                      fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: AppSpace.s4),
            for (var i = 0; i < kDevelopers.length; i++) ...[
              if (i > 0) _divider(c),
              DeveloperCard(developer: kDevelopers[i]),
            ],
            const SizedBox(height: AppSpace.s8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
              child: Text('Dokun: e-posta yaz · Uzun bas: adresi kopyala',
                  style: TextStyle(color: c.textHint, fontSize: AppFont.f11)),
            ),
            const SizedBox(height: AppSpace.s12),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // DİYALOG YARDIMCILARI
  // ==========================================
  Future<T?> _pick<T>({
    required String title,
    required Map<T, String> options,
    required T current,
    required void Function(T) onSelect,
  }) {
    final c = context.appColors;
    return showDialog<T>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text(title, style: TextStyle(color: c.textPrimary)),
        contentPadding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final e in options.entries)
                RadioListTile<T>(
                  value: e.key,
                  groupValue: current,
                  activeColor: c.primary,
                  title: Text(e.value, style: TextStyle(color: c.textPrimary)),
                  onChanged: (v) {
                    Navigator.pop(ctx, v);
                    if (v != null) onSelect(v);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Ayarlardan elle güncelleme kontrolü
  Future<void> _checkUpdates() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final info = await UpdateService.instance.checkForUpdate();
      if (!mounted) return;
      if (info == null) {
        AppToast.show(context, 'En son sürümü kullanıyorsunuz');
      } else {
        await Navigator.of(context).push(MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => UpdatePage(info: info),
        ));
      }
    } catch (e) {
      if (mounted) AppToast.show(context, 'Güncelleme kontrolü başarısız: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // anbu141 <anbu141@disroot.org> — Sessiz saatler (GPL v3)
  /// Sessiz saatlerin başlangıç ve bitişini saat seçiciyle belirler.
  /// İki saat de seçilmeden kaydedilmez.
  Future<void> _pickQuietHours() async {
    final q = _s.quietHours;
    DateTime at(int minute) => DateTime(2000, 1, 1, minute ~/ 60, minute % 60);
    final start = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(at(q.startMinute)),
      helpText: 'Sessiz saatler başlangıç',
    );
    if (start == null || !mounted) return;
    final end = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(at(q.endMinute)),
      helpText: 'Sessiz saatler bitiş',
    );
    if (end == null || !mounted) return;
    _s.update(() => _s.quietHours = q.copyWith(
          startMinute: start.hour * 60 + start.minute,
          endMinute: end.hour * 60 + end.minute,
        ));
    _snack(_s.quietHours.isEmpty
        ? 'Başlangıç ve bitiş aynı: sessiz saatler etkin olmaz'
        : 'Sessiz saatler: ${_s.quietHours.label}');
  }

  void _showFontDialog() {
    final c = context.appColors;
    var value = _s.fontScale;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          backgroundColor: c.surface,
          title: Text('Yazı boyutu', style: TextStyle(color: c.textPrimary)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Önizleme: Merhaba!',
                  style: TextStyle(color: c.textPrimary, fontSize: AppFont.f16 * value)),
              Slider(
                value: value,
                min: 0.8,
                max: 1.5,
                divisions: 7,
                activeColor: c.primary,
                label: '${(value * 100).round()}%',
                onChanged: (v) {
                  setSt(() => value = v);
                  _s.update(() => _s.fontScale = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => _s.update(() => _s.fontScale = 1.0),
              child: const Text('Sıfırla'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Tamam'),
            ),
          ],
        ),
      ),
    );
  }

  /// Parola sorar. [withConfirm] true ise tekrar ister ve güç kontrolü yapar.
  Future<String?> _askPassword({
    required String title,
    required String hint,
    bool withConfirm = false,
  }) async {
    final c = context.appColors;
    final first = TextEditingController();
    final second = TextEditingController();
    String? error;

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          backgroundColor: c.surface,
          title: Text(title, style: TextStyle(color: c.textPrimary)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: first,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(hintText: hint),
              ),
              if (withConfirm) ...[
                const SizedBox(height: AppSpace.s10),
                TextField(
                  controller: second,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(hintText: 'Tekrar gir'),
                ),
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s8),
                  child: Text(error!,
                      style: TextStyle(color: c.danger, fontSize: AppFont.f12)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('İptal'),
            ),
            TextButton(
              onPressed: () {
                final v = first.text;
                if (v.isEmpty) {
                  setSt(() => error = 'Boş bırakma');
                  return;
                }
                if (withConfirm) {
                  if (v.length < 8 ||
                      !PasswordReport.evaluate(v).isAcceptable) {
                    setSt(() => error = 'Daha güçlü bir şifre seç (en az 8 karakter)');
                    return;
                  }
                  if (second.text != v) {
                    setSt(() => error = 'Şifreler eşleşmiyor');
                    return;
                  }
                }
                Navigator.pop(ctx, v);
              },
              child: Text('Onayla', style: TextStyle(color: c.primary)),
            ),
          ],
        ),
      ),
    );
    first.dispose();
    second.dispose();
    return result;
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
            child: const Text('İptal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirm, style: TextStyle(color: isDanger ? c.danger : c.primary)),
          ),
        ],
      ),
    );
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    final c = context.appColors;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: isError ? c.danger : c.primary,
        behavior: SnackBarBehavior.floating,
      ));
  }

  void _back() {
    if (widget.onBack != null) {
      widget.onBack!();
    } else {
      Navigator.maybePop(context);
    }
  }

  String _formatBytes(int b) {
    if (b < 0) return 'Hesaplanıyor...';
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
    return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  // ==========================================
  // UI
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final c = context.appColors;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Geri',
          icon: const Icon(AppIcons.arrowLeft),
          onPressed: _back,
        ),
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: c.background,
        title: Text(
          'Ayarlar',
          style: TextStyle(
            color: c.textPrimary,
            fontSize: AppFont.f18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: Stack(
        children: [
          ListenableBuilder(
            listenable: _s,
            builder: (context, _) => ListView(
              padding: const EdgeInsets.only(bottom: AppSpace.s32),
              children: [
                if (_loadingProfile)
                  const Padding(
                    padding: EdgeInsets.all(AppSpace.s24),
                    child: Center(child: AppLoader()),
                  )
                else if (_profile != null)
                  _profileCard(c),

                _section('Hesap', c),
                _card(c, [
                  _tile(c, AppIcons.circle, 'Durumum',
                      subtitle: _profile?.modeLabel ?? 'Aktif',
                      onTap: _pickMode),
                  _divider(c),
                  _tile(c, AppIcons.atSign, 'E-posta adresi',
                      subtitle: _service.currentUser?.email ?? '',
                      onTap: _changeEmail),
                  _divider(c),
                  _tile(c, AppIcons.lock, 'Hesap şifresini sıfırla',
                      subtitle: 'E-posta ile sıfırlama bağlantısı al',
                      onTap: _sendPasswordResetEmail),
                  _divider(c),
                  _tile(c, AppIcons.user, 'Profil bilgileri',
                      subtitle: 'Kullanıcı adı, durum, avatar',
                      onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const ProfilePage()),
                          ).then((_) => _loadProfile())),
                  _divider(c),
                ]),

                _section('Görünüm', c),
                _card(c, [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: Text('Tema rengi',
                        style: TextStyle(
                            color: c.textPrimary, fontWeight: FontWeight.w600)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        for (final e in const {
                          'violet': AppBrand.c52525B,
                          'blue': AppBrand.c3B82F6,
                          'teal': AppBrand.c14B8A6,
                          'pink': AppBrand.cEC4899,
                          'orange': AppBrand.cF97316,
                          'green': AppBrand.c22C55E,
                        }.entries)
                          GestureDetector(
                            onTap: () => _s.update(() => _s.accentKey = e.key),
                            child: CircleAvatar(
                              radius: 18,
                              backgroundColor: e.value,
                              child: _s.accentKey == e.key
                                  ? const Icon(AppIcons.check,
                                      color: Colors.white, size: 18)
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                  _divider(c),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: Text('Yazı tipi',
                        style: TextStyle(
                            color: c.textPrimary, fontWeight: FontWeight.w600)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final f in const {
                          'default': 'Varsayılan',
                          'inter': 'Inter',
                          'poppins': 'Poppins',
                          'nunito': 'Nunito',
                          'lora': 'Lora',
                          'montserrat': 'Montserrat',
                        }.entries)
                          ChoiceChip(
                            label: Text(f.value),
                            selected: _s.fontKey == f.key,
                            onSelected: (_) =>
                                _s.update(() => _s.fontKey = f.key),
                          ),
                      ],
                    ),
                  ),
                ]),

                _section('Gizlilik', c),
                _card(c, [
                  // anbu141 <anbu141@disroot.org> — Gizlilik raporu (GPL v3)
                  _tile(c, AppIcons.shieldCheck, 'Gizlilik raporu',
                      subtitle: 'Güvenlik ve gizlilik ayarlarının özeti ve puanı',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const PrivacyReportPage()))),
                  _divider(c),
                  _switch(c, AppIcons.eye, 'Çevrimiçi durumu göster',
                      subtitle: 'Kapalıyken çevrimiçi görünmezsin',
                      value: _showOnline, onChanged: (v) {
                    setState(() => _showOnline = v);
                    _savePrivacy();
                  }),
                  _divider(c),
                  _switch(c, AppIcons.clock, 'Son görülmeyi göster',
                      value: _showLastSeen, onChanged: (v) {
                    setState(() => _showLastSeen = v);
                    _savePrivacy();
                  }),
                  _divider(c),
                  _switch(c, AppIcons.checkCheck, 'Okundu bilgisi',
                      subtitle: 'Kapalıyken mesajlar okundu işaretlenmez',
                      value: _s.showReadReceipts,
                      onChanged: (v) => _s.update(() => _s.showReadReceipts = v)),
                  _divider(c),
                  _switch(c, AppIcons.pencil, 'Yazıyor göstergesi',
                      subtitle: 'Yazarken karşı tarafa göster',
                      value: _s.showTypingIndicator,
                      onChanged: (v) =>
                          _s.update(() => _s.showTypingIndicator = v)),
                ]),

                _section('Güvenlik', c),
                _card(c, [
                  _tile(c, AppIcons.cloudUpload, 'Anahtar yedeği',
                      subtitle: 'Yedek parolası belirleyin ya da yedeği güncelleyin',
                      onTap: () => showBackupSetupDialog(context)),
                  _divider(c),
                  if (_profile?.role == 'admin') ...[
                    _tile(c, AppIcons.shieldCheck, 'Yönetici paneli',
                        subtitle: 'Kullanıcı ara, banla, ban kaldır',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const AdminPage()))),
                    _divider(c),
                  ],
                  _tile(c, AppIcons.history, 'Yedekten geri yükle',
                      subtitle: 'Yedek parolanızla sohbet anahtarlarını bu cihaza alın',
                      onTap: () => showBackupRestoreDialog(context)),
                  _divider(c),
                  _tile(c, AppIcons.lock, 'Uygulama kilidi',
                      subtitle: AppLock.instance.enabled
                          ? 'Açık (30 sn arka planda kalınca PIN sorulur)'
                          : 'Kapalı',
                      onTap: _busy ? null : _toggleAppLock),
                  _divider(c),
                  _tile(c, AppIcons.key, 'Parola Kasası şifresi',
                      subtitle: 'Parola kasasını açan şifre',
                      onTap: _busy
                          ? null
                          : () => _changeProductPassword(
                              PassCloud.instance, 'Parola Kasası')),
                  _divider(c),
                  _tile(c, AppIcons.bookOpen, 'Defter şifresi',
                      subtitle: 'Notebook\'u açan şifre',
                      onTap: _busy
                          ? null
                          : () => _changeProductPassword(
                              NotebookCloud.instance, 'Defter')),
                  _divider(c),
                  _tile(c, AppIcons.timer, 'Otomatik kilit',
                      subtitle: 'Uygulama bu süre arka planda kalınca kasa kilitlenir: '
                          '${_lockOptions[_s.autoLockMinutes] ?? ''}',
                      onTap: () => _pick<int>(
                            title: 'Otomatik kilit',
                            options: _lockOptions,
                            current: _s.autoLockMinutes,
                            onSelect: (v) =>
                                _s.update(() => _s.autoLockMinutes = v),
                          )),
                  _divider(c),
                  _tile(c, AppIcons.lock, 'Kasayı şimdi kilitle',
                      onTap: _lockVaultNow),
                  _divider(c),
                ]),

                if (!isDesktopShell) ...[
                  _section('Giriş', c),
                  _card(c, [
                    _tile(c, AppIcons.scanQrCode, 'QR ile giriş onayla',
                        subtitle: 'Bilgisayardaki QR kodunu tarayarak oturum açın',
                        onTap: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => const QrScanPage()))),
                  ]),
                  const SizedBox(height: AppSpace.s24),
                ],
                _section('Ses', c),
                _card(c, [
                  _tile(c, AppIcons.audioWaveform, 'Ses ayarları',
                      subtitle: 'Bildirim sesleri, titreşim ve görüşme',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const AudioSettingsPage()))),
                ]),
                const SizedBox(height: AppSpace.s24),

                _section('Bildirimler', c),
                _card(c, [
                  const NotificationPrivacyTile(),
                  _divider(c),
                  _switch(c, AppIcons.bellOff,
                      'Tüm bildirimleri sessize al',
                      subtitle: 'Açıkken sana mesaj bildirimi gelmez',
                      value: _muteAll,
                      onChanged: _setMuteAll),
                  _divider(c),
                  _switch(c, AppIcons.alarmClockOff, 'Sessiz saatler',
                      subtitle: 'Bu saat aralığında mesaj bildirimi gelmez. Aramalar her zaman bildirilir.',
                      value: _s.quietHoursEnabled,
                      onChanged: (v) => _s.update(() => _s.quietHoursEnabled = v)),
                  if (_s.quietHoursEnabled) ...[
                    _divider(c),
                    _tile(c, AppIcons.clock, 'Saat aralığı',
                        subtitle: _s.quietHours.isEmpty
                            ? 'Başlangıç ve bitiş aynı; sessiz saatler etkin olmaz'
                            : _s.isQuietNow
                                ? '${_s.quietHours.label} · şu an etkin'
                                : _s.quietHours.label,
                        onTap: _pickQuietHours),
                  ],
                  _divider(c),
                  _switch(c, AppIcons.bell,
                      'Uygulama içi bildirimler',
                      subtitle: 'Kapalıyken uygulama açıkken bildirim gelmez',
                      value: _s.inAppNotifications,
                      onChanged: (v) =>
                          _s.update(() => _s.inAppNotifications = v)),
                  _divider(c),
                  _switch(c, AppIcons.music, 'Arama zil sesi',
                      subtitle: 'Gelen aramada zil sesi çalsın',
                      value: _s.notifCallSound,
                      onChanged: (v) => _s.update(() => _s.notifCallSound = v)),
                  _divider(c),
                  _switch(c, AppIcons.vibrate, 'Arama titreşimi',
                      subtitle: 'Gelen aramada titreşim olsun',
                      value: _s.notifCallVibrate,
                      onChanged: (v) => _s.update(() => _s.notifCallVibrate = v)),
                  _divider(c),
                  _switch(c, AppIcons.heart, 'Beğeni bildirimleri',
                      subtitle: 'Gönderilerin beğenildiğinde bildirim al',
                      value: _s.notifSocialLikes,
                      onChanged: (v) => _s.update(() => _s.notifSocialLikes = v)),
                  _divider(c),
                  _switch(c, AppIcons.messageCircle, 'Yorum bildirimleri',
                      subtitle: 'Gönderilerine yorum yapıldığında bildirim al',
                      value: _s.notifSocialComments,
                      onChanged: (v) => _s.update(() => _s.notifSocialComments = v)),
                  _divider(c),
                  _switch(c, AppIcons.users, 'Paylaşım bildirimleri',
                      subtitle: 'Seninle gönderi paylaşıldığında bildirim al',
                      value: _s.notifSocialShared,
                      onChanged: (v) => _s.update(() => _s.notifSocialShared = v)),
                  _divider(c),
                  _switch(c, AppIcons.bell, 'Mesaj sesi',
                      subtitle: 'Yeni mesajda ses çalsın',
                      value: _s.notifMessageSound,
                      onChanged: (v) => _s.update(() => _s.notifMessageSound = v)),
                  _divider(c),
                  _switch(c, AppIcons.smartphone, 'Mesaj titreşimi',
                      subtitle: 'Yeni mesajda titreşim olsun',
                      value: _s.notifMessageVibrate,
                      onChanged: (v) => _s.update(() => _s.notifMessageVibrate = v)),
                  _divider(c),
                  _switch(c, AppIcons.eye, 'Mesaj önizlemesi',
                      subtitle: 'Uçtan uca şifreleme nedeniyle bildirimde içerik gösterilmez ("Yeni mesaj" yazar)',
                      value: _s.notifMessagePreview,
                      onChanged: (v) => _s.update(() => _s.notifMessagePreview = v)),
                ]),

                _section('Tanılama', c),
                _card(c, [
                  _switch(c, AppIcons.bug, 'Ayrıntılı log',
                      subtitle: 'Görüşme ve bildirim olaylarını kaydeder, görüşme ekranında gösterir',
                      value: _s.detailedLog,
                      onChanged: (v) => _s.update(() => _s.detailedLog = v)),
                ]),

                _section('Görünüm', c),
                _card(c, [
                  _tile(c, AppIcons.palette, 'Tema',
                      subtitle: 'AMOLED karanlık', onTap: null),
                  _divider(c),
                  _tile(c, AppIcons.type, 'Yazı boyutu',
                      subtitle: '${(_s.fontScale * 100).round()}%',
                      onTap: _showFontDialog),
                  _divider(c),
                  _tile(c, AppIcons.download, 'Güncellemeleri kontrol et',
                      subtitle: 'Yeni sürüm varsa indirip kurabilirsiniz',
                      onTap: _checkUpdates),
                  _divider(c),
                  _tile(c, AppIcons.accessibility, 'Erişilebilirlik',
                      subtitle: 'Yazı, kontrast ve hareket',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const AccessibilityPage()))),
                ]),

                _section('Medya ve depolama', c),
                _card(c, [
                  _switch(c, AppIcons.image, 'Fotoğrafları otomatik yükle',
                      value: _s.autoLoadPhotos,
                      onChanged: (v) => _s.update(() => _s.autoLoadPhotos = v)),
                  _divider(c),
                  _switch(c, AppIcons.video, 'Videoları otomatik yükle',
                      value: _s.autoLoadVideos,
                      onChanged: (v) => _s.update(() => _s.autoLoadVideos = v)),
                  _divider(c),
                  _switch(c, AppIcons.mic, 'Sesli mesajları otomatik yükle',
                      value: _s.autoLoadAudio,
                      onChanged: (v) => _s.update(() => _s.autoLoadAudio = v)),
                  _divider(c),
                  _switch(c, AppIcons.file,
                      'Dosyaları otomatik yükle',
                      value: _s.autoLoadFiles,
                      onChanged: (v) => _s.update(() => _s.autoLoadFiles = v)),
                  _divider(c),
                  _tile(c, AppIcons.sparkles, 'Önbelleği temizle',
                      subtitle: _formatBytes(_cacheBytes), onTap: _clearCache),
                ]),

                _section('Veri', c),
                _card(c, [
                  _tile(c, AppIcons.lock, 'Şifreli dışa aktar',
                      subtitle: 'Profil, mesajlar ve ayarlar. Kasa şifresinden ayrı şifre ister.',
                      onTap: _busy ? null : _exportEncrypted),
                  _divider(c),
                  _tile(c, AppIcons.copy, 'Ayarları dışa aktar',
                      subtitle: 'Yalnızca tercihler, şifre içermez',
                      onTap: _exportSettings),
                  _divider(c),
                  _tile(c, AppIcons.clipboard, 'Ayarları içe aktar',
                      subtitle: 'Dışa aktarılmış ayar metnini yapıştır',
                      onTap: _importSettings),
                  _divider(c),
                  _tile(c, AppIcons.rotateCcw, 'Ayarları sıfırla',
                      subtitle: 'Tercihleri varsayılana döndürür',
                      titleColor: c.danger, onTap: _resetSettings),
                ]),

                _section('Yardım ve destek', c),
                _card(c, [
                  _tile(c, AppIcons.mail, 'Bize ulaşın',
                      subtitle: 'support@gettic.com.tr',
                      onTap: () => _openMail(
                          subject: 'Gettic destek',
                          body: '')),
                  _divider(c),
                  _tile(c, AppIcons.bug, 'Hata bildir',
                      subtitle: 'E-posta ile hata bildirin',
                      onTap: () => _openMail(
                          subject: 'Hata bildirimi',
                          body:
                              'Uygulama: ${AppConstants.appName} v${AppConstants.appVersion}\nKullanıcı: ${_profile?.username ?? '-'}\n\nHata açıklaması:\n')),
                  _divider(c),
                  _tile(c, AppIcons.lightbulb, 'Özellik iste',
                      subtitle: 'E-posta ile öneri gönderin',
                      onTap: () => _openMail(
                          subject: 'Özellik isteği',
                          body: 'İstediğim özellik: ')),
                  _divider(c),
                  _tile(c, AppIcons.share2, 'Arkadaşlarını davet et',
                      subtitle: 'Uygulama bağlantısını kopyala',
                      onTap: () => _copy(
                          'Gettic - Gizlilik odaklı mesajlaşma. İndir: ${AppConstants.downloadUrl}',
                          'Davet bağlantısı kopyalandı')),
                ]),

                _section('Hakkında', c),
                _card(c, [
                  _tile(c, AppIcons.info, 'Gettic hakkında',
                      subtitle: 'v${AppConstants.appVersion} · Sürüm notları, bağlantılar, lisanslar',
                      onTap: _openAbout),
                  _divider(c),
                  _tile(c, AppIcons.users, 'Geliştiriciler',
                      subtitle: developerNamesSummary(), onTap: _showDevelopers),
                  _divider(c),
                  _tile(c, AppIcons.newspaper, 'Açık kaynak lisansları',
                      onTap: _showLicenses),
                ]),

                _section('Gizlilik', c),
                _card(c, [
                  if (isDesktopShell) ...[
                    _tile(c, AppIcons.keyboard, 'Klavye kısayolları',
                        subtitle: 'Tüm kısayolların tablosu',
                        onTap: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => const ShortcutsPage()))),
                    _divider(c),
                  ],
                  _tile(c, AppIcons.smartphone, 'Açık oturumlar',
                      subtitle: 'Hesabınıza bağlı cihazları görün ve kapatın',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const SessionsPage()))),
                  _divider(c),
                  _tile(c, AppIcons.ban, 'Engellenenler',
                      subtitle: 'Engellediğiniz kişiler ve engeli kaldırma',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const BlockedUsersPage()))),
                ]),

                _section('Tehlikeli bölge', c, color: c.danger),
                _card(c, [
                  _tile(c, AppIcons.logOut, 'Çıkış yap', onTap: _signOut),
                  _divider(c),
                  _tile(c, AppIcons.trash2, 'Hesabımı sil',
                      subtitle: 'Bu işlem geri alınamaz',
                      iconColor: c.danger,
                      titleColor: c.danger,
                      onTap: _busy ? null : _deleteAccount),
                ]),

                const SizedBox(height: AppSpace.s28),
                _footer(c),
              ],
            ),
          ),
          if (_busy)
            Container(
              color: Colors.black26,
              child: const Center(child: AppLoader()),
            ),
        ],
      ),
    );
  }

  // ---------- Parçalar ----------
  Widget _profileCard(AppColors c) {
    final p = _profile!;
    final hasAvatar = p.avatarUrl != null && p.avatarUrl!.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Material(
        color: c.surface,
        borderRadius: AppR.r16,
        child: InkWell(
          borderRadius: AppR.r16,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ProfilePage()),
          ).then((_) => _loadProfile()),
          child: Container(
            padding: const EdgeInsets.all(AppSpace.s16),
            decoration: BoxDecoration(
              borderRadius: AppR.r16,
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: c.primary,
                  backgroundImage:
                      hasAvatar ? CachedNetworkImageProvider(p.avatarUrl!) : null,
                  child: !hasAvatar
                      ? Text(
                          p.username.isNotEmpty ? p.username[0].toUpperCase() : '?',
                          style: const TextStyle(
                              fontSize: AppFont.f24,
                              color: Colors.white,
                              fontWeight: FontWeight.bold),
                        )
                      : null,
                ),
                const SizedBox(width: AppSpace.s16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.username,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: AppFont.f17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s2),
                      Text(
                        (p.statusText?.isNotEmpty ?? false)
                            ? p.statusText!
                            : 'Durum belirtilmemiş',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13),
                      ),
                    ],
                  ),
                ),
                Icon(AppIcons.chevronRight, color: c.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(String text, AppColors c, {Color? color}) {
    final accent = color ?? c.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 14,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: AppR.r2,
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Text(
            text.toUpperCase(),
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        ],
      ),
    );
  }

  /// Ayar satırlarının ikonu: renkli, yuvarlatılmış kutu.
  Widget _iconBox(IconData icon, Color color) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: AppR.r10,
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }

  Widget _card(AppColors c, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: AppR.r20,
          border: Border.all(color: c.border.withOpacity(0.6)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      ),
    );
  }

  /// Kullanıcının durum modunu seçer: Aktif, Boşta, Rahatsız etmeyin.
  Future<void> _pickMode() async {
    final current = _profile?.mode ?? 'active';
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.appColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: AppSpace.s12),
            for (final opt in const [
              ['active', 'Aktif', 'Herkes size mesaj gönderebilir', Colors.green],
              ['idle', 'Boşta', 'Uzakta olduğunuzu gösterir', Colors.amber],
              ['dnd', 'Rahatsız etmeyin', 'Bu moddayken size bildirim gelmez', Colors.redAccent],
            ])
              ListTile(
                leading: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: opt[3] as Color,
                    shape: BoxShape.circle,
                  ),
                ),
                title: Text(opt[1] as String,
                    style: TextStyle(
                        color: ctx.appColors.textPrimary,
                        fontWeight: FontWeight.w600)),
                subtitle: Text(opt[2] as String,
                    style: TextStyle(color: ctx.appColors.textSecondary, fontSize: AppFont.f12)),
                trailing: current == opt[0]
                    ? Icon(AppIcons.check, color: ctx.appColors.primary)
                    : null,
                onTap: () => Navigator.pop(ctx, opt[0] as String),
              ),
            const SizedBox(height: AppSpace.s12),
          ],
        ),
      ),
    );
    if (choice == null || choice == current) return;
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid == null) return;
      await Supabase.instance.client
          .from('profiles')
          .update({'mode': choice})
          .eq('id', uid);
      if (!mounted) return;
      setState(() => _profile = _profile?.copyWith(mode: choice));
      _snack('Durum güncellendi');
    } catch (e) {
      _snack('Durum kaydedilemedi: $e');
    }
  }

  Future<void> _toggleAppLock() async {
    if (AppLock.instance.enabled) {
      final pin = await _askPinDialog('Kilidi kapatmak için PIN');
      if (pin == null) return;
      if (!await AppLock.instance.verifyPin(pin)) {
        _snackMsg('PIN yanlış');
        return;
      }
      await AppLock.instance.disable();
      _snackMsg('Uygulama kilidi kapatıldı');
    } else {
      final pin = await _askNewPinDialog();
      if (pin == null) return;
      await AppLock.instance.setPin(pin);
      _snackMsg('Uygulama kilidi açıldı');
    }
    if (mounted) setState(() {});
  }

  void _snackMsg(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(m),
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<String?> _askPinDialog(String title) async {
    final c = context.appColors;
    final ctl = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text(title, style: TextStyle(color: c.textPrimary)),
        content: TextField(
          controller: ctl,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'PIN'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('İptal')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
              child: Text('Tamam', style: TextStyle(color: c.primary))),
        ],
      ),
    );
    ctl.dispose();
    return (res == null || res.length < 4) ? null : res;
  }

  Future<String?> _askNewPinDialog() async {
    final c = context.appColors;
    final a = TextEditingController();
    final b = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('Uygulama için PIN belirleyin',
            style: TextStyle(color: c.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: a,
              autofocus: true,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'PIN (en az 4 hane)'),
            ),
            TextField(
              controller: b,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'PIN (tekrar)'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('İptal')),
          TextButton(
              onPressed: () {
                final p = a.text.trim();
                if (p.length >= 4 && p == b.text.trim()) {
                  Navigator.pop(ctx, p);
                } else {
                  ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                      content: Text('PIN en az 4 hane ve eşleşmeli')));
                }
              },
              child: Text('Kaydet', style: TextStyle(color: c.primary))),
        ],
      ),
    );
    a.dispose();
    b.dispose();
    return res;
  }

  Widget _tile(
    AppColors c,
    IconData icon,
    String title, {
    String? subtitle,
    VoidCallback? onTap,
    Color? iconColor,
    Color? titleColor,
    bool trailing = true,
  }) {
    final enabled = onTap != null;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s16, vertical: AppSpace.s4),
      leading: _iconBox(icon, iconColor ?? c.primary),
      title: Text(
        title,
        style: TextStyle(
          color: titleColor ?? (enabled ? c.textPrimary : c.textHint),
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: subtitle != null
          ? Text(subtitle,
              style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12),
              maxLines: 2,
              overflow: TextOverflow.ellipsis)
          : null,
      trailing: (enabled && trailing)
          ? Icon(AppIcons.chevronRight, color: c.textHint, size: 22)
          : null,
      onTap: onTap,
    );
  }

  Widget _switch(
    AppColors c,
    IconData icon,
    String title, {
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s16, vertical: AppSpace.s4),
      secondary: _iconBox(icon, c.primary),
      title: Text(title,
          style: TextStyle(
              color: c.textPrimary, fontSize: 15, fontWeight: FontWeight.w600)),
      subtitle: subtitle != null
          ? Text(subtitle, style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12))
          : null,
      value: value,
      activeColor: c.primary,
      onChanged: onChanged,
    );
  }

  Widget _divider(AppColors c) =>
      Divider(color: c.border.withOpacity(0.6), height: 1, indent: 68, endIndent: 16);

  Widget _footer(AppColors c) {
    return Center(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s6),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: AppR.r20,
              border: Border.all(color: c.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: c.online, shape: BoxShape.circle),
                ),
                const SizedBox(width: AppSpace.s8),
                Text(
                  '${AppConstants.appName} v${AppConstants.appVersion}',
                  style: TextStyle(
                      color: c.textPrimary, fontSize: AppFont.f12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s8),
          Text("Türkiye'de sevgiyle yapıldı",
              style: TextStyle(color: c.textHint, fontSize: AppFont.f11)),
        ],
      ),
    );
  }
}