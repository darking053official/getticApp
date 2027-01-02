// ============================================================
// lib/pages/chat_list_page.dart
// (.txt olarak verildi. Projeye eklerken adını chat_list_page.dart yapın.)
//
// Performans notları:
//  - Liste bellekte önbelleğe alınır; tekrar açılınca anında gösterilir.
//  - Gelen mesaj yerel olarak uygulanır, her mesajda tüm liste çekilmez.
//  - Tam yenileme en fazla her 2,5 saniyede bir yapılır.
// ============================================================

import '../widgets/app_loader.dart';
import 'dart:io';
import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_state.dart';
import '../core/theme.dart';
import '../core/data_providers.dart';
import 'notifications_page.dart';
import '../services/session_alerts.dart';
import '../core/design_tokens.dart';
import '../core/utils.dart';
import '../models/profile.dart';
import '../services/notification_service.dart';
import '../services/supabase_service.dart';
import '../services/game_detector.dart';
import 'chat_room_page.dart';
import 'new_group_page.dart';
import '../services/chat_lock_service.dart';
import '../services/chat_cache.dart';
import 'stories_tab.dart';
import 'pass_vault_page.dart';
import 'notebook_page.dart';
import '../widgets/desktop_home_board.dart';
import 'friends_page.dart';
import '../widgets/suggested_friends_card.dart';
import '../widgets/group_avatar.dart';
import '../widgets/app_toast.dart';
import '../services/safety_service.dart';
import '../core/app_settings.dart';
import '../services/app_lock.dart';
import '../widgets/desktop_title_bar.dart';
import 'package:flutter/services.dart';
import '../services/update_service.dart';
import '../widgets/story_ring.dart';
import 'update_page.dart';
import '../services/desktop_notifier.dart';
import '../services/notification_privacy.dart';
import 'settings_page.dart';

const String _kProfilesTable = 'profiles';
const String _kMessagesTable = 'messages';
const int _kMaxPinned = 5;
const Duration _kMinReloadGap = Duration(milliseconds: 2500);

/// Bellekte tutulan liste önbelleği. Diske yazılmaz.
class ChatListCache {
  ChatListCache._();
  static final ChatListCache instance = ChatListCache._();

  List<Map<String, dynamic>>? conversations;
  String? userId;
}

class ChatListPage extends ConsumerStatefulWidget {
  const ChatListPage({super.key});

  @override
  ConsumerState<ChatListPage> createState() => _ChatListPageState();
}

/// Masaüstü klavye kısayolları
class _SearchIntent extends Intent {
  const _SearchIntent();
}

class _NewChatIntent extends Intent {
  const _NewChatIntent();
}

class _SettingsIntent extends Intent {
  const _SettingsIntent();
}

class _CloseChatIntent extends Intent {
  const _CloseChatIntent();
}

class _HelpIntent extends Intent {
  const _HelpIntent();
}

class _NextChatIntent extends Intent {
  final int step; // +1 aşağı, -1 yukarı
  const _NextChatIntent(this.step);
}

class _OpenNthIntent extends Intent {
  final int n; // 1-based
  const _OpenNthIntent(this.n);
}

class _NewGroupIntent extends Intent {
  const _NewGroupIntent();
}

class _LockIntent extends Intent {
  const _LockIntent();
}

class _MarkUnreadIntent extends Intent {
  const _MarkUnreadIntent();
}

class _ArchiveSelIntent extends Intent {
  const _ArchiveSelIntent();
}

class _PinSelIntent extends Intent {
  const _PinSelIntent();
}

class _MuteSelIntent extends Intent {
  const _MuteSelIntent();
}

class _BlockSelIntent extends Intent {
  const _BlockSelIntent();
}

class _ZoomIntent extends Intent {
  final double delta; // 0 = sıfırla
  const _ZoomIntent(this.delta);
}

class _TabIntent extends Intent {
  final int index;
  const _TabIntent(this.index);
}

const Map<ShortcutActivator, Intent> kDesktopShortcuts = {
  // Arama ve yeni sohbet
  SingleActivator(LogicalKeyboardKey.keyK, control: true): _SearchIntent(),
  SingleActivator(LogicalKeyboardKey.keyK, alt: true): _SearchIntent(),
  SingleActivator(LogicalKeyboardKey.keyN, control: true): _NewChatIntent(),
  SingleActivator(LogicalKeyboardKey.keyN, alt: true): _NewChatIntent(),
  SingleActivator(LogicalKeyboardKey.keyN, control: true, shift: true): _NewGroupIntent(),
  // Ayarlar, yardım, kapat
  SingleActivator(LogicalKeyboardKey.comma, control: true): _SettingsIntent(),
  SingleActivator(LogicalKeyboardKey.keyS, alt: true): _SettingsIntent(),
  SingleActivator(LogicalKeyboardKey.keyL, alt: true): _LockIntent(),
  SingleActivator(LogicalKeyboardKey.keyU, control: true, shift: true): _MarkUnreadIntent(),
  SingleActivator(LogicalKeyboardKey.keyW, control: true): _CloseChatIntent(),
  SingleActivator(LogicalKeyboardKey.escape): _CloseChatIntent(),
  SingleActivator(LogicalKeyboardKey.slash, control: true): _HelpIntent(),
  SingleActivator(LogicalKeyboardKey.f1): _HelpIntent(),
  // Sohbetler arasında gezinme
  SingleActivator(LogicalKeyboardKey.bracketRight, control: true): _NextChatIntent(1),
  SingleActivator(LogicalKeyboardKey.pageDown, control: true): _NextChatIntent(1),
  SingleActivator(LogicalKeyboardKey.pageUp, control: true): _NextChatIntent(-1),
  SingleActivator(LogicalKeyboardKey.bracketLeft, control: true): _NextChatIntent(-1),
  SingleActivator(LogicalKeyboardKey.arrowDown, control: true): _NextChatIntent(1),
  SingleActivator(LogicalKeyboardKey.arrowUp, control: true): _NextChatIntent(-1),
  SingleActivator(LogicalKeyboardKey.digit1, control: true): _OpenNthIntent(1),
  SingleActivator(LogicalKeyboardKey.digit2, control: true): _OpenNthIntent(2),
  SingleActivator(LogicalKeyboardKey.digit3, control: true): _OpenNthIntent(3),
  SingleActivator(LogicalKeyboardKey.digit4, control: true): _OpenNthIntent(4),
  SingleActivator(LogicalKeyboardKey.digit5, control: true): _OpenNthIntent(5),
  SingleActivator(LogicalKeyboardKey.digit6, control: true): _OpenNthIntent(6),
  SingleActivator(LogicalKeyboardKey.digit7, control: true): _OpenNthIntent(7),
  SingleActivator(LogicalKeyboardKey.digit8, control: true): _OpenNthIntent(8),
  SingleActivator(LogicalKeyboardKey.digit9, control: true): _OpenNthIntent(9),
  // Seçili sohbet işlemleri
  SingleActivator(LogicalKeyboardKey.keyA, control: true, shift: true): _ArchiveSelIntent(),
  SingleActivator(LogicalKeyboardKey.keyP, control: true, shift: true): _PinSelIntent(),
  SingleActivator(LogicalKeyboardKey.keyM, control: true, shift: true): _MuteSelIntent(),
  SingleActivator(LogicalKeyboardKey.keyB, control: true, shift: true): _BlockSelIntent(),
  // Sekmeler: Alt + 1..5
  SingleActivator(LogicalKeyboardKey.digit1, alt: true): _TabIntent(0),
  SingleActivator(LogicalKeyboardKey.digit2, alt: true): _TabIntent(1),
  SingleActivator(LogicalKeyboardKey.digit3, alt: true): _TabIntent(2),
  SingleActivator(LogicalKeyboardKey.digit4, alt: true): _TabIntent(3),
  SingleActivator(LogicalKeyboardKey.digit5, alt: true): _TabIntent(4),
  // Yakınlaştırma (yazı boyutu)
  SingleActivator(LogicalKeyboardKey.equal, control: true): _ZoomIntent(0.1),
  SingleActivator(LogicalKeyboardKey.numpadAdd, control: true): _ZoomIntent(0.1),
  SingleActivator(LogicalKeyboardKey.numpadSubtract, control: true): _ZoomIntent(-0.1),
  SingleActivator(LogicalKeyboardKey.minus, control: true): _ZoomIntent(-0.1),
  SingleActivator(LogicalKeyboardKey.digit0, control: true): _ZoomIntent(0),
};

/// Sürekli dönen senkronizasyon simgesi (sync)
class _SpinningIcon extends StatefulWidget {
  final Color color;
  const _SpinningIcon({required this.color});

  @override
  State<_SpinningIcon> createState() => _SpinningIconState();
}

class _SpinningIconState extends State<_SpinningIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _ctl,
      child: Icon(AppIcons.refreshCw, size: 16, color: widget.color),
    );
  }
}

class _ChatListPageState extends ConsumerState<ChatListPage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final _service = SupabaseService();
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  late final AnimationController _pulse;

  // Ham veri
  List<Map<String, dynamic>> _all = [];
  Set<String> _pinnedIds = {};
  Set<String> _archivedIds = {};
  Set<String> _lockedIds = {};

  // Türetilmiş veri (yalnızca _rebuildView içinde hesaplanır)
  List<Map<String, dynamic>> _view = [];
  int _unreadDirect = 0;
  int _unreadGroups = 0;

  // Arama metni sağlayıcıda (data_providers.dart); aşağıdakiler ona köprü
  String get _query => ref.read(chatSearchQueryProvider);
  set _query(String v) => ref.read(chatSearchQueryProvider.notifier).state = v;
  // Sohbet filtresi: all | unread | groups | direct | online
  String _filter = 'all';
  bool _loading = true;
  bool _syncing = false;
  bool _updateChecked = false;
  String? _error;
  int _currentIndex = 0; // 0 Sohbetler, 1 Durum, 2 Arşiv, 3 Ayarlar, 4 Pass, 5 Notebook

  RealtimeChannel? _channel;
  Timer? _reloadTimer;
  Timer? _gameTimer; // Windows: oyun algılama
  String? _autoGame; // otomatik algılanıp başlatılan oyun (elle ayarlananı ezmez)
  DateTime? _lastReloadAt;
  bool _loadInFlight = false;
  bool _loadQueued = false;

  String? get _uid =>
      _service.currentUser?.id ?? Supabase.instance.client.auth.currentUser?.id;
  String get _pinKey => 'chatlist_pinned_${_uid ?? 'anon'}';
  String get _archiveKey => 'chatlist_archived_${_uid ?? 'anon'}';

  /// Seçili sohbetin kimliği ve kaydı
  Map<String, dynamic>? _selectedItem() {
    final id = DesktopSelection.current.value?.conversationId;
    if (id == null) return null;
    for (final it in _all) {
      if (it['conversation_id']?.toString() == id) return it;
    }
    return null;
  }

  void _withSelected(void Function(String id) action) {
    final it = _selectedItem();
    if (it == null) {
      _snack('Önce bir sohbet seçin');
      return;
    }
    action(it['conversation_id'].toString());
  }

  /// n. sohbeti (listedeki sıraya göre, 1 tabanlı) açar
  void _openNth(int n) {
    if (n < 1 || n > _view.length) return;
    final item = _view[n - 1];
    if (item['is_group'] == true) {
      _openGroup(item);
    } else {
      _openChat(item, item['other_user']);
    }
  }

  /// Sohbeti okunmadı olarak işaretler (rozet görünür), listeyi yeniler
  Future<void> _markUnread(String id) async {
    try {
      await Supabase.instance.client.rpc('mark_conversation_unread', params: {'p_conv': id});
      await _load();
      _snack('Sohbet okunmadı olarak işaretlendi');
    } catch (e) {
      _snack('Hata: $e', isError: true);
    }
  }

  /// Seçili sohbeti sessize alır (bildirimler kapanır)
  Future<void> _muteSelected(String id) async {
    try {
      await _service.setMuted(id, true);
      _snack('Sohbet sessize alındı');
    } catch (e) {
      _snack('Hata: $e', isError: true);
    }
  }

  /// Seçili birebir sohbetteki kişiyi engeller
  Future<void> _blockSelected() async {
    final it = _selectedItem();
    if (it == null) {
      _snack('Önce bir sohbet seçin');
      return;
    }
    if (it['is_group'] == true) {
      _snack('Gruplar engellenemez');
      return;
    }
    final other = it['other_user'];
    final otherId = other is Map ? other['id']?.toString() : null;
    if (otherId == null) return;
    try {
      await SafetyService.instance.block(otherId);
      _snack('Kişi engellendi');
    } catch (e) {
      _snack('Hata: $e', isError: true);
    }
  }

  /// Yazı boyutunu (yakınlaştırma) ayarlar; 0 ise varsayılana döner
  Future<void> _zoom(double delta) async {
    final cur = AppSettings.instance.fontScale;
    final next = delta == 0 ? 1.0 : (cur + delta).clamp(0.8, 1.5).toDouble();
    await AppSettings.instance.update(() => AppSettings.instance.fontScale = next);
    _snack('Yazı boyutu: %${(next * 100).round()}');
  }

  /// Listedeki sonraki/önceki sohbeti açar (masaüstü seçimi)
  void _stepChat(int step) {
    if (_view.isEmpty || _currentIndex != 0) return;
    final sel = DesktopSelection.current.value?.conversationId;
    var idx = _view.indexWhere((it) => (it['conversation_id']?.toString()) == sel);
    idx = (idx + step) % _view.length;
    if (idx < 0) idx += _view.length;
    final item = _view[idx];
    final isGroup = item['is_group'] == true;
    if (isGroup) {
      _openGroup(item);
    } else {
      _openChat(item, item['other_user']);
    }
  }

  /// Ctrl+/ ile kısayol listesi
  void _showShortcutHelp() {
    final c = context.appColors;
    const rows = [
      ('Ctrl + K  /  Alt + K', 'Sohbet ara'),
      ('Ctrl + N  /  Alt + N', 'Yeni sohbet'),
      ('Ctrl + Shift + N', 'Yeni grup'),
      ('Ctrl + ,  /  Alt + S', 'Ayarlar'),
      ('Ctrl + W  /  Esc', 'Açık sohbeti kapat'),
      ('Ctrl + [  /  Ctrl + ]  /  Ctrl + PgUp / PgDn', 'Önceki / sonraki sohbet'),
      ('Ctrl + 1 … 9', 'Listedeki n. sohbeti aç'),
      ('Alt + 1 … 5', 'Sekmeler: Sohbetler, Durum, Meet, Arşiv, Ayarlar'),
      ('Ctrl + Shift + A', 'Seçili sohbeti arşivle'),
      ('Ctrl + Shift + P', 'Seçili sohbeti sabitle'),
      ('Ctrl + Shift + M', 'Seçili sohbeti sessize al'),
      ('Ctrl + Shift + B', 'Seçili kişiyi engelle'),
      ('Ctrl + =  /  Ctrl + -  /  Ctrl + 0', 'Yakınlaştır / uzaklaştır / sıfırla'),
      ('Ctrl + /', 'Bu listeyi göster'),
      ('Sohbette: Ctrl + F  /  Ctrl + Shift + F', 'Mesajlarda ara'),
      ('Sohbette: Ctrl + E  /  Alt + E', 'Emoji paneli'),
      ('Sohbette: Alt + T', 'Çıkartma paneli'),
      ('Sohbette: Alt + G', 'GIF paneli'),
      ('Sohbette: Alt + A', 'Ek menüsü'),
      ('Sohbette: Alt + R', 'Son gelen mesajı yanıtla'),
      ('Sohbette: Alt + D', 'Son mesajı ilet'),
      ('Sohbette: Ctrl + ↑', 'Son mesajımı düzenle'),
      ('Sohbette: Alt + I', 'Sohbet bilgisi'),
      ('Sohbette: Enter / Shift + Enter', 'Gönder / yeni satır'),
    ];
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('Klavye kısayolları', style: TextStyle(color: c.textPrimary)),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: c.surfaceVariant,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: c.border),
                        ),
                        child: Text(r.$1,
                            style: TextStyle(color: c.textPrimary, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(r.$2, style: TextStyle(color: c.textSecondary, fontSize: 13)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
        ],
      ),
    );
  }

  /// Uygulama açılışında (oturum kapalı değilken) bir kez yeni sürüm kontrolü.
  /// Yeni sürüm varsa güncelleme ekranı tam ekran açılır.
  Future<void> _checkUpdateOnStart() async {
    if (_updateChecked || !mounted) return;
    _updateChecked = true;
    try {
      final info = await UpdateService.instance.checkForUpdate();
      if (info != null && mounted) {
        await Navigator.of(context).push(MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => UpdatePage(info: info),
        ));
      }
    } catch (_) {
      // Açılışta güncelleme kontrolü sessizce geçilir
    }
  }

  // ==========================================
  // YAŞAM DÖNGÜSÜ
  // ==========================================
  @override
  void initState() {
    super.initState();
    // Yeni oturum kontrolü (ilk açılışta bir kez, sessizce)
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkSessions());
    if (Platform.isWindows) {
      _tickGame();
      _gameTimer = Timer.periodic(const Duration(seconds: 60), (_) => _tickGame());
    }
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkUpdateOnStart();
      StoryRings.refresh();
    });

    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);

    _searchFocus.addListener(() {
      if (mounted) setState(() {});
    });

    _service.setPresence(true);
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final cache = ChatListCache.instance;
    if (cache.conversations != null && cache.userId == _uid) {
      _all = cache.conversations!;
      _loading = false;
      if (mounted) setState(_rebuildView);
    }

    if (_all.isEmpty && _uid != null) {
      final persisted = await LocalCache.loadChatList(_uid!);
      if (persisted.isNotEmpty && mounted) {
        _all = persisted;
        _loading = false;
        setState(_rebuildView);
      }
    }

    await _loadPrefs();
    _lockedIds = await ChatLock.instance.lockedIds();
    _subscribeRealtime();
    await _load(silent: _all.isNotEmpty);
  }

  @override
  void dispose() {
    _gameTimer?.cancel();
    _persistTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _reloadTimer?.cancel();
    final ch = _channel;
    if (ch != null) Supabase.instance.client.removeChannel(ch);
    _pulse.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _service.setPresence(true);
      _scheduleReload();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _service.setPresence(false);
    }
  }

  // ==========================================
  // KALICI AYARLAR (sabitlenen / arşivlenen)
  // ==========================================
  /// Windows: çalışan oyunu bulup etkinliği günceller. Bitince yalnızca kendi başlattığını temizler.
  Future<void> _tickGame() async {
    if (!mounted || !AppSettings.instance.gameAutoDetect) return;
    try {
      final found = await GameDetector.detect();
      final current = ref.read(myProfileProvider).valueOrNull?.gameName;
      final svc = SupabaseService();
      if (found != null && found != current) {
        await svc.setGameActivity(found);
        _autoGame = found;
        ref.invalidate(myProfileProvider);
      } else if (found == null && _autoGame != null && current == _autoGame) {
        await svc.setGameActivity(null);
        _autoGame = null;
        ref.invalidate(myProfileProvider);
      }
    } catch (_) {}
  }

  /// Oturum listesini alıp yeni oturum uyarısını kontrol eder
  Future<void> _checkSessions() async {
    try {
      final list = await ref.read(mySessionsProvider.future);
      await SessionAlerts.check(list);
    } catch (_) {}
  }

  Future<void> _loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _pinnedIds = (prefs.getStringList(_pinKey) ?? <String>[]).toSet();
      _archivedIds = (prefs.getStringList(_archiveKey) ?? <String>[]).toSet();
    } catch (_) {}
  }

  Future<void> _savePrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_pinKey, _pinnedIds.toList());
      await prefs.setStringList(_archiveKey, _archivedIds.toList());
    } catch (_) {}
  }

  // ==========================================
  // CANLI GÜNCELLEME
  // ==========================================
  void _subscribeRealtime() {
    final uid = _uid;
    if (uid == null) return;
    try {
      _channel = Supabase.instance.client
          .channel('chat_list_$uid')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: _kMessagesTable,
            callback: _onMessageChange,
          )
          .subscribe();
    } catch (_) {
      // Canlı dinleme kurulamazsa sayfa çekerek yenilenir
    }
  }

  void _onMessageChange(PostgresChangePayload payload) {
    if (!mounted) return;
    if (payload.eventType == PostgresChangeEvent.insert) {
      unawaited(_desktopNotifyIfNeeded(payload.newRecord));
      // Şifreli mesajlar yerel olarak uygulanamaz (içerik çözülmeli): tam yenileme
      if (payload.newRecord['enc'] == null && _applyInsert(payload.newRecord)) return; // bildirim: sunucu push'u gönderir
    }
    _scheduleReload();
  }

  /// Arka planda ve açık olmayan bir sohbetten gelen mesajı bildirir.
  void _notifyIfNeeded(Map<String, dynamic> rec) {
    final convId = rec['conversation_id']?.toString();
    if (convId == null || rec['sender_id']?.toString() == _uid) return;
    if (!AppState().shouldShowNotification(convId)) return;
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      return; // ön plandayken liste zaten güncelleniyor
    }

    Map<String, dynamic>? conv;
    for (final c in _all) {
      if (_idOf(c) == convId) {
        conv = c;
        break;
      }
    }
    final name = (conv?['other_user']?['username'] ?? 'Yeni mesaj').toString();

    final type = (rec['type'] ?? 'text').toString();
    final String body;
    if (rec['is_deleted'] == true) {
      body = 'Bu mesaj silindi';
    } else {
      switch (type) {
        case 'image':
          body = 'Fotoğraf';
          break;
        case 'video':
          body = 'Video';
          break;
        case 'audio':
        case 'voice':
          body = 'Sesli mesaj';
          break;
        case 'file':
          body = 'Dosya';
          break;
        case 'gif':
          body = 'GIF';
          break;
        default:
          body = (rec['content'] ?? '').toString();
      }
    }

    NotificationService().showMessage(
      key: rec['id'].toString(),
      title: name,
      body: body,
      payload: convId,
    );
  }

  /// Masaüstünde, açık olmayan bir sohbetten gelen mesaj için yerel bildirim gösterir.
  Future<void> _desktopNotifyIfNeeded(Map<String, dynamic> rec) async {
    if (!DesktopNotifier.isDesktop) return;
    final convId = rec['conversation_id']?.toString();
    if (convId == null || rec['sender_id']?.toString() == _uid) return;
    if (!AppState().shouldShowNotification(convId)) return;
    try {
      if (await _service.getMuted(convId)) return;
    } catch (_) {}

    Map<String, dynamic>? conv;
    for (final c in _all) {
      if (_idOf(c) == convId) {
        conv = c;
        break;
      }
    }
    final isGroup = conv?['is_group'] == true;
    final title = (isGroup
            ? (conv?['group_name'] ?? 'Grup')
            : (conv?['other_user']?['username'] ?? 'Yeni mesaj'))
        .toString();

    final body = NotificationPrivacy.hidePreview
        ? 'Yeni mesaj'
        : _recordPreview(rec);
    await DesktopNotifier.show(
        title: NotificationPrivacy.hidePreview ? 'Gettic' : title, body: body);
  }

  String _recordPreview(Map<String, dynamic> rec) {
    if (rec['is_deleted'] == true) return 'Bu mesaj silindi';
    if (rec['enc'] != null) return 'Yeni mesaj';
    switch ((rec['type'] ?? 'text').toString()) {
      case 'image':
        return 'Fotoğraf';
      case 'video':
        return 'Video';
      case 'audio':
      case 'voice':
        return 'Sesli mesaj';
      case 'file':
        return 'Dosya';
      case 'gif':
        return 'GIF';
      default:
        return (rec['content'] ?? '').toString();
    }
  }

  /// Yeni mesajı ağa gitmeden listeye uygular.
  /// Liste dışında kalan (yeni) bir sohbetse false döner, tam yenileme yapılır.
  bool _applyInsert(Map<String, dynamic> rec) {
    final convId = rec['conversation_id']?.toString();
    if (convId == null) return false;

    final idx = _all.indexWhere((c) => _idOf(c) == convId);
    if (idx == -1) return false;

    final old = _all[idx];
    final isMine = rec['sender_id']?.toString() == _uid;
    final isOpen = !AppState().shouldShowNotification(convId);
    final oldUnread = (old['unread_count'] as int?) ?? 0;

    final updated = Map<String, dynamic>.from(old)
      ..['last_message'] = {
        'content': rec['content'],
        'type': rec['type'] ?? 'text',
        'created_at': rec['created_at'],
        'sender_id': rec['sender_id'],
        'is_deleted': rec['is_deleted'] ?? false,
      }
      ..['unread_count'] = (!isMine && !isOpen) ? oldUnread + 1 : oldUnread;

    final next = List<Map<String, dynamic>>.from(_all);
    next[idx] = updated;
    _all = next;
    ChatListCache.instance.conversations = _all;

    if (mounted) setState(_rebuildView);
    return true;
  }

  /// Tam yenilemeyi en fazla [_kMinReloadGap] aralıkla yapar.
  void _scheduleReload() {
    final last = _lastReloadAt;
    final wait = last == null
        ? Duration.zero
        : _kMinReloadGap - DateTime.now().difference(last);
    if (wait <= Duration.zero) {
      _load(silent: true);
      return;
    }
    _reloadTimer ??= Timer(wait, () {
      _reloadTimer = null;
      _load(silent: true);
    });
  }

  // ==========================================
  // VERİ
  // ==========================================
  String _idOf(Map<String, dynamic> c) => c['conversation_id'].toString();

  Future<void> _load({bool silent = false, bool toastOnError = false}) async {
    if (_loadInFlight) {
      _loadQueued = true;
      return;
    }
    _loadInFlight = true;
    if (mounted) setState(() => _syncing = true);

    if (!silent && mounted && _all.isEmpty) {
      setState(() => _loading = true);
    }

    try {
      // Veri sağlayıcıdan (data_providers.dart) yenilenir; önbellek ve kuyruk mantığı aynı
      final data = await ref.refresh(chatConversationsProvider.future);
      _lastReloadAt = DateTime.now();
      if (!mounted) return;

      _pruneMissingIds(data);
      ChatListCache.instance.conversations = data;
      ChatListCache.instance.userId = _uid;
      if (_uid != null) LocalCache.saveChatList(_uid!, data);

      setState(() {
        _all = data;
        _loading = false;
        _error = null;
        _rebuildView();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_all.isEmpty) _error = e.toString();
      });
      if (toastOnError) _snack('Yenilenemedi: $e', isError: true);
    } finally {
      _loadInFlight = false;
      if (mounted) setState(() => _syncing = false);
      if (_loadQueued) {
        _loadQueued = false;
        _scheduleReload();
      }
    }
  }

  /// Silinmiş sohbetlerin kalıntı işaretlerini temizler.
  void _pruneMissingIds(List<Map<String, dynamic>> data) {
    if (data.isEmpty) return;
    final ids = data.map(_idOf).toSet();
    final beforeP = _pinnedIds.length;
    final beforeA = _archivedIds.length;
    _pinnedIds.removeWhere((id) => !ids.contains(id));
    _archivedIds.removeWhere((id) => !ids.contains(id));
    if (beforeP != _pinnedIds.length || beforeA != _archivedIds.length) {
      _savePrefs();
    }
  }

  /// Görünen listeyi ve sayaçları hesaplar. Yalnızca veri değişince çağrılmalı
  /// (setState(_rebuildView) ile). build içinde çağrılmaz.
  /// Sohbet listesini yerel önbelleğe yazar (kısa gecikmeyle, art arda değişikliklerde tek yazım)
  Timer? _persistTimer;

  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 400), () {
      final uid = _uid;
      if (uid != null && _all.isNotEmpty) LocalCache.saveChatList(uid, _all);
    });
  }

  /// Seçili filtreye uyan sohbet mi?
  bool _matchesFilter(Map<String, dynamic> conv, bool isGroup, int unread) {
    switch (_filter) {
      case 'unread':
        return unread > 0;
      case 'groups':
        return isGroup;
      case 'direct':
        return !isGroup;
      case 'online':
        final o = conv['other_user'];
        return !isGroup &&
            o is Map &&
            o['status'] == 'online' &&
            (o['show_online_status'] ?? true) == true;
      default:
        return true;
    }
  }

  /// Filtre çipleri (yatay kaydırılır)
  Widget _buildFilterChips(AppColors c) {
    const items = [
      ('all', 'Tümü'),
      ('unread', 'Okunmamış'),
      ('groups', 'Gruplar'),
      ('direct', 'Birebir'),
      ('online', 'Çevrimiçi'),
    ];
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s20),
        children: [
          for (final (key, label) in items)
            Padding(
              padding: const EdgeInsets.only(right: AppSpace.s8),
              child: ChoiceChip(
                label: Text(label),
                selected: _filter == key,
                onSelected: (_) => setState(() {
                  _filter = key;
                  _rebuildView();
                }),
                selectedColor: c.primary,
                backgroundColor: c.surface,
                labelStyle: TextStyle(
                  color: _filter == key ? Colors.white : c.textSecondary,
                  fontWeight: FontWeight.w600,
                  fontSize: AppFont.f13,
                ),
                side: BorderSide(color: c.border),
                showCheckmark: false,
              ),
            ),
        ],
      ),
    );
  }

  void _rebuildView() {
    _schedulePersist();
    final q = _query.trim().toLowerCase();
    final showArchive = _currentIndex == 2;

    var direct = 0;
    var groups = 0;
    final list = <Map<String, dynamic>>[];

    for (final c in _all) {
      final id = _idOf(c);
      final archived = _archivedIds.contains(id);
      final isGroup = c['is_group'] == true;
      final unread = (c['unread_count'] as int?) ?? 0;

      if (!archived) {
        if (isGroup) {
          groups += unread;
        } else {
          direct += unread;
        }
      }

      if (archived != showArchive) continue;

      if (q.isNotEmpty) {
        final name =
            (c['other_user']?['username'] ?? '').toString().toLowerCase();
        final last =
            (c['last_message']?['content'] ?? '').toString().toLowerCase();
        if (!name.contains(q) && !last.contains(q)) continue;
      }
      if (!_matchesFilter(c, isGroup, unread)) continue;
      list.add(c);
    }

    list.sort((a, b) {
      // Önce gruplar, sonra birebir sohbetler
      final aGroup = a['is_group'] == true;
      final bGroup = b['is_group'] == true;
      if (aGroup != bGroup) return aGroup ? -1 : 1;
      final aPinned = _pinnedIds.contains(_idOf(a));
      final bPinned = _pinnedIds.contains(_idOf(b));
      if (aPinned != bPinned) return aPinned ? -1 : 1;
      final aTime = (a['last_message']?['created_at'] ?? '').toString();
      final bTime = (b['last_message']?['created_at'] ?? '').toString();
      return bTime.compareTo(aTime);
    });

    _view = list;
    _unreadDirect = direct;
    _unreadGroups = groups;
  }

  // ==========================================
  // EYLEMLER
  // ==========================================
  Future<void> _newChat() async {
    final result = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const UserSearchSheet(),
    );
    if (!mounted || result == null) return;
    if (result == 'group') {
      await _newGroup();
      return;
    }
    if (result is! Profile) return;
    final user = result;

    try {
      final convId = await _service.createConversation(user.id);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatRoomPage(conversationId: convId, otherUser: user),
        ),
      ).then((_) => _scheduleReload());
    } catch (e) {
      _snack('Sohbet başlatılamadı: $e', isError: true);
    }
  }

  /// Yeni grup oluşturma ekranını açar. Dönünce listeyi yeniler.
  Future<void> _newGroup() async {
    final convId = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const NewGroupPage()),
    );
    if (!mounted) return;
    if (convId != null) {
      _snack('Grup oluşturuldu');
    }
    _scheduleReload();
  }

  Future<void> _openChat(Map<String, dynamic> item, dynamic otherUser) async {
    final id = _idOf(item);
    // Kilitli sohbetse önce PIN iste
    final unlocked = await ChatLock.instance.ensureUnlocked(context, id);
    if (!unlocked || !mounted) return;
    if (isWideLayout(context)) {
      DesktopSelection.open(DesktopChat(
        conversationId: item['conversation_id'].toString(),
        otherUser: Profile.fromJson(Map<String, dynamic>.from(otherUser)),
      ));
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatRoomPage(
          conversationId: item['conversation_id'],
          otherUser: Profile.fromJson(Map<String, dynamic>.from(otherUser)),
        ),
      ),
    ).then((_) {
      // Sohbetten dönünce sayacı hemen sıfırla, sonra sunucudan doğrula
      if (!mounted) return;
      setState(() {
        _all = _all.map((c) {
          if (_idOf(c) != id) return c;
          return Map<String, dynamic>.from(c)..['unread_count'] = 0;
        }).toList();
        _rebuildView();
      });
      ChatListCache.instance.conversations = _all;
      _scheduleReload();
    });
  }

  /// Grup sohbetini açar (kilit kontrolüyle).
  Future<void> _openGroup(Map<String, dynamic> item) async {
    final id = _idOf(item);
    final unlocked = await ChatLock.instance.ensureUnlocked(context, id);
    if (!unlocked || !mounted) return;
    final name = (item['group_name'] ?? 'Grup').toString();
    if (isWideLayout(context)) {
      DesktopSelection.open(DesktopChat(
        conversationId: id,
        otherUser: Profile(id: id, username: name),
        isGroup: true,
        groupName: name,
        groupCreatedBy: item['created_by']?.toString(),
      ));
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatRoomPage(
          conversationId: id,
          otherUser: Profile(id: id, username: name),
          isGroup: true,
          groupName: name,
          groupCreatedBy: item['created_by']?.toString(),
        ),
      ),
    ).then((_) => _scheduleReload());
  }

  /// Sohbeti kilitler/kilidini açar. İlk kilitte PIN oluşturulur.
  Future<void> _toggleChatLock(Map<String, dynamic> conv) async {
    final id = _idOf(conv);
    final locked = _lockedIds.contains(id);
    if (locked) {
      final ok = await ChatLock.instance.askPin(context);
      if (!ok || !mounted) return;
      await ChatLock.instance.setLocked(id, false);
      setState(() => _lockedIds.remove(id));
      _snack('Sohbet kilidi kaldırıldı');
    } else {
      if (!await ChatLock.instance.hasPin()) {
        final created = await ChatLock.instance.createPin(context);
        if (!created || !mounted) return;
      }
      await ChatLock.instance.setLocked(id, true);
      if (!mounted) return;
      setState(() => _lockedIds.add(id));
      _snack('Sohbet kilitlendi');
    }
    setState(_rebuildView);
  }

  void _togglePin(String id) {
    final pinned = _pinnedIds.contains(id);
    if (!pinned && _pinnedIds.length >= _kMaxPinned) {
      _snack('En fazla $_kMaxPinned sohbet sabitleyebilirsin', isError: true);
      return;
    }
    setState(() {
      if (pinned) {
        _pinnedIds.remove(id);
      } else {
        _pinnedIds.add(id);
      }
      _rebuildView();
    });
    _savePrefs();
    _snack(pinned ? 'Sabitleme kaldırıldı' : 'Sohbet sabitlendi');
  }

  void _toggleArchive(String id) {
    final wasArchived = _archivedIds.contains(id);
    setState(() {
      if (wasArchived) {
        _archivedIds.remove(id);
      } else {
        _archivedIds.add(id);
        _pinnedIds.remove(id);
      }
      _rebuildView();
    });
    _savePrefs();
    _snack(
      wasArchived ? 'Sohbet arşivden çıkarıldı' : 'Sohbet arşivlendi',
      actionLabel: 'Geri al',
      onAction: () => _toggleArchive(id),
    );
  }

  Future<void> _markConversationRead(Map<String, dynamic> conv) async {
    final id = _idOf(conv);
    setState(() {
      final next = Map<String, dynamic>.from(conv)..['unread_count'] = 0;
      _all = _all.map((c) => _idOf(c) == id ? next : c).toList();
      _rebuildView();
    });
    await _service.markConversationRead(id);
    _snack('Okundu olarak işaretlendi');
    _scheduleReload();
  }

  Future<void> _confirmDelete(Map<String, dynamic> conv) async {
    final c = context.appColors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('Sohbeti sil', style: TextStyle(color: c.textPrimary)),
        content: Text(
          'Bu sohbeti silmek istediğine emin misin? Bu işlem geri alınamaz.',
          style: TextStyle(color: c.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('İptal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Sil', style: TextStyle(color: c.danger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    try {
      final id = _idOf(conv);
      await _service.deleteConversation(conv['conversation_id']);
      _pinnedIds.remove(id);
      _archivedIds.remove(id);
      _savePrefs();
      setState(() {
        _all = _all.where((c) => _idOf(c) != id).toList();
        _rebuildView();
      });
      ChatListCache.instance.conversations = _all;
      _snack('Sohbet silindi');
    } catch (e) {
      _snack('Hata: $e', isError: true);
    }
  }

  void _showConversationMenu(Map<String, dynamic> conv) {
    final c = context.appColors;
    final id = _idOf(conv);
    final isPinned = _pinnedIds.contains(id);
    final isArchived = _archivedIds.contains(id);
    final unread = (conv['unread_count'] as int?) ?? 0;
    final name = (conv['other_user']?['username'] ?? '').toString();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: AppSpace.s12),
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: AppR.r2,
              ),
            ),
            if (name.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: c.textSecondary,
                        fontSize: AppFont.f13,
                        fontWeight: FontWeight.w600)),
              ),
            if (!isArchived)
              ListTile(
                leading: Icon(
                  isPinned ? AppIcons.pin : AppIcons.pin,
                  color: c.primary,
                ),
                title: Text(
                    isPinned ? 'Sabitlemeyi kaldır' : 'Sohbeti sabitle',
                    style: TextStyle(color: c.textPrimary)),
                onTap: () {
                  Navigator.pop(ctx);
                  _togglePin(id);
                },
              ),
            ListTile(
              leading: Icon(AppIcons.bellOff, color: c.textSecondary),
              title: Text('Bildirimleri sessize al', style: TextStyle(color: c.textPrimary)),
              onTap: () async {
                Navigator.pop(ctx);
                try {
                  await _service.setMuted(id, true);
                  if (mounted) AppToast.show(context, 'Bu sohbet sessize alındı');
                } catch (e) {
                  if (mounted) AppToast.show(context, 'Hata: $e', isError: true);
                }
              },
            ),
            ListTile(
              leading: Icon(AppIcons.bell, color: c.textSecondary),
              title: Text('Bildirimleri aç', style: TextStyle(color: c.textPrimary)),
              onTap: () async {
                Navigator.pop(ctx);
                try {
                  await _service.setMuted(id, false);
                  if (mounted) AppToast.show(context, 'Bildirimler açıldı');
                } catch (e) {
                  if (mounted) AppToast.show(context, 'Hata: $e', isError: true);
                }
              },
            ),
            if (unread > 0)
              ListTile(
                leading: Icon(AppIcons.checkCheck, color: c.online),
                title: Text('Okundu olarak işaretle',
                    style: TextStyle(color: c.textPrimary)),
                onTap: () {
                  Navigator.pop(ctx);
                  _markConversationRead(conv);
                },
              ),
            ListTile(
              leading: Icon(
                _lockedIds.contains(id) ? AppIcons.lockOpen : AppIcons.lock,
                color: c.primary,
              ),
              title: Text(
                  _lockedIds.contains(id)
                      ? 'Sohbet kilidini kaldır'
                      : 'Sohbeti kilitle',
                  style: TextStyle(color: c.textPrimary)),
              onTap: () {
                Navigator.pop(ctx);
                _toggleChatLock(conv);
              },
            ),
            ListTile(
              leading: Icon(
                isArchived ? AppIcons.archiveRestore : AppIcons.archive,
                color: Colors.orange,
              ),
              title: Text(isArchived ? 'Arşivden çıkar' : 'Arşivle',
                  style: TextStyle(color: c.textPrimary)),
              onTap: () {
                Navigator.pop(ctx);
                _toggleArchive(id);
              },
            ),
            ListTile(
              leading: Icon(AppIcons.trash2, color: c.danger),
              title: Text('Sohbeti sil', style: TextStyle(color: c.danger)),
              onTap: () {
                Navigator.pop(ctx);
                _confirmDelete(conv);
              },
            ),
            const SizedBox(height: AppSpace.s8),
          ],
        ),
      ),
    );
  }

  void _snack(String msg,
      {bool isError = false, String? actionLabel, VoidCallback? onAction}) {
    if (!mounted) return;
    final c = context.appColors;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: isError ? c.danger : c.primary,
        behavior: SnackBarBehavior.floating,
        action: (actionLabel != null && onAction != null)
            ? SnackBarAction(
                label: actionLabel,
                textColor: Colors.white,
                onPressed: onAction,
              )
            : null,
      ));
  }

  // ==========================================
  // UI
  // ==========================================
  @override
  Widget build(BuildContext context) {
    ref.watch(chatSearchQueryProvider); // arama değişince listeyi yenile
    if (_currentIndex == 3 && !isWideLayout(context)) {
      return SettingsPage(
        onBack: () => setState(() {
          _currentIndex = 0;
          _rebuildView();
        }),
      );
    }

    final c = context.appColors;
    final archive = _currentIndex == 2;

    return Shortcuts(
      shortcuts: isDesktopShell ? kDesktopShortcuts : const {},
      child: Actions(
        actions: {
          _SearchIntent: CallbackAction<_SearchIntent>(onInvoke: (_) {
            if (_currentIndex != 0) setState(() { _currentIndex = 0; _rebuildView(); });
            _searchFocus.requestFocus();
            return null;
          }),
          _NewChatIntent: CallbackAction<_NewChatIntent>(onInvoke: (_) {
            _newChat();
            return null;
          }),
          _SettingsIntent: CallbackAction<_SettingsIntent>(onInvoke: (_) {
            setState(() { _currentIndex = 3; _rebuildView(); });
            return null;
          }),
          _CloseChatIntent: CallbackAction<_CloseChatIntent>(onInvoke: (_) {
            DesktopSelection.clear();
            return null;
          }),
          _HelpIntent: CallbackAction<_HelpIntent>(onInvoke: (_) {
            _showShortcutHelp();
            return null;
          }),
          _OpenNthIntent: CallbackAction<_OpenNthIntent>(onInvoke: (intent) {
            _openNth((intent as _OpenNthIntent).n);
            return null;
          }),
          _LockIntent: CallbackAction<_LockIntent>(onInvoke: (_) {
            AppLock.instance.lockNow(context);
            return null;
          }),
          _MarkUnreadIntent: CallbackAction<_MarkUnreadIntent>(onInvoke: (_) {
            _withSelected((id) => _markUnread(id));
            return null;
          }),
          _NewGroupIntent: CallbackAction<_NewGroupIntent>(onInvoke: (_) {
            _newGroup();
            return null;
          }),
          _ArchiveSelIntent: CallbackAction<_ArchiveSelIntent>(onInvoke: (_) {
            _withSelected((id) => _toggleArchive(id));
            return null;
          }),
          _PinSelIntent: CallbackAction<_PinSelIntent>(onInvoke: (_) {
            _withSelected((id) => _togglePin(id));
            return null;
          }),
          _MuteSelIntent: CallbackAction<_MuteSelIntent>(onInvoke: (_) {
            _withSelected((id) => _muteSelected(id));
            return null;
          }),
          _BlockSelIntent: CallbackAction<_BlockSelIntent>(onInvoke: (_) {
            _blockSelected();
            return null;
          }),
          _ZoomIntent: CallbackAction<_ZoomIntent>(onInvoke: (intent) {
            _zoom((intent as _ZoomIntent).delta);
            return null;
          }),
          _NextChatIntent: CallbackAction<_NextChatIntent>(onInvoke: (intent) {
            _stepChat((intent as _NextChatIntent).step);
            return null;
          }),
          _TabIntent: CallbackAction<_TabIntent>(onInvoke: (intent) {
            final i = (intent as _TabIntent).index;
            if (_currentIndex != i) setState(() { _currentIndex = i; _rebuildView(); });
            return null;
          }),
        },
        child: PopScope(
      canPop: _currentIndex == 0,
      onPopInvoked: (didPop) {
        if (!didPop && _currentIndex != 0) {
          setState(() {
            _currentIndex = 0;
            _rebuildView();
          });
        }
      },
      child: isWideLayout(context)
          ? Scaffold(
              backgroundColor: c.background,
              body: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildSideRail(c),
                  VerticalDivider(width: 1, color: c.border),
                  Expanded(child: _mainBody(c, archive)),
                ],
              ),
            )
          : Scaffold(
              backgroundColor: c.background,
              body: _mainBody(c, archive),
              bottomNavigationBar: _buildBottomNav(c),
            ),
        ),
      ),
    );
  }

  /// Sekmeye göre ana içerik
  /// Sekme değişince içerik yumuşak solma ve hafif kayma ile geçer
  Widget _mainBody(AppColors c, bool archive) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) {
        if (reduce) return child;
        final slide = Tween<Offset>(
          begin: const Offset(0.03, 0),
          end: Offset.zero,
        ).animate(anim);
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: KeyedSubtree(
        key: ValueKey<int>(_currentIndex),
        child: _mainBodyInner(c, archive),
      ),
    );
  }

  Widget _mainBodyInner(AppColors c, bool archive) {
    if (_currentIndex == 3 && isWideLayout(context)) return _wideSettingsBody(c);
    if (_currentIndex == 6 && isWideLayout(context)) return _wideEmbedded(c, const NotificationsPage());
    if (_currentIndex == 4 && isWideLayout(context)) return _wideEmbedded(c, const PassVaultPage());
    if (_currentIndex == 5 && isWideLayout(context)) return _wideEmbedded(c, const NotebookPage());
    if (_currentIndex == 1) return const StoriesTab();
    if (isWideLayout(context)) return _wideBody(c, archive);
    return SafeArea(
      child: Column(
        children: [
          _buildHeader(c, archive),
          _buildSyncBar(c),
          _buildSearchBar(c),
          _buildFilterChips(c),
          const SizedBox(height: AppSpace.s8),
          Expanded(child: _buildList(c)),
        ],
      ),
    );
  }

  /// PC'de ayarlar: solda ayarlar, sağda widget panosu
  Widget _wideSettingsBody(AppColors c) {
    return Row(
      children: [
        SizedBox(
          width: 420,
          child: SettingsPage(
            onBack: () => setState(() {
              _currentIndex = 0;
              _rebuildView();
            }),
          ),
        ),
        VerticalDivider(width: 1, color: c.border),
        const Expanded(child: DesktopHomeBoard()),
      ],
    );
  }

  /// PC: solda dikey, köşesiz kenar çubuğu (alt gezinmenin dikey hâli)
  Widget _buildSideRail(AppColors c) {
    final total = _unreadDirect + _unreadGroups;
    final items = <_NavSpec>[
      _NavSpec('Sohbetler', AppIcons.messageCircle, AppIcons.messageCircle, badge: total),
      const _NavSpec('Sosyal', AppIcons.users, AppIcons.users),
      const _NavSpec('Arşiv', AppIcons.archive, AppIcons.archive),
      const _NavSpec('Ayarlar', AppIcons.settings, AppIcons.settings),
    ];
    return Container(
      width: 84,
      color: c.background, // başlık çubuğuyla aynı tema arka planı
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            ...List.generate(items.length, (i) {
            final spec = items[i];
            final selected = i == _currentIndex;
            final color = selected ? c.primary : c.textSecondary;
            return InkWell(
              hoverColor: c.surfaceVariant,
              onTap: () {
                if (i == _currentIndex) return;
                setState(() {
                  _currentIndex = i;
                  _rebuildView();
                });
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s14),
                decoration: BoxDecoration(
                  color: selected ? c.primary.withOpacity(0.14) : Colors.transparent,
                  border: Border(
                    left: BorderSide(
                      color: selected ? c.primary : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Badge(
                      isLabelVisible: spec.badge > 0,
                      label: Text(spec.badge > 99 ? '99+' : '${spec.badge}'),
                      backgroundColor: c.primary,
                      child: Icon(spec.icon, size: 24, color: color),
                    ),
                    const SizedBox(height: AppSpace.s4),
                    Text(
                      spec.label,
                      style: TextStyle(
                        fontSize: AppFont.f11,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            );
            }),
            const Spacer(),
            _railBellItem(c, 6),
            _railAppItem(c, 'assets/getticpass_logo.png', AppIcons.key, 'Pass', 4),
            _railAppItem(c, 'assets/getticnotebook_logo.png', AppIcons.notebookPen, 'Notebook', 5),
            const SizedBox(height: AppSpace.s8),
          ],
        ),
      ),
    );
  }

  /// Kenar çubuğunda bildirimler (index 6), okunmamış sayı rozetiyle
  Widget _railBellItem(AppColors c, int index) {
    final selected = _currentIndex == index;
    final color = selected ? c.primary : c.textSecondary;
    final unread = ref.watch(unreadNotificationsProvider);
    ref.watch(notificationsRealtimeProvider);
    return InkWell(
      hoverColor: c.surfaceVariant,
      onTap: () {
        if (_currentIndex == index) return;
        setState(() {
          _currentIndex = index;
          _rebuildView();
        });
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
        decoration: BoxDecoration(
          color: selected ? c.primary.withOpacity(0.14) : Colors.transparent,
          border: Border(left: BorderSide(color: selected ? c.primary : Colors.transparent, width: 3)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(AppIcons.bell, color: color, size: 24),
                if (unread > 0)
                  Positioned(
                    right: -6,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(color: c.danger, borderRadius: BorderRadius.circular(8)),
                      child: Text(unread > 9 ? '9+' : '$unread',
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.s4),
            Text('Bildirimler', style: TextStyle(fontSize: AppFont.f11, fontWeight: FontWeight.w500, color: color)),
          ],
        ),
      ),
    );
  }

  /// Kenar çubuğunda uygulama sekmesi (logolu). index 4: Pass, 5: Notebook
  Widget _railAppItem(AppColors c, String logo, IconData fallback, String label, int index) {
    final selected = _currentIndex == index;
    final color = selected ? c.primary : c.textSecondary;
    return InkWell(
      hoverColor: c.surfaceVariant,
      onTap: () {
        if (_currentIndex == index) return;
        setState(() {
          _currentIndex = index;
          _rebuildView();
        });
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
        decoration: BoxDecoration(
          color: selected ? c.primary.withOpacity(0.14) : Colors.transparent,
          border: Border(
            left: BorderSide(color: selected ? c.primary : Colors.transparent, width: 3),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              logo,
              width: 24,
              height: 24,
              color: color,
              colorBlendMode: BlendMode.srcIn,
              errorBuilder: (_, __, ___) => Icon(fallback, color: color, size: 24),
            ),
            const SizedBox(height: AppSpace.s4),
            Text(label, style: TextStyle(fontSize: AppFont.f11, fontWeight: FontWeight.w500, color: color)),
          ],
        ),
      ),
    );
  }

  /// PC'de sol: sayfa (Pass / Notebook), sağ: widget panosu
  Widget _wideEmbedded(AppColors c, Widget page) {
    return SafeArea(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 420,
            child: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => page),
            ),
          ),
          VerticalDivider(width: 1, color: c.border),
          const Expanded(child: DesktopHomeBoard()),
        ],
      ),
    );
  }

  /// PC düzeni: solda sohbet listesi, sağda seçili sohbet ya da widget panosu
  Widget _wideBody(AppColors c, bool archive) {
    return SafeArea(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 380,
            child: Column(
              children: [
                _buildHeader(c, archive),
                _buildSyncBar(c),
                _buildSearchBar(c),
                _buildFilterChips(c),
                const SizedBox(height: AppSpace.s8),
                Expanded(
                  child: ValueListenableBuilder<DesktopChat?>(
                    valueListenable: DesktopSelection.current,
                    builder: (_, __, ___) => _buildList(c),
                  ),
                ),
              ],
            ),
          ),
          VerticalDivider(width: 1, color: c.border),
          Expanded(
            child: ValueListenableBuilder<DesktopChat?>(
              valueListenable: DesktopSelection.current,
              builder: (context, sel, _) {
                if (sel == null) return const DesktopHomeBoard();
                // Sağ panel kendi gezinme yığınıyla açılır (geri tuşu uygulamayı kapatmaz)
                return Navigator(
                  key: ValueKey('desk_${sel.conversationId}'),
                  onGenerateRoute: (_) => MaterialPageRoute(
                    builder: (_) => ChatRoomPage(
                      conversationId: sel.conversationId,
                      otherUser: sel.otherUser,
                      isGroup: sel.isGroup,
                      groupName: sel.groupName,
                      groupCreatedBy: sel.groupCreatedBy,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Üst bardaki küçük uygulama kısayolu (logolu, yuvarlak)
  Widget _appShortcut(AppColors c, String logo, IconData fallback, String tooltip, Widget page) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
        child: Container(
          width: 38,
          height: 38,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: c.surface,
            shape: BoxShape.circle,
            border: Border.all(color: c.border),
          ),
          child: Image.asset(
            logo,
            color: c.primary,
            colorBlendMode: BlendMode.srcIn,
            errorBuilder: (_, __, ___) => Icon(fallback, color: c.primary, size: 20),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(AppColors c, bool archive) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            padding: const EdgeInsets.all(AppSpace.s4),
            decoration: BoxDecoration(
              color: c.surface,
              shape: BoxShape.circle,
              border: Border.all(color: c.border),
            ),
            child: Image.asset(
              'assets/logo.png',
              errorBuilder: (_, __, ___) =>
                  Icon(AppIcons.messageCircle, color: c.primary),
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          if (!isWideLayout(context)) ...[
            _appShortcut(c, 'assets/getticpass_logo.png', AppIcons.key, 'Gettic Pass', const PassVaultPage()),
            const SizedBox(width: AppSpace.s8),
            _appShortcut(c, 'assets/getticnotebook_logo.png', AppIcons.notebookPen, 'Gettic Notebook', const NotebookPage()),
            const SizedBox(width: AppSpace.s12),
          ],
          Text(
            archive ? 'Arşiv' : 'Gettic',
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 26,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.8,
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Arkadaşlar',
            icon: Icon(AppIcons.users, color: c.textSecondary, size: 26),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FriendsPage()),
            ),
          ),
          IconButton(
            tooltip: 'Ara',
            icon: Icon(AppIcons.search, color: c.textSecondary, size: 26),
            onPressed: () => _searchFocus.requestFocus(),
          ),
          IconButton(
            tooltip: 'Yeni sohbet',
            icon: Icon(AppIcons.squarePen, color: c.textSecondary, size: 26),
            onPressed: _newChat,
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(AppColors c) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s20, vertical: AppSpace.s8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 48,
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: AppR.r16,
          border: Border.all(
            color: _searchFocus.hasFocus ? c.primary : c.border,
            width: 1.5,
          ),
        ),
        child: TextField(
          controller: _searchController,
          focusNode: _searchFocus,
          textInputAction: TextInputAction.search,
          style: TextStyle(color: c.textPrimary, fontSize: 15),
          decoration: InputDecoration(
            hintText: 'Sohbet veya kişi ara...',
            hintStyle: TextStyle(color: c.textHint, fontSize: AppFont.f14),
            prefixIcon: Icon(AppIcons.search, color: c.textSecondary, size: 22),
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: Icon(AppIcons.x, color: c.textSecondary, size: 18),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _query = '';
                        _rebuildView();
                      });
                    },
                  )
                : null,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            contentPadding: const EdgeInsets.symmetric(vertical: AppSpace.s14),
          ),
          onChanged: (v) => setState(() {
            _query = v;
            _rebuildView();
          }),
        ),
      ),
    );
  }

  /// Önerilen arkadaş kartı: sohbet listesinin ortasında (en az 2 sohbet varken, yalnızca Sohbetler sekmesinde)
  bool get _showSuggestion => _currentIndex == 0 && _view.length > 1;
  int get _suggestionIndex => _view.length > 3 ? 3 : _view.length ~/ 2;

  /// Senkronizasyon göstergesi: üstte şık, yumuşak açılan kapsül
  Widget _buildSyncBar(AppColors c) {
    final show = _syncing && _all.isNotEmpty;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SizeTransition(sizeFactor: anim, axisAlignment: -1, child: child),
      ),
      child: show
          ? Padding(
              key: const ValueKey('sync-on'),
              padding: const EdgeInsets.fromLTRB(AppSpace.s16, AppSpace.s8, AppSpace.s16, AppSpace.s4),
              child: Center(child: _syncPill(c)),
            )
          : const SizedBox(key: ValueKey('sync-off'), width: double.infinity, height: 0),
    );
  }

  Widget _syncPill(AppColors c) {
    return Container(
      width: 220,
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
      decoration: BoxDecoration(
        color: c.surface.withOpacity(0.94),
        borderRadius: AppR.r16,
        border: Border.all(color: c.primary.withOpacity(0.28)),
        boxShadow: [
          BoxShadow(color: c.primary.withOpacity(0.20), blurRadius: 16, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SpinningIcon(color: c.primary),
              const SizedBox(width: AppSpace.s8),
              Text(
                'Eşitleniyor…',
                style: TextStyle(color: c.textPrimary, fontSize: AppFont.f12, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: c.primary.withOpacity(0.12),
              color: c.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(AppColors c) {
    if (_loading && _all.isEmpty) return _buildSkeleton(c);

    if (_error != null && _all.isEmpty) {
      return _buildMessageState(
        c,
        icon: AppIcons.cloudOff,
        title: 'Sohbetler yüklenemedi',
        subtitle: 'Bağlantını kontrol edip tekrar dene.',
        actionLabel: 'Tekrar dene',
        onAction: () => _load(),
      );
    }

    if (_view.isEmpty) return _buildEmptyState(c);

    return RefreshIndicator(
      onRefresh: () => _load(silent: true, toastOnError: true),
      color: c.primary,
      backgroundColor: c.surface,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s8),
        itemCount: _view.length + (_showSuggestion ? 1 : 0),
        itemBuilder: (_, i) {
          if (_showSuggestion && i == _suggestionIndex) return const SuggestedFriendsCard();
          final idx = (_showSuggestion && i > _suggestionIndex) ? i - 1 : i;
          return _buildConversationTile(c, _view[idx]);
        },
      ),
    );
  }

  Widget _buildSkeleton(AppColors c) {
    Widget bar(double? width, double height) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: c.surfaceVariant,
            borderRadius: AppR.r8,
          ),
        );

    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s20, vertical: AppSpace.s8),
      itemCount: 8,
      itemBuilder: (_, __) => FadeTransition(
        opacity: Tween<double>(begin: 0.35, end: 1.0).animate(_pulse),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s10),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: c.surfaceVariant,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: AppSpace.s14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(140, 14),
                    const SizedBox(height: AppSpace.s10),
                    bar(null, 12),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessageState(
    AppColors c, {
    required IconData icon,
    required String title,
    required String subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 80),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s32),
            child: Column(
              children: [
                Icon(icon, size: 44, color: c.primary.withOpacity(0.8)),
                const SizedBox(height: AppSpace.s16),
                Text(title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: c.textPrimary,
                        fontSize: AppFont.f18,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: AppSpace.s8),
                Text(subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.textSecondary, fontSize: AppFont.f14)),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: AppSpace.s20),
                  ElevatedButton(
                    onPressed: onAction,
                    child: Text(actionLabel),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(AppColors c) {
    final searching = _query.trim().isNotEmpty;
    final archive = _currentIndex == 2;

    if (searching) {
      return _buildMessageState(c,
          icon: AppIcons.searchX,
          title: 'Sonuç bulunamadı',
          subtitle: '"${_query.trim()}" ile eşleşen sohbet yok.');
    }
    if (_filter != 'all' && !archive) {
      return _buildMessageState(c,
          icon: AppIcons.search,
          title: 'Bu filtrede sohbet yok',
          subtitle: 'Filtreyi "Tümü" yaparak tüm sohbetleri görebilirsin.');
    }
    if (archive) {
      return _buildMessageState(c,
          icon: AppIcons.archive,
          title: 'Arşiv boş',
          subtitle: 'Bir sohbeti sola kaydırarak arşivleyebilirsin.');
    }
    return _buildMessageState(c,
        icon: AppIcons.messageCircle,
        title: 'Henüz sohbetin yok',
        subtitle: 'Birini arayıp ilk mesajı sen gönder.',
        actionLabel: 'Yeni sohbet',
        onAction: _newChat);
  }

  // ---- Son mesaj önizlemesi ----
  IconData? _previewIcon(dynamic lastMsg) {
    if (lastMsg == null || lastMsg['is_deleted'] == true) return null;
    switch (lastMsg['type']) {
      case 'image':
        return AppIcons.image;
      case 'video':
        return AppIcons.video;
      case 'audio':
      case 'voice':
        return AppIcons.mic;
      case 'file':
        return AppIcons.file;
      case 'gif':
        return AppIcons.image;
      default:
        return null;
    }
  }

  String _previewText(dynamic lastMsg) {
    if (lastMsg == null) return 'Sohbeti başlatın';
    if (lastMsg['is_deleted'] == true) return 'Bu mesaj silindi';
    switch (lastMsg['type']) {
      case 'image':
        return 'Fotoğraf';
      case 'video':
        return 'Video';
      case 'audio':
      case 'voice':
        return 'Sesli mesaj';
      case 'file':
        return 'Dosya';
      case 'gif':
        return 'GIF';
      default:
        final raw = (lastMsg['content'] ?? '').toString();
        if (RegExp(r'^:(sticker:[a-z]+|stk:[^\s:]+):$').hasMatch(raw)) return 'Çıkartma';
        return raw;
    }
  }

  /// Bugün: saat. Dün: "Dün". Son 7 gün: gün adı. Daha eski: tarih.
  String _timeText(dynamic lastMsg) {
    if (lastMsg == null) return '';
    try {
      final t = DateTime.parse(lastMsg['created_at'].toString()).toLocal();
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final day = DateTime(t.year, t.month, t.day);
      final diff = today.difference(day).inDays;
      if (diff == 0) return DateFormat('HH:mm').format(t);
      if (diff == 1) return 'Dün';
      if (diff < 7) return DateFormat('EEEE', 'tr_TR').format(t);
      return DateFormat('dd.MM.yyyy').format(t);
    } catch (_) {
      return '';
    }
  }

  Widget _swipeBackground(AppColors c,
      {required Color color,
      required IconData icon,
      required Alignment alignment}) {
    return Container(
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s24),
      decoration: BoxDecoration(
        color: color,
        borderRadius: AppR.r16,
      ),
      child: Icon(icon, color: Colors.white),
    );
  }

  /// Satır arka planı: PC'de sağda açık olan sohbet vurgulanır, okunmamışlar yüzey rengiyle
  Color _rowColor(AppColors c, dynamic unread, String id) {
    final selected = isWideLayout(context) && DesktopSelection.current.value?.conversationId == id;
    if (selected) return c.primary.withOpacity(0.14);
    final n = (unread is num) ? unread : 0;
    return n > 0 ? c.surface : Colors.transparent;
  }

  Widget _buildConversationTile(AppColors c, Map<String, dynamic> item) {
    if (item['is_group'] == true) return _buildGroupTile(c, item);
    final otherUser = item['other_user'];
    if (otherUser == null) return const SizedBox.shrink();

    final id = _idOf(item);
    final lastMsg = item['last_message'];
    final unread = (item['unread_count'] as int?) ?? 0;
    final isPinned = _pinnedIds.contains(id);
    final isArchiveView = _currentIndex == 2;

    final username = (otherUser['username'] ?? 'Bilinmeyen').toString();
    final avatarUrl = otherUser['avatar_url']?.toString();
    final hasAvatar = avatarUrl != null && avatarUrl.isNotEmpty;
    final lastSeen = DateTime.tryParse(otherUser['last_seen_at']?.toString() ?? '');
    final isOnline = otherUser['status'] == 'online' &&
        lastSeen != null &&
        DateTime.now().toUtc().difference(lastSeen.toUtc()) < const Duration(seconds: 90) &&
        (otherUser['show_online_status'] ?? true) == true;
    // Avatar çerçevesi: çevrimiçi değilse yok; rahatsız etmeyin kırmızı; boşta sarı; aktif yeşil
    final presenceMode = (otherUser['mode'] ?? 'active').toString();
    final Color? presenceColor = !isOnline
        ? null
        : presenceMode == 'dnd'
            ? c.danger
            : presenceMode == 'idle'
                ? const Color(0xFFF59E0B)
                : c.online;
    final timeStr = _timeText(lastMsg);
    final deleted = lastMsg != null && lastMsg['is_deleted'] == true;

    final isMineLast = lastMsg != null &&
        lastMsg['sender_id'] != null &&
        lastMsg['sender_id'] == _uid;
    final previewIcon = _previewIcon(lastMsg);
    final subtitleColor = unread > 0 ? c.textPrimary : c.textSecondary;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s10),
      child: Dismissible(
        key: ValueKey('conv_$id'),
        direction: isArchiveView
            ? DismissDirection.endToStart
            : DismissDirection.horizontal,
        background: _swipeBackground(c,
            color: c.primary,
            icon: isPinned ? AppIcons.pin : AppIcons.pin,
            alignment: Alignment.centerLeft),
        secondaryBackground: _swipeBackground(c,
            color: Colors.orange,
            icon: isArchiveView
                ? AppIcons.archiveRestore
                : AppIcons.archive,
            alignment: Alignment.centerRight),
        confirmDismiss: (direction) async {
          if (direction == DismissDirection.startToEnd) {
            _togglePin(id);
            return false; // sabitleme sonrası öğe yerinde kalır
          }
          return true;
        },
        onDismissed: (_) => _toggleArchive(id),
        child: Material(
          color: _rowColor(c, unread, item['conversation_id'].toString()),
          borderRadius: AppR.r16,
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            onTap: () => _openChat(item, otherUser),
            onLongPress: () => _showConversationMenu(item),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s6),
            shape: RoundedRectangleBorder(
                borderRadius: AppR.r16),
            leading: Stack(
              clipBehavior: Clip.none,
              children: [
                StoryRingAvatar(
                  userId: (otherUser['id'] ?? '').toString(),
                  child: Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: presenceColor ?? Colors.transparent, width: 3),
                  ),
                  child: CircleAvatar(
                    radius: 28,
                    backgroundColor: c.primary,
                    backgroundImage:
                        hasAvatar ? CachedNetworkImageProvider(avatarUrl) : null,
                    child: !hasAvatar
                        ? Text(
                            username.isNotEmpty ? username[0].toUpperCase() : '?',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: AppFont.f22,
                                fontWeight: FontWeight.bold),
                          )
                        : null,
                  ),
                  ),
                ),
                if (isPinned)
                  Positioned(
                    right: -6,
                    top: -6,
                    child: Container(
                      padding: const EdgeInsets.all(AppSpace.s4),
                      decoration: BoxDecoration(
                        color: c.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.background, width: 2),
                      ),
                      child: const Icon(AppIcons.pin,
                          size: 10, color: Colors.white),
                    ),
                  ),
              ],
            ),
            title: Text(
              username,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.textPrimary,
                fontWeight: unread > 0 ? FontWeight.w800 : FontWeight.w700,
                fontSize: 15.5,
                letterSpacing: -0.2,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: AppSpace.s2),
              child: Row(
                children: [
                  if (_lockedIds.contains(id)) ...[
                    Icon(AppIcons.lock, size: 14, color: subtitleColor),
                    const SizedBox(width: AppSpace.s4),
                  ] else if (previewIcon != null) ...[
                    Icon(previewIcon, size: 16, color: subtitleColor),
                    const SizedBox(width: AppSpace.s4),
                  ],
                  Expanded(
                    child: Text(
                      (_lockedIds.contains(id)
                              ? 'Kilitli sohbet'
                              : (isMineLast && !deleted ? 'Sen: ' : '') +
                                  _previewText(lastMsg)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: subtitleColor,
                        fontSize: AppFont.f13,
                        fontStyle:
                            deleted ? FontStyle.italic : FontStyle.normal,
                        fontWeight:
                            unread > 0 ? FontWeight.w500 : FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (timeStr.isNotEmpty)
                  Text(
                    timeStr,
                    style: TextStyle(
                      color: unread > 0 ? c.primary : c.textSecondary,
                      fontSize: AppFont.f12,
                      fontWeight:
                          unread > 0 ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                if (unread > 0) ...[
                  const SizedBox(height: AppSpace.s6),
                  Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.primary,
                      borderRadius: AppR.r12,
                    ),
                    child: Text(
                      unread > 99 ? '99+' : '$unread',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: AppFont.f12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Grup satırı: grup adı ve son mesaj. Grup sohbet ekranı henüz yok.
  Widget _buildGroupTile(AppColors c, Map<String, dynamic> item) {
    final id = _idOf(item);
    final unread = (item['unread_count'] as int?) ?? 0;
    final name = (item['group_name'] ?? 'Grup').toString();
    final lastMsg = item['last_message'];
    final groupAvatar = item['group_avatar_url']?.toString();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s10),
      child: Material(
        color: _rowColor(c, unread, item['conversation_id'].toString()),
        borderRadius: AppR.r16,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: () => _openGroup(item),
          onLongPress: () => _showConversationMenu(item),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s6),
          shape: RoundedRectangleBorder(borderRadius: AppR.r16),
          leading: GroupAvatar(path: groupAvatar, radius: 28),
          title: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: c.textPrimary,
              fontWeight: unread > 0 ? FontWeight.bold : FontWeight.w600,
              fontSize: AppFont.f16,
            ),
          ),
          subtitle: Text(
            _previewText(lastMsg),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f14),
          ),
          trailing: unread > 0
              ? Container(
                  constraints: const BoxConstraints(minWidth: 22),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: c.primary,
                    borderRadius: AppR.r12,
                  ),
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: AppFont.f12,
                        fontWeight: FontWeight.bold),
                  ),
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildBottomNav(AppColors c) {
    final total = _unreadDirect + _unreadGroups;
    final items = <_NavSpec>[
      _NavSpec('Sohbetler', AppIcons.messageCircle, AppIcons.messageCircle, badge: total),
      const _NavSpec('Sosyal', AppIcons.users, AppIcons.users),
      const _NavSpec('Arşiv', AppIcons.archive, AppIcons.archive),
      const _NavSpec('Ayarlar', AppIcons.settings, AppIcons.settings),
    ];

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        padding: const EdgeInsets.all(AppSpace.s4),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: AppR.r24,
          border: Border.all(color: c.border.withOpacity(0.7)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.25),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: List.generate(items.length, (i) {
            final spec = items[i];
            final selected = i == _currentIndex;
            final color = selected ? c.primary : c.textSecondary;
            return Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (i == _currentIndex) return;
                  setState(() {
                    _currentIndex = i;
                    _rebuildView();
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  decoration: BoxDecoration(
                    color: selected ? c.primary.withOpacity(0.16) : Colors.transparent,
                    borderRadius: AppR.r18,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Badge(
                        isLabelVisible: spec.badge > 0,
                        label: Text(spec.badge > 99 ? '99+' : '${spec.badge}'),
                        backgroundColor: c.primary,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          transitionBuilder: (child, anim) =>
                              ScaleTransition(scale: anim, child: child),
                          child: Icon(
                            spec.icon,
                            key: ValueKey<bool>(selected),
                            size: 21,
                            color: color,
                          ),
                        ),
                      ),
                      const SizedBox(height: 1),
                      AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 220),
                        style: TextStyle(
                          fontSize: AppFont.f11,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: color,
                        ),
                        child: Text(spec.label),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

// ============================================================
// YENİ SOHBET: KULLANICI ARAMA
// ============================================================
class UserSearchSheet extends StatefulWidget {
  const UserSearchSheet({super.key});

  @override
  State<UserSearchSheet> createState() => _UserSearchSheetState();
}

class _UserSearchSheetState extends State<UserSearchSheet> {
  final _service = SupabaseService();
  final _controller = TextEditingController();
  Timer? _debounce;

  List<Profile> _results = [];
  bool _loading = false;
  bool _error = false;
  int _requestId = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String raw) async {
    final q = raw.trim();
    final id = ++_requestId;

    if (q.length < 2) {
      setState(() {
        _results = [];
        _loading = false;
        _error = false;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = false;
    });

    try {
      final safe = q.replaceAllMapped(RegExp(r'[%_\\]'), (m) => '\\${m[0]}');
      final myId = _service.currentUser?.id;
      final base = Supabase.instance.client
          .from(_kProfilesTable)
          .select()
          .ilike('username', '%$safe%');
      final rows =
          await (myId != null ? base.neq('id', myId) : base).limit(20);

      final profiles = rows
          .map((e) => Profile.fromJson(Map<String, dynamic>.from(e)))
          .toList();

      if (!mounted || id != _requestId) return;
      setState(() {
        _results = profiles;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final height = MediaQuery.of(context).size.height * 0.75;

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: AppSpace.s12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: AppR.r2,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Yeni sohbet',
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: AppFont.f20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            ListTile(
              onTap: () => Navigator.pop(context, 'group'),
              leading: CircleAvatar(
                backgroundColor: c.primary,
                child: const Icon(AppIcons.userPlus, color: Colors.white),
              ),
              title: Text('Yeni grup',
                  style: TextStyle(
                      color: c.textPrimary, fontWeight: FontWeight.w600)),
              trailing: Icon(AppIcons.chevronRight, color: c.textSecondary),
            ),
            Divider(height: 1, color: c.border),
            Padding(
              padding: const EdgeInsets.all(AppSpace.s12),
              child: TextField(
                controller: _controller,
                autofocus: true,
                onChanged: _onChanged,
                decoration: const InputDecoration(
                  hintText: 'Kullanıcı adı ara...',
                  prefixIcon: Icon(AppIcons.search),
                ),
              ),
            ),
            Expanded(child: _buildBody(c)),
          ],
        ),
      ),
    );
  }

  Widget _hint(AppColors c, String text,
      {IconData icon = AppIcons.userSearch}) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, color: c.textSecondary),
          const SizedBox(height: AppSpace.s12),
          Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textSecondary)),
        ],
      ),
    );
  }

  Widget _buildBody(AppColors c) {
    if (_loading) {
      return Center(child: AppLoader());
    }
    if (_error) {
      return Center(
        child: TextButton(
          onPressed: () => _search(_controller.text),
          child: const Text('Arama başarısız. Tekrar dene'),
        ),
      );
    }
    if (_controller.text.trim().length < 2) {
      return _hint(c, 'En az 2 harf yazarak kullanıcı ara');
    }
    if (_results.isEmpty) {
      return _hint(c, 'Kullanıcı bulunamadı', icon: AppIcons.searchX);
    }

    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s8),
      itemCount: _results.length,
      itemBuilder: (_, i) {
        final u = _results[i];
        final hasAvatar = u.avatarUrl != null && u.avatarUrl!.isNotEmpty;
        return ListTile(
          onTap: () => Navigator.pop(context, u),
          leading: CircleAvatar(
            backgroundColor: c.primary,
            backgroundImage:
                hasAvatar ? CachedNetworkImageProvider(u.avatarUrl!) : null,
            child: !hasAvatar
                ? Text(
                    u.username.isNotEmpty ? u.username[0].toUpperCase() : '?',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold),
                  )
                : null,
          ),
          title: Text(u.username,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: c.textPrimary, fontWeight: FontWeight.w600)),
          trailing: Icon(AppIcons.messageCircle, color: c.primary, size: 20),
        );
      },
    );
  }
}

// Alt gezinme sekmesi tanımı
class _NavSpec {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final int badge;
  const _NavSpec(this.label, this.icon, this.activeIcon, {this.badge = 0});
}