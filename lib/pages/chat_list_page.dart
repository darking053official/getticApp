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
import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_state.dart';
import '../core/theme.dart';
import '../core/utils.dart';
import '../models/profile.dart';
import '../services/notification_service.dart';
import '../services/supabase_service.dart';
import 'chat_room_page.dart';
import 'new_group_page.dart';
import '../services/chat_lock_service.dart';
import '../services/chat_cache.dart';
import '../services/desktop_notifier.dart';
import '../services/notification_privacy.dart';
import 'settings_page.dart';
import '../core/design_tokens.dart';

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

class ChatListPage extends StatefulWidget {
  const ChatListPage({super.key});

  @override
  State<ChatListPage> createState() => _ChatListPageState();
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

class _ChatListPageState extends State<ChatListPage>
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

  String _query = '';
  bool _loading = true;
  String? _error;
  int _currentIndex = 0; // 0 Sohbetler, 1 Arşiv, 2 Ayarlar

  RealtimeChannel? _channel;
  Timer? _reloadTimer;
  DateTime? _lastReloadAt;
  bool _loadInFlight = false;
  bool _loadQueued = false;

  String? get _uid => _service.currentUser?.id;
  String get _pinKey => 'chatlist_pinned_${_uid ?? 'anon'}';
  String get _archiveKey => 'chatlist_archived_${_uid ?? 'anon'}';

  // ==========================================
  // YAŞAM DÖNGÜSÜ
  // ==========================================
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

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

    if (!silent && mounted && _all.isEmpty) {
      setState(() => _loading = true);
    }

    try {
      final data = await _service.getMyConversationsWithUnread();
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
  void _rebuildView() {
    final q = _query.trim().toLowerCase();
    final showArchive = _currentIndex == 1;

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
                borderRadius: BorderRadius.circular(2),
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
                  isPinned ? Icons.push_pin : Icons.push_pin_outlined,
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
            if (unread > 0)
              ListTile(
                leading: Icon(Icons.done_all, color: c.online),
                title: Text('Okundu olarak işaretle',
                    style: TextStyle(color: c.textPrimary)),
                onTap: () {
                  Navigator.pop(ctx);
                  _markConversationRead(conv);
                },
              ),
            ListTile(
              leading: Icon(
                _lockedIds.contains(id) ? Icons.lock_open : Icons.lock_outline,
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
                isArchived ? Icons.unarchive_outlined : Icons.archive_outlined,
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
              leading: Icon(Icons.delete_outline, color: c.danger),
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
    if (_currentIndex == 2) {
      return SettingsPage(
        onBack: () => setState(() {
          _currentIndex = 0;
          _rebuildView();
        }),
      );
    }

    final c = context.appColors;
    final archive = _currentIndex == 1;

    return PopScope(
      canPop: _currentIndex == 0,
      onPopInvoked: (didPop) {
        if (!didPop && _currentIndex != 0) {
          setState(() {
            _currentIndex = 0;
            _rebuildView();
          });
        }
      },
      child: Scaffold(
        backgroundColor: c.background,
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(c, archive),
              _buildSearchBar(c),
              const SizedBox(height: AppSpace.s8),
              Expanded(child: _buildList(c)),
            ],
          ),
        ),
        bottomNavigationBar: _buildBottomNav(c),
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
                  Icon(Icons.message, color: c.primary),
            ),
          ),
          const SizedBox(width: AppSpace.s12),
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
            tooltip: 'Ara',
            icon: Icon(Icons.search, color: c.textSecondary, size: 26),
            onPressed: () => _searchFocus.requestFocus(),
          ),
          IconButton(
            tooltip: 'Yeni sohbet',
            icon: Icon(Icons.edit_square, color: c.textSecondary, size: 26),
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
          borderRadius: BorderRadius.circular(16),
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
            prefixIcon: Icon(Icons.search, color: c.textSecondary, size: 22),
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: Icon(Icons.close, color: c.textSecondary, size: 18),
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

  /// Senkronizasyon göstergesi: üstte küçük, dönen simgeli kapsül
  Widget _buildSyncBar(AppColors c) {
    final show = _syncing && _all.isNotEmpty;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      child: show
          ? Padding(
              padding: const EdgeInsets.only(top: AppSpace.s2, bottom: AppSpace.s4),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: 5),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: AppR.r20,
                    border: Border.all(color: c.border),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 10, offset: const Offset(0, 3)),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2, color: c.primary),
                      ),
                      const SizedBox(width: AppSpace.s8),
                      Text('Senkronize ediliyor',
                          style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }

  Widget _buildList(AppColors c) {
    if (_loading && _all.isEmpty) return _buildSkeleton(c);

    if (_error != null && _all.isEmpty) {
      return _buildMessageState(
        c,
        icon: Icons.cloud_off_outlined,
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
        itemCount: _view.length,
        itemBuilder: (_, i) => _buildConversationTile(c, _view[i]),
      ),
    );
  }

  Widget _buildSkeleton(AppColors c) {
    Widget bar(double? width, double height) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: c.surfaceVariant,
            borderRadius: BorderRadius.circular(8),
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
    final archive = _currentIndex == 1;

    if (searching) {
      return _buildMessageState(c,
          icon: Icons.search_off,
          title: 'Sonuç bulunamadı',
          subtitle: '"${_query.trim()}" ile eşleşen sohbet yok.');
    }
    if (archive) {
      return _buildMessageState(c,
          icon: Icons.archive_outlined,
          title: 'Arşiv boş',
          subtitle: 'Bir sohbeti sola kaydırarak arşivleyebilirsin.');
    }
    return _buildMessageState(c,
        icon: Icons.chat_bubble_outline,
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
        return Icons.photo_outlined;
      case 'video':
        return Icons.videocam_outlined;
      case 'audio':
      case 'voice':
        return Icons.mic_none;
      case 'file':
        return Icons.insert_drive_file_outlined;
      case 'gif':
        return Icons.gif_box_outlined;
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
        return (lastMsg['content'] ?? '').toString();
    }
  }

  String _timeText(dynamic lastMsg) {
    if (lastMsg == null) return '';
    try {
      return AppUtils.formatChatListTime(
          DateTime.parse(lastMsg['created_at'].toString()));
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
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(icon, color: Colors.white),
    );
  }

  Widget _buildConversationTile(AppColors c, Map<String, dynamic> item) {
    if (item['is_group'] == true) return _buildGroupTile(c, item);
    final otherUser = item['other_user'];
    if (otherUser == null) return const SizedBox.shrink();

    final id = _idOf(item);
    final lastMsg = item['last_message'];
    final unread = (item['unread_count'] as int?) ?? 0;
    final isPinned = _pinnedIds.contains(id);
    final isArchiveView = _currentIndex == 1;

    final username = (otherUser['username'] ?? 'Bilinmeyen').toString();
    final avatarUrl = otherUser['avatar_url']?.toString();
    final hasAvatar = avatarUrl != null && avatarUrl.isNotEmpty;
    final isOnline = otherUser['status'] == 'online' &&
        (otherUser['show_online_status'] ?? true) == true;
    final timeStr = _timeText(lastMsg);
    final deleted = lastMsg != null && lastMsg['is_deleted'] == true;

    final isMineLast = lastMsg != null &&
        lastMsg['sender_id'] != null &&
        lastMsg['sender_id'] == _uid;
    final previewIcon = _previewIcon(lastMsg);
    final subtitleColor = unread > 0 ? c.textPrimary : c.textSecondary;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s8),
      child: Dismissible(
        key: ValueKey('conv_$id'),
        direction: isArchiveView
            ? DismissDirection.endToStart
            : DismissDirection.horizontal,
        background: _swipeBackground(c,
            color: c.primary,
            icon: isPinned ? Icons.push_pin_outlined : Icons.push_pin,
            alignment: Alignment.centerLeft),
        secondaryBackground: _swipeBackground(c,
            color: Colors.orange,
            icon: isArchiveView
                ? Icons.unarchive_outlined
                : Icons.archive_outlined,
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
          color: unread > 0 ? c.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            onTap: () => _openChat(item, otherUser),
            onLongPress: () => _showConversationMenu(item),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s6),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            leading: Stack(
              clipBehavior: Clip.none,
              children: [
                CircleAvatar(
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
                if (isOnline)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: c.online,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.background, width: 2),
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
                      child: const Icon(Icons.push_pin,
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
                fontWeight: unread > 0 ? FontWeight.bold : FontWeight.w600,
                fontSize: AppFont.f16,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: AppSpace.s4),
              child: Row(
                children: [
                  if (_lockedIds.contains(id)) ...[
                    Icon(Icons.lock, size: 14, color: subtitleColor),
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
                        fontSize: AppFont.f14,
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
                      borderRadius: BorderRadius.circular(12),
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

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s8),
      child: Material(
        color: unread > 0 ? c.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: () => _openGroup(item),
          onLongPress: () => _showConversationMenu(item),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s6),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          leading: CircleAvatar(
            radius: 28,
            backgroundColor: c.primary,
            child: const Icon(Icons.groups, color: Colors.white),
          ),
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
                    borderRadius: BorderRadius.circular(12),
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
    Widget badge(Widget icon) => Badge(
          isLabelVisible: total > 0,
          label: Text(total > 99 ? '99+' : '$total'),
          child: icon,
        );

    return BottomNavigationBar(
      currentIndex: _currentIndex,
      backgroundColor: c.surface,
      selectedItemColor: c.primary,
      unselectedItemColor: c.textSecondary,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
      onTap: (i) {
        if (i == _currentIndex) return;
        setState(() {
          _currentIndex = i;
          _rebuildView();
        });
      },
      items: [
        BottomNavigationBarItem(
          icon: badge(const Icon(Icons.chat_bubble_outline)),
          activeIcon: badge(const Icon(Icons.chat_bubble)),
          label: 'Sohbetler',
        ),
        const BottomNavigationBarItem(
          icon: Icon(Icons.archive_outlined),
          activeIcon: Icon(Icons.archive),
          label: 'Arşiv',
        ),
        const BottomNavigationBarItem(
          icon: Icon(Icons.settings_outlined),
          activeIcon: Icon(Icons.settings),
          label: 'Ayarlar',
        ),
      ],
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
                borderRadius: BorderRadius.circular(2),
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
                child: const Icon(Icons.group_add, color: Colors.white),
              ),
              title: Text('Yeni grup',
                  style: TextStyle(
                      color: c.textPrimary, fontWeight: FontWeight.w600)),
              trailing: Icon(Icons.chevron_right, color: c.textSecondary),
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
                  prefixIcon: Icon(Icons.search),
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
      {IconData icon = Icons.person_search_outlined}) {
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
      return _hint(c, 'Kullanıcı bulunamadı', icon: Icons.search_off);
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
          trailing: Icon(Icons.chat_bubble_outline, color: c.primary, size: 20),
        );
      },
    );
  }
}
