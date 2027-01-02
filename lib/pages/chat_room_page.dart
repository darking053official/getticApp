// ============================================================
// lib/pages/chat_room_page.dart
// (.txt olarak verildi. Projeye eklerken adını chat_room_page.dart yapın.)
// ============================================================

import '../widgets/app_loader.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/media_picker.dart';
import '../services/chat_lock_service.dart';
import 'conversation_gallery_page.dart';
import '../core/code_languages.dart';
import '../widgets/group_avatar.dart';
import '../widgets/desktop_title_bar.dart';
import '../widgets/app_toast.dart';
import '../services/meet_service.dart';
import 'package:flutter/gestures.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import '../services/sticker_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:record/record.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'package:open_filex/open_filex.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/app_state.dart';
import '../core/theme.dart';
import '../core/data_providers.dart';
import '../core/design_tokens.dart';
import '../models/message.dart';
import '../models/profile.dart';
import '../services/supabase_service.dart';
import '../services/storage_service.dart';
import 'profile_preview.dart';
import 'group_info_page.dart';
import '../services/chat_outbox.dart';
import '../services/e2ee_media.dart';
import '../services/e2ee_chat.dart';
import '../services/chat_cache.dart';
import '../services/mention_ref.dart';
import '../services/chat_prefs_service.dart';
import '../core/app_settings.dart';

// ============================================================
// AYARLAR
// ============================================================
/// Chat medyalarının yüklendiği Supabase Storage bucket adı.
const String _kMediaBucket = 'chat-media';

/// GIF arama için kullanılan Supabase Edge Function adı.
const String _kGifFunctionName = 'search-gifs';

/// Yarım kalan mesajlar cihazda saklansın mı?
const bool _kPersistDrafts = true;

/// Emoji paneli için hazır liste.
const List<String> _kEmojis = [
  '😀',
  '😃',
  '😄',
  '😁',
  '😆',
  '😅',
  '😂',
  '🤣',
  '😊',
  '😇',
  '🙂',
  '🙃',
  '😉',
  '😌',
  '😍',
  '🥰',
  '😘',
  '😗',
  '😙',
  '😚',
  '😋',
  '😛',
  '😜',
  '🤪',
  '😝',
  '🤑',
  '🤗',
  '🤭',
  '🤫',
  '🤔',
  '🤐',
  '🤨',
  '😐',
  '😑',
  '😶',
  '😏',
  '😒',
  '🙄',
  '😬',
  '🤥',
  '😔',
  '😪',
  '🤤',
  '😴',
  '😷',
  '🤒',
  '🤕',
  '🤢',
  '🤮',
  '🤧',
  '🥵',
  '🥶',
  '😵',
  '🤯',
  '🤠',
  '🥳',
  '😎',
  '🤓',
  '🧐',
  '😕',
  '😟',
  '🙁',
  '😮',
  '😯',
  '😲',
  '😳',
  '🥺',
  '😦',
  '😧',
  '😨',
  '😰',
  '😥',
  '😢',
  '😭',
  '😱',
  '😖',
  '😣',
  '😞',
  '😓',
  '😩',
  '😫',
  '🥱',
  '😤',
  '😡',
  '😠',
  '🤬',
  '😈',
  '👿',
  '💀',
  '💩',
  '🤡',
  '👻',
  '👽',
  '🤖',
  '😺',
  '😸',
  '😹',
  '😻',
  '😼',
  '😽',
  '🙀',
  '😿',
  '😾',
  '👍',
  '👎',
  '👌',
  '✌',
  '🤞',
  '🤟',
  '🤘',
  '👏',
  '🙌',
  '👐',
  '🤲',
  '🤝',
  '🙏',
  '💪',
  '❤',
  '🧡',
  '💛',
  '💚',
  '💙',
  '💜',
  '🖤',
  '🤍',
  '💔',
  '💕',
  '💞',
  '💓',
  '💗',
  '💖',
  '💘',
  '💝',
  '🔥',
  '✨',
  '⭐',
  '🌟',
  '💯',
  '✅',
  '❌',
  '⚠',
  '🎉',
  '🎊',
  '🎁',
  '🏆',
];

/// İmzalı URL önbelleği (süre dolmadan yenilenir).
class _CachedUrl {
  final Future<String?> future;
  final DateTime expiresAt;
  const _CachedUrl(this.future, this.expiresAt);
}

// ============================================================
// MESAJ DÜZENLEME DİYALOĞU
// ============================================================
class _EditMessageDialog extends StatefulWidget {
  final String initialText;
  const _EditMessageDialog({super.key, required this.initialText});

  @override
  State<_EditMessageDialog> createState() => _EditMessageDialogState();
}

class _EditMessageDialogState extends State<_EditMessageDialog> {
  late final TextEditingController _c =
      TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final t = _c.text.trim();
    if (t.isEmpty) return;
    Navigator.pop(context, t);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: context.appColors.surface,
      title: Text('Mesajı Düzenle',
          style: TextStyle(color: context.appColors.textPrimary)),
      content: TextField(
        controller: _c,
        autofocus: true,
        minLines: 1,
        maxLines: 4,
        style: TextStyle(color: context.appColors.textPrimary),
        decoration: const InputDecoration(hintText: 'Yeni mesaj'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('İptal',
              style: TextStyle(color: context.appColors.textSecondary)),
        ),
        TextButton(
          onPressed: _submit,
          child: Text('Kaydet', style: TextStyle(color: context.appColors.primary)),
        ),
      ],
    );
  }
}

/// Masaüstü kısayolları: Enter gönderir, Esc emoji panelini ya da yanıtı kapatır
class _SendIntent extends Intent {
  const _SendIntent();
}

class _CancelIntent extends Intent {
  const _CancelIntent();
}

class _FindIntent extends Intent {
  const _FindIntent();
}

class _EmojiIntent extends Intent {
  const _EmojiIntent();
}

class _GifIntent extends Intent {
  const _GifIntent();
}

class _AttachIntent extends Intent {
  const _AttachIntent();
}

class _ReplyLastIntent extends Intent {
  const _ReplyLastIntent();
}

class _ForwardLastIntent extends Intent {
  const _ForwardLastIntent();
}

class _EditLastIntent extends Intent {
  const _EditLastIntent();
}

class _InfoIntent extends Intent {
  const _InfoIntent();
}

class _StarIntent extends Intent {
  const _StarIntent();
}

class _SpeedUpIntent extends Intent {
  const _SpeedUpIntent();
}

class _SpeedDownIntent extends Intent {
  const _SpeedDownIntent();
}

/// Bağlantıyı cihazın varsayılan tarayıcısında açar
Future<void> openExternalLink(BuildContext context, String url) async {
  final uri = Uri.tryParse(url.startsWith('http') ? url : 'https://$url');
  if (uri == null) return;
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    AppToast.show(context, 'Bağlantı açılamadı', isError: true);
  }
}

/// E-posta adresini varsayılan mail uygulamasında yeni mesaj olarak açar
Future<void> openMailTo(BuildContext context, String email) async {
  final uri = Uri(scheme: 'mailto', path: email);
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    AppToast.show(context, 'Mail uygulaması açılamadı', isError: true);
  }
}

class ChatRoomPage extends ConsumerStatefulWidget {
  final String conversationId;
  /// Birebir sohbette karşı kullanıcı. Grupta grup adını taşıyan yer tutucu.
  final Profile otherUser;
  final bool isGroup;
  final String? groupName;
  final String? groupCreatedBy;
  const ChatRoomPage({
    super.key,
    required this.conversationId,
    required this.otherUser,
    this.isGroup = false,
    this.groupName,
    this.groupCreatedBy,
  });

  @override
  ConsumerState<ChatRoomPage> createState() => _ChatRoomPageState();
}

class _ChatRoomPageState extends ConsumerState<ChatRoomPage>
    with WidgetsBindingObserver {
  // ---- Sabitler ----
  static const int _maxUploadBytes = 25 * 1024 * 1024; // 25 MB
  static const int _maxRecordSeconds = 120;
  static const int _minRecordSeconds = 1;

  final _service = SupabaseService();
  final _storage = StorageService();
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  /// Kullanıcı en altta iken yeni içerik (yükleme, mesaj) geldikçe en alta sabitle
  bool _stickBottom = true;
  bool _stickQueued = false;
  /// Liste en alta oturana kadar görünmez (yukarı-aşağı kayma görünmesin)
  bool _listReady = false;
  final AudioRecorder _audioRecorder = AudioRecorder();

  List<Message> _messages = [];
  ProviderSubscription<AsyncValue<List<Message>>>? _messagesSub;
  RealtimeChannel? _typingChannel;
  RealtimeChannel? _readChannel;

  Timer? _typingTimer;
  Timer? _typingDebounce;
  // Ses kaydı durumu sağlayıcıda (data_providers.dart); aşağıdakiler ona köprü
  bool get _isRecording => ref.read(recordingProvider).isRecording;
  set _isRecording(bool v) => ref.read(recordingProvider.notifier).setRecording(v);
  bool get _isStoppingRecording => ref.read(recordingProvider).isStopping;
  set _isStoppingRecording(bool v) => ref.read(recordingProvider.notifier).setStopping(v);
  int get _recordSeconds => ref.read(recordingProvider).seconds;
  set _recordSeconds(int v) => ref.read(recordingProvider.notifier).setSeconds(v);

  Timer? _recordTimer;
  Timer? _markReadDebounce;
  Timer? _readPoll;

  // Storage path -> imzalı URL önbelleği
  final Map<String, _CachedUrl> _urlCache = {};
  // Mesaj id -> GlobalKey (alıntıya tıklayınca o mesaja gitmek için)
  final Map<dynamic, GlobalKey> _messageKeys = {};
  final FocusNode _inputFocus = FocusNode();
  Timer? _draftTimer;
  dynamic _highlightId;
  int _newWhileAway = 0;
  bool _isForeground = true;

  // Karşı tarafın son okuma zamanı (görüldü hesabı için)
  DateTime? _otherReadAt;

  bool _isOtherTyping = false;
  bool _isSending = false;
  bool _showScrollToBottom = false;
  bool _isLoading = true;
  bool _isUploading = false;
  bool _firstLoad = true;
  // Okunmamış ayırıcı
  DateTime? _myLastReadAt;
  bool _lastReadFetched = false;
  bool _unreadJumpHidden = false;
  final GlobalKey _unreadKey = GlobalKey();
  final List<double> _waveBars = [];
  Timer? _waveTimer;

  Message? _replyTo;
  bool _showEmoji = false;
  int _panelTab = 0; // 0 emoji, 1 çıkartma
  static final RegExp _stickerRe = RegExp(r'^:sticker:([a-z]+):$');
  static final RegExp _customStickerRe = RegExp(r'^:stk:([^\s:]+):$');
  Future<List<UserSticker>>? _stickersFuture;
  String? _groupAvatarPath;
  // Anında gösterilen, arka planda gönderilen mesajlar (localId -> durum)
  final Map<String, _Pend> _pend = {};
  // Görsel URL çözme sonuçları: liste kaydırılınca yeniden çözülmesin
  final Map<String, Future<String?>> _mediaUrlFutures = {};
  static const double _mediaSize = 220;
  String? _typingName;
  String? _mentionQuery;
  /// Giden balon rengi: uygulama temasının ana rengi (seçenek yok)
  /// Giden balon rengi: tema ana renginin yüzeyle yumuşatılmış hali (parlaklığı düşürür)
  Color get _bubbleAccent {
    final c = context.appColors;
    return Color.lerp(c.primary, c.surface, 0.25) ?? c.primary;
  }

  /// Giden balonun üzerindeki yazı: balon açıksa koyu, koyuysa beyaz
  Color get _ownTextColor =>
      _bubbleAccent.computeLuminance() > 0.45 ? const Color(0xFF111111) : Colors.white;
  final Map<String, String> _memberAvatars = {};
  static const Map<String, List<Color>> kWallpaperPresets = {
  'tema': [Color(0xFF0B0B10), Color(0xFF15151D)], // gerçek renkler temadan okunur
    'ocean': [AppBrand.c0F2027, AppBrand.c2C5364],
    'forest': [AppBrand.c134E5E, AppBrand.c0F3D2E],
    'night': [AppBrand.c0B0B10, AppBrand.c1A1033],
    'rose': [AppBrand.c4A1942, AppBrand.c1A0B1F],
    'sunset': [AppBrand.c41295A, AppBrand.c2F0743],
  };
  // Parti 1: tepkiler (mesaj id -> emoji -> kullanıcı id listesi), sabitleme
  Map<String, Map<String, List<String>>> _reactionUsers = {};
  String? _pinnedId;
  RealtimeChannel? _reactChannel;
  RealtimeChannel? _metaChannel;
  // Parti 2: oda ayarları
  bool _muted = false;
  bool _receipts = true;
  int? _disappear;
  String? _wallpaper;
  Timer? _outboxTimer;
  Map<String, String> _memberNames = {};
  String? _groupNameOverride;

  @override
  void initState() {
    super.initState();
    AppState().setActiveConversation(widget.conversationId);
    _loadRecentEmojis();
    _loadCachedMessages();
    _loadServerPrefs();
    _loadMyLastRead();
    _loadGroupAvatar();
    _subscribeToMessages();
    // Yedek: mesaj akışı gecikirse liste yine de 4 sn sonra görünür olur
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted && !_listReady) setState(() => _listReady = true);
    });
    _subscribeToTyping();
    _subscribeToReads();
    _refreshOtherReadAt();
    _loadPinned();
    _subscribeReactionsAndPins();
    _loadRoomSettings();
    _flushOutbox();
    _outboxTimer = Timer.periodic(const Duration(seconds: 15), (_) => _flushOutbox());
    if (widget.isGroup) _loadGroupMembers();
    _readPoll = Timer.periodic(
        const Duration(seconds: 4), (_) => _refreshOtherReadAt());
    WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
    _setupScrollListener();
    WidgetsBinding.instance.addObserver(this);
    _loadDraft();
    _controller.addListener(_onDraftChanged);
  }

  /// Uygulama arka plandayken mesajlar okundu işaretlenmez (gizlilik).
  @override
  void didChangeMetrics() {
    // Klavye açılınca son mesajlar görünür kalsın
    if (WidgetsBinding.instance.platformDispatcher.views.first.viewInsets.bottom > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom(animated: false));
    }
  }


  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (fg == _isForeground) return;
    _isForeground = fg;
    if (fg) _markRead();
  }

  // ==========================================
  // TASLAK (yarım kalan mesaj)
  // ==========================================
  String get _draftKey => 'chat_draft_${widget.conversationId}';

  Future<void> _loadDraft() async {
    if (!_kPersistDrafts) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_draftKey);
      if (!mounted || saved == null || saved.isEmpty) return;
      if (_controller.text.isEmpty) {
        _controller.text = saved;
        _controller.selection = TextSelection.collapsed(offset: saved.length);
      }
    } catch (_) {}
  }

  void _onDraftChanged() {
    _draftTimer?.cancel();
    final text = _controller.text;
    _draftTimer =
        Timer(const Duration(milliseconds: 500), () => _persistDraft(text));
  }

  Future<void> _persistDraft(String text) async {
    if (!_kPersistDrafts) return;
    final key = _draftKey;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (text.trim().isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, text);
      }
    } catch (_) {}
  }

  Future<void> _flushPending(_Pend p) async {
    try {
      await _service.sendMessage(widget.conversationId, p.text,
          replyToId: p.replyToId, clientId: p.clientId);
      p.failed = false;
      // Gerçek mesaj akışa düşmezse geçici kaydı yine de kaldır
      Future.delayed(const Duration(seconds: 15), () {
        if (mounted && _pend.remove(p.localId) != null) setState(() {});
      });
    } catch (e) {
      if (e is PostgrestException) {
        // Sunucu reddetti (yetki, kural vb.): yeniden deneme simgesi gösterilir
        p.failed = true;
        if (mounted) {
          _showSnack('Gönderilemedi. Mesajın yanındaki simgeye dokunun', isError: true);
        }
      } else {
        // Ağ yok: kuyruğa al, bağlantı gelince aynı kimlikle gönderilir. Balon bekliyor olarak kalır.
        await ChatOutbox.instance.add(widget.conversationId, p.text, p.replyToId, clientId: p.clientId);
        p.failed = false;
        _flushOutbox();
      }
    }
    if (mounted) setState(() {});
  }

  void _retryPending(_Pend p) {
    p.failed = false;
    setState(() {});
    unawaited(_flushPending(p));
  }

  /// Sunucudan gelen mesajlarla bekleyen (henüz onaylanmamış) mesajları birleştirir.
  List<Message> _mergePending(List<Message> real) {
    final me = _service.currentUser?.id;
    _pend.removeWhere((_, p) => real.any((m) =>
        m.senderId == me &&
        m.content == p.text &&
        m.createdAt.isAfter(p.at.subtract(const Duration(minutes: 1)))));
    final out = List<Message>.from(real);
    for (final p in _pend.values) {
      out.add(p.toMessage(me ?? '', widget.conversationId));
    }
    return out;
  }

  /// Mesajı yıldızlar ya da yıldızı kaldırır (starred_messages tablosu, kendi kaydım)
  Future<void> _toggleStar(Message m) async {
    final me = _service.currentUser?.id;
    if (me == null) return;
    final id = m.id.toString();
    try {
      final client = Supabase.instance.client;
      final existing = await client
          .from('starred_messages')
          .select('message_id')
          .eq('user_id', me)
          .eq('message_id', id)
          .maybeSingle();
      if (existing != null) {
        await client.from('starred_messages').delete().eq('user_id', me).eq('message_id', id);
        _showSnack('Yıldız kaldırıldı');
      } else {
        await client.from('starred_messages').insert({'user_id': me, 'message_id': id});
        _showSnack('Mesaj yıldızlandı');
      }
    } catch (e) {
      _showSnack('Yıldızlanamadı: $e', isError: true);
    }
  }

  /// Son mesaj: mine true ise benim, false ise karşı tarafın, null ise herhangi biri
  Message? _lastMessage({required bool? mine}) {
    final me = _service.currentUser?.id;
    for (final m in _messages.reversed) {
      if (m.isDeleted) continue;
      if (mine == null) return m;
      final isMine = m.senderId == me;
      if (isMine == mine) return m;
    }
    return null;
  }

  void _toggleEmoji() {
    setState(() => _showEmoji = !_showEmoji);
    if (_showEmoji) {
      _inputFocus.unfocus();
    } else {
      _inputFocus.requestFocus();
    }
  }

  /// İmleç konumuna emoji ekler (seçili metin varsa onun yerine).
  static const String _recentKey = 'recent_emojis_v1';
  List<String> _recentEmojis = [];

  Future<void> _loadRecentEmojis() async {
    final p = await SharedPreferences.getInstance();
    final list = p.getStringList(_recentKey) ?? [];
    if (mounted) setState(() => _recentEmojis = list);
  }

  /// Kullanılan emojiyi son kullanılanların başına alır (en fazla 16)
  Future<void> _rememberEmoji(String emoji) async {
    final list = [emoji, ..._recentEmojis.where((e) => e != emoji)].take(16).toList();
    if (mounted) setState(() => _recentEmojis = list);
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_recentKey, list);
  }

  void _insertEmoji(String emoji) {
    _rememberEmoji(emoji);
    final v = _controller.value;
    final len = v.text.length;
    var start = v.selection.isValid ? v.selection.start : len;
    var end = v.selection.isValid ? v.selection.end : len;
    if (start < 0) start = len;
    if (end < 0) end = len;
    final text = v.text.replaceRange(start, end, emoji);
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
  }

  Widget _buildEmojiPanel() {
    final c = context.appColors;
    return Container(
      height: 260,
      color: c.surface,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(
              children: [
                _panelChip(c, 'Emoji', 0),
                const SizedBox(width: AppSpace.s8),
                _panelChip(c, 'Çıkartma', 1),
              ],
            ),
          ),
          Expanded(child: _panelTab == 0 ? _emojiGrid(c) : _stickerGrid(c)),
        ],
      ),
    );
  }

  Widget _panelChip(AppColors c, String label, int idx) {
    final on = _panelTab == idx;
    return GestureDetector(
      onTap: () => setState(() => _panelTab = idx),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s14, vertical: AppSpace.s6),
        decoration: BoxDecoration(
          color: on ? c.primary : c.surfaceVariant,
          borderRadius: AppR.r16,
        ),
        child: Text(label,
            style: TextStyle(
                color: on ? Colors.white : c.textSecondary, fontWeight: FontWeight.w600, fontSize: AppFont.f13)),
      ),
    );
  }

  Widget _emojiGrid(AppColors c) {
    return GridView.builder(
      padding: const EdgeInsets.all(AppSpace.s8),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 46,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
      ),
      itemCount: _recentEmojis.length + _kEmojis.length,
      itemBuilder: (_, i) {
        final emoji = i < _recentEmojis.length
            ? _recentEmojis[i]
            : _kEmojis[i - _recentEmojis.length];
        return InkWell(
          borderRadius: AppR.r8,
          onTap: () => _insertEmoji(emoji),
          child: Center(child: Text(emoji, style: const TextStyle(fontSize: AppFont.f24))),
        );
      },
    );
  }

  Widget _stickerGrid(AppColors c) {
    _stickersFuture ??= StickerService.instance.mine();
    return FutureBuilder<List<UserSticker>>(
      future: _stickersFuture,
      builder: (context, snap) {
        final mine = snap.data ?? const <UserSticker>[];
        final total = kStickers.length + mine.length + 1;
        return GridView.builder(
          padding: const EdgeInsets.all(AppSpace.s12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 6,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemCount: total,
          itemBuilder: (_, i) {
            if (i < kStickers.length) {
              return GestureDetector(
                onTap: () => _sendSticker(kStickers[i].id),
                child: Center(child: _stickerWidget(kStickers[i].id, size: 46)),
              );
            }
            final j = i - kStickers.length;
            if (j < mine.length) {
              final s = mine[j];
              return GestureDetector(
                onTap: () => _sendCustomSticker(s.path),
                onLongPress: () => _deleteCustomSticker(s),
                child: Center(child: _customStickerWidget(s.path, size: 46)),
              );
            }
            return GestureDetector(
              onTap: _addCustomSticker,
              child: Center(
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: c.surfaceVariant,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.border),
                  ),
                  child: Icon(AppIcons.plus, color: c.primary, size: 22),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Çıkartmayı gönderir: metin olarak ":sticker:<id>:" gider (şifreli, mevcut mesaj yolu).
  void _sendSticker(String id) {
    setState(() => _showEmoji = false);
    _controller.text = ':sticker:$id:';
    _send();
  }

  /// Kendi çıkartmam: metin olarak ":stk:<yol>:" gider, alıcı aynı depodan görür.
  void _sendCustomSticker(String path) {
    setState(() => _showEmoji = false);
    _controller.text = ':stk:$path:';
    _send();
  }

  Future<void> _addCustomSticker() async {
    final file = await MediaPicker.pickImage(maxWidth: 512, imageQuality: 90);
    if (file == null) return;
    try {
      await StickerService.instance.addFromFile(file);
      if (!mounted) return;
      setState(() => _stickersFuture = StickerService.instance.mine());
      _showSnack('Çıkartma eklendi');
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Future<void> _deleteCustomSticker(UserSticker s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Çıkartma silinsin mi?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await StickerService.instance.remove(s);
      if (!mounted) return;
      setState(() => _stickersFuture = StickerService.instance.mine());
    } catch (e) {
      _showSnack('Silinemedi: $e', isError: true);
    }
  }

  Future<void> _saveReceivedSticker(String path) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Çıkartma eklensin mi?'),
        content: const Text('Bu çıkartma kendi çıkartmalarınıza eklenecek.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ekle')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await StickerService.instance.copyFromPath(path);
      if (mounted) {
        setState(() => _stickersFuture = StickerService.instance.mine());
        _showSnack('Çıkartma eklendi');
      }
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Widget _customStickerWidget(String path, {double size = 72}) {
    return CachedNetworkImage(
      imageUrl: StickerService.instance.publicUrl(path),
      width: size,
      height: size,
      fit: BoxFit.contain,
      placeholder: (_, __) => SizedBox(width: size, height: size),
      errorWidget: (_, __, ___) => Icon(AppIcons.imageOff, size: size * 0.5),
    );
  }

  Widget _stickerWidget(String id, {double size = 72}) {
    final s = kStickers.firstWhere((e) => e.id == id, orElse: () => kStickers.first);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: s.colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(s.icon, color: Colors.white, size: size * 0.5),
    );
  }

  // ==========================================
  // PARTİ 2: SOHBET AYARLARI, KUYRUK, ARKA PLAN
  // ==========================================
  String get _wallpaperKey => 'chat_wallpaper_${widget.conversationId}';

  Future<void> _loadRoomSettings() async {
    try {
      final muted = await _service.getMuted(widget.conversationId);
      final receipts = await _service.getReadReceipts(widget.conversationId);
      final secs = await _service.getDisappearing(widget.conversationId);
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _muted = muted;
        _receipts = receipts;
        _disappear = secs;
        _wallpaper = prefs.getString(_wallpaperKey);
      });
    } catch (_) {}
  }

  Future<void> _flushOutbox() async {
    await ChatOutbox.instance.flush(_service, conversationId: widget.conversationId);
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _loadServerPrefs() async {
    try {
      final row = await ChatPrefsService.instance.load(widget.conversationId);
      if (row == null || !mounted) return;
      final wp = row['wallpaper'] as String?;
      setState(() {
        _wallpaper = wp;
      });
      final prefs = await SharedPreferences.getInstance();
      if (wp == null) {
        await prefs.remove(_wallpaperKey);
      } else {
        await prefs.setString(_wallpaperKey, wp);
      }
    } catch (_) {}
  }

  /// Duvar kağıdını ayarlar: 'preset:<ad>', 'url:<adres>' ya da null (kaldır).
  Future<void> _setWallpaperValue(String? value) async {
    setState(() => _wallpaper = value);
    final prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove(_wallpaperKey);
    } else {
      await prefs.setString(_wallpaperKey, value);
    }
    try {
      if (value == null) {
        await ChatPrefsService.instance
            .save(widget.conversationId, clearWallpaper: true);
      } else {
        await ChatPrefsService.instance
            .save(widget.conversationId, wallpaper: value);
      }
    } catch (e) {
      _showSnack('Sunucuya kaydedilemedi: $e', isError: true);
    }
  }

  BoxDecoration? _wallpaperDecoration() {
    final p = _wallpaper;
    if (p == null) return null;
    if (p.startsWith('preset:')) {
      final key = p.substring(7);
      if (key == 'tema') {
        final c = context.appColors;
        return BoxDecoration(
          gradient: LinearGradient(
            colors: [c.background, c.surface],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        );
      }
      final colors = kWallpaperPresets[key];
      if (colors == null) return null;
      return BoxDecoration(
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      );
    }
    if (p.startsWith('url:')) {
      return BoxDecoration(
        image: DecorationImage(
          image: CachedNetworkImageProvider(p.substring(4)),
          fit: BoxFit.cover,
          colorFilter:
              ColorFilter.mode(Colors.black.withOpacity(0.35), BlendMode.darken),
        ),
      );
    }
    // Eski yerel dosya kayıtları (yalnızca bu cihazda geçerli)
    if (!File(p).existsSync()) return null;
    return BoxDecoration(
      image: DecorationImage(
        image: FileImage(File(p)),
        fit: BoxFit.cover,
        colorFilter:
            ColorFilter.mode(Colors.black.withOpacity(0.35), BlendMode.darken),
      ),
    );
  }

  void _showPresetPicker() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.appColors.surface,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s20),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final e in kWallpaperPresets.entries)
                GestureDetector(
                  onTap: () {
                    Navigator.pop(ctx);
                    _setWallpaperValue('preset:${e.key}');
                  },
                  child: Container(
                    width: 64,
                    height: 96,
                    decoration: BoxDecoration(
                      borderRadius: AppR.r12,
                      gradient: LinearGradient(
                        colors: e.value,
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      border: Border.all(color: context.appColors.border),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  BoxDecoration? _legacyWallpaperDecoration() {
    final p = _wallpaper;
    if (p == null || !File(p).existsSync()) return null;
    return BoxDecoration(
      image: DecorationImage(
        image: FileImage(File(p)),
        fit: BoxFit.cover,
        colorFilter:
            ColorFilter.mode(Colors.black.withOpacity(0.35), BlendMode.darken),
      ),
    );
  }

  Future<void> _pickWallpaper() async {
    final picked = await MediaPicker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;
    try {
      _showSnack('Arka plan yükleniyor...');
      final url = await ChatPrefsService.instance
          .uploadWallpaper(File(picked.path), widget.conversationId);
      await _setWallpaperValue('url:$url');
    } catch (e) {
      _showSnack('Yüklenemedi: $e', isError: true);
    }
  }

  Future<void> _removeWallpaper() => _setWallpaperValue(null);

  String _disappearLabel(int? secs) {
    if (secs == null) return 'Kapalı';
    if (secs == 86400) return '24 saat';
    if (secs == 604800) return '7 gün';
    return '$secs sn';
  }

  /// Mesajı zamanla: tarih ve saat seçilir, mesaj şifreli olarak kaydedilir
  Future<void> _scheduleFlow() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 10))),
    );
    if (time == null || !mounted) return;
    final when = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    try {
      await _service.scheduleMessage(widget.conversationId, text, when);
      _controller.clear();
      _showSnack('Mesaj zamanlandı');
    } catch (e) {
      _showSnack('Zamanlanamadı: $e', isError: true);
    }
  }

  /// Bu sohbetteki bekleyen zamanlanmış mesajları listeler, iptal edilebilir
  Future<void> _showScheduledList() async {
    final items = await _service.listScheduled(widget.conversationId);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Zamanlanmış mesajlar'),
          content: SizedBox(
            width: 320,
            child: items.isEmpty
                ? const Text('Bekleyen zamanlanmış mesaj yok.')
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final it in items)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(_fmtDate(DateTime.parse(it['scheduled_at'].toString()).toLocal())),
                          subtitle: const Text('Şifreli mesaj'),
                          trailing: IconButton(
                            icon: Icon(AppIcons.x, color: context.appColors.textSecondary),
                            onPressed: () async {
                              await _service.cancelScheduled(it['id'].toString());
                              items.remove(it);
                              setD(() {});
                            },
                          ),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
          ],
        ),
      ),
    );
  }

  String _fmtDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  /// Bu sohbeti / grubu kilitler ya da kilidini kaldırır
  Future<void> _toggleRoomLock() async {
    final now = await ChatLock.instance.toggleConversationLock(context, widget.conversationId);
    if (now == null || !mounted) return;
    _showSnack(now
        ? (widget.isGroup ? 'Grup kilitlendi' : 'Sohbet kilitlendi')
        : 'Kilit kaldırıldı');
  }

  void _showRoomSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.appColors.border,
                  borderRadius: AppR.r2,
                ),
              ),
              ListTile(
                leading: Icon(AppIcons.clock, color: context.appColors.primary),
                title: Text('Zamanlanmış mesajlar', style: TextStyle(color: context.appColors.textPrimary)),
                subtitle: Text('Bekleyen mesajları gör ya da iptal et',
                    style: TextStyle(color: context.appColors.textSecondary)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showScheduledList();
                },
              ),
              ListTile(
                leading: Icon(AppIcons.image, color: context.appColors.primary),
                title: Text('Medya galerisi', style: TextStyle(color: context.appColors.textPrimary)),
                subtitle: Text('Bu sohbetteki fotoğraf ve videolar',
                    style: TextStyle(color: context.appColors.textSecondary)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ConversationGalleryPage(
                      conversationId: widget.conversationId,
                      items: List<Message>.from(_messages),
                    ),
                  ));
                },
              ),
              ListTile(
                leading: Icon(AppIcons.lock, color: context.appColors.primary),
                title: Text(widget.isGroup ? 'Grubu kilitle / kilidi kaldır' : 'Sohbeti kilitle / kilidi kaldır',
                    style: TextStyle(color: context.appColors.textPrimary)),
                subtitle: Text('Kilitli sohbet her açılışta PIN ister',
                    style: TextStyle(color: context.appColors.textSecondary)),
                onTap: () {
                  Navigator.pop(ctx);
                  _toggleRoomLock();
                },
              ),
              ListTile(
                leading: Icon(AppIcons.timer, color: context.appColors.primary),
                title: Text('Kaybolan mesajlar',
                    style: TextStyle(color: context.appColors.textPrimary)),
                subtitle: Text(_disappearLabel(_disappear),
                    style: TextStyle(color: context.appColors.textSecondary)),
                onTap: () async {
                  final picked = await showModalBottomSheet<int?>(
                    context: ctx,
                    backgroundColor: context.appColors.surface,
                    builder: (c2) => SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final opt in <MapEntry<String, int?>>[
                            const MapEntry('Kapalı', null),
                            const MapEntry('24 saat', 86400),
                            const MapEntry('7 gün', 604800),
                          ])
                            ListTile(
                              title: Text(opt.key,
                                  style: TextStyle(
                                      color: context.appColors.textPrimary)),
                              trailing: _disappear == opt.value
                                  ? Icon(AppIcons.check,
                                      color: context.appColors.primary)
                                  : null,
                              onTap: () => Navigator.pop(c2, opt.value),
                            ),
                        ],
                      ),
                    ),
                  );
                  if (!mounted) return;
                  if (picked != _disappear || picked == null) {
                    try {
                      await _service.setDisappearing(widget.conversationId, picked);
                      if (!mounted) return;
                      setState(() => _disappear = picked);
                      setS(() {});
                      _showSnack('Kaybolan mesaj: ${_disappearLabel(picked)}');
                    } catch (e) {
                      _showSnack('Hata: $e', isError: true);
                    }
                  }
                },
              ),
              SwitchListTile(
                secondary: Icon(AppIcons.bellOff,
                    color: context.appColors.primary),
                activeColor: context.appColors.primary,
                title: Text('Sessize al',
                    style: TextStyle(color: context.appColors.textPrimary)),
                subtitle: Text('Bu sohbetten bildirim gelmez',
                    style: TextStyle(color: context.appColors.textSecondary)),
                value: _muted,
                onChanged: (v) async {
                  try {
                    await _service.setMuted(widget.conversationId, v);
                    if (!mounted) return;
                    setState(() => _muted = v);
                    setS(() {});
                  } catch (e) {
                    _showSnack('Hata: $e', isError: true);
                  }
                },
              ),
              SwitchListTile(
                secondary: Icon(AppIcons.eye, color: context.appColors.primary),
                activeColor: context.appColors.primary,
                title: Text('Okundu bilgisi',
                    style: TextStyle(color: context.appColors.textPrimary)),
                subtitle: Text('Kapalıyken bu sohbette okuduğunuzu karşı taraf görmez',
                    style: TextStyle(color: context.appColors.textSecondary)),
                value: _receipts,
                onChanged: (v) async {
                  try {
                    await _service.setReadReceipts(widget.conversationId, v);
                    if (!mounted) return;
                    setState(() => _receipts = v);
                    setS(() {});
                  } catch (e) {
                    _showSnack('Hata: $e', isError: true);
                  }
                },
              ),
              ListTile(
                leading: Icon(AppIcons.image, color: context.appColors.primary),
                title: Text('Sohbet arka planı',
                    style: TextStyle(color: context.appColors.textPrimary)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _pickWallpaper();
                },
              ),
              ListTile(
                leading: Icon(AppIcons.palette, color: context.appColors.primary),
                title: Text('Hazır arka planlar',
                    style: TextStyle(color: context.appColors.textPrimary)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showPresetPicker();
                },
              ),
              if (_wallpaper != null)
                ListTile(
                  leading: const Icon(AppIcons.trash2, color: Colors.redAccent),
                  title: const Text('Arka planı kaldır',
                      style: TextStyle(color: Colors.redAccent)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _removeWallpaper();
                  },
                ),
              const SizedBox(height: AppSpace.s8),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // PARTİ 1: TEPKİLER
  // ==========================================
  void _subscribeReactionsAndPins() {
    _reactChannel = Supabase.instance.client
        .channel('react-${widget.conversationId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'message_reactions',
          callback: (_) => _loadReactions(),
        )
        .subscribe();
    _metaChannel = Supabase.instance.client
        .channel('meta-${widget.conversationId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'conversations',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.conversationId,
          ),
          callback: (_) => _loadPinned(),
        )
        .subscribe();
  }

  Future<void> _loadReactions() async {
    final ids = _messages.map((m) => m.id.toString()).toList();
    if (ids.isEmpty) return;
    final rows = await _service.getReactions(ids);
    if (!mounted) return;
    final map = <String, Map<String, List<String>>>{};
    for (final r in rows) {
      final mid = r['message_id'].toString();
      final emoji = r['emoji'].toString();
      map.putIfAbsent(mid, () => {}).putIfAbsent(emoji, () => []).add(
          r['user_id'].toString());
    }
    setState(() => _reactionUsers = map);
    LocalCache.saveReactions(widget.conversationId, map);
  }

  Future<void> _toggleReaction(dynamic messageId, String emoji) async {
    try {
      await _service.toggleReaction(messageId.toString(), emoji);
      _loadReactions();
    } catch (e) {
      _showSnack('Tepki eklenemedi: $e', isError: true);
    }
  }

  Widget _buildReactionChips(Message msg) {
    final byEmoji = _reactionUsers[msg.id.toString()];
    if (byEmoji == null || byEmoji.isEmpty || msg.isDeleted) {
      return const SizedBox.shrink();
    }
    final me = _service.currentUser?.id;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s4),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: byEmoji.entries.map((e) {
          final mine = e.value.contains(me);
          return GestureDetector(
            onTap: () => _toggleReaction(msg.id, e.key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s6, vertical: AppSpace.s2),
              decoration: BoxDecoration(
                color: mine
                    ? context.appColors.primary.withOpacity(0.25)
                    : context.appColors.surface,
                borderRadius: AppR.r12,
                border: Border.all(
                    color: mine ? context.appColors.primary : context.appColors.border),
              ),
              child: Text(
                '${e.key} ${e.value.length}',
                style: TextStyle(
                    color: context.appColors.textPrimary, fontSize: AppFont.f12),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ==========================================
  // PARTİ 1: SABİTLEME
  // ==========================================
  Future<void> _loadPinned() async {
    try {
      final id = await _service.getPinnedMessageId(widget.conversationId);
      if (!mounted) return;
      setState(() => _pinnedId = id);
    } catch (_) {}
  }

  Future<void> _setPinned(String? messageId) async {
    try {
      await _service.setPinnedMessage(widget.conversationId, messageId);
      if (!mounted) return;
      setState(() => _pinnedId = messageId);
      _showSnack(messageId == null ? 'Sabitleme kaldırıldı' : 'Mesaj sabitlendi');
    } catch (e) {
      _showSnack('Hata: $e', isError: true);
    }
  }

  Widget _buildPinnedBanner() {
    final id = _pinnedId;
    if (id == null) return const SizedBox.shrink();
    Message? m;
    for (final x in _messages) {
      if (x.id.toString() == id) {
        m = x;
        break;
      }
    }
    return Material(
      color: context.appColors.surface,
      child: InkWell(
        onTap: m == null ? null : () => _scrollToMessage(m!.id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
          child: Row(
            children: [
              Icon(AppIcons.pin, size: 16, color: context.appColors.primary),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  m == null ? 'Sabitlenen mesaj' : _previewText(m),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: context.appColors.textPrimary, fontSize: AppFont.f13),
                ),
              ),
              IconButton(
                tooltip: 'Sabitlemeyi kaldır',
                icon: Icon(AppIcons.x,
                    size: 18, color: context.appColors.textSecondary),
                onPressed: () => _setPinned(null),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // PARTİ 1: İLETME
  // ==========================================
  Future<void> _showForwardSheet(Message m) async {
    List<Map<String, dynamic>> convs;
    try {
      convs = await _service.getMyConversationsWithUnread();
    } catch (_) {
      _showSnack('Sohbetler yüklenemedi', isError: true);
      return;
    }
    convs = convs
        .where((c) => c['conversation_id'].toString() != widget.conversationId)
        .toList();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: AppSpace.s12),
          children: [
            Padding(
              padding: EdgeInsets.all(AppSpace.s16),
              child: Text('Şuraya ilet',
                  style: TextStyle(
                      color: context.appColors.textPrimary,
                      fontSize: AppFont.f16,
                      fontWeight: FontWeight.bold)),
            ),
            if (convs.isEmpty)
              Padding(
                padding: EdgeInsets.all(AppSpace.s16),
                child: Text('İletilecek başka sohbet yok',
                    style: TextStyle(color: context.appColors.textSecondary)),
              ),
            ...convs.map((c) {
              final isGroup = c['is_group'] == true;
              final name = isGroup
                  ? (c['group_name'] ?? 'Grup').toString()
                  : (c['other_user']?['username'] ?? 'Sohbet').toString();
              return ListTile(
                leading: Icon(
                    isGroup ? AppIcons.users : AppIcons.user,
                    color: context.appColors.primary),
                title: Text(name,
                    style: TextStyle(color: context.appColors.textPrimary)),
                onTap: () async {
                  Navigator.pop(ctx);
                  try {
                    await _service.forwardMessage(
                        c['conversation_id'].toString(), m);
                    _showSnack('Mesaj iletildi');
                  } catch (e) {
                    _showSnack('İletilemedi: $e', isError: true);
                  }
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // PARTİ 1: MESAJ ARAMA
  // ==========================================
  void _showSearchSheet() {
    final controller = TextEditingController();
    final deep = <Message>[];
    var busy = false;
    var deepDone = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final c = context.appColors;
          final q = controller.text.trim().toLowerCase();

          // Yüklü mesajlarda arama
          final loaded = q.isEmpty
              ? <Message>[]
              : _messages
                  .where((m) => !m.isDeleted && (m.content ?? '').toLowerCase().contains(q))
                  .toList()
                  .reversed
                  .toList();
          final loadedIds = loaded.map((m) => m.id).toSet();
          final olderHits = deep.where((m) => !loadedIds.contains(m.id)).toList();
          final results = [...loaded, ...olderHits];

          // Geçmişte arama: eski mesajları sayfa sayfa çekip çözer (en fazla ~1000 mesaj)
          Future<void> deepSearch() async {
            final query = controller.text.trim().toLowerCase();
            if (query.isEmpty || _messages.isEmpty) return;
            setS(() {
              busy = true;
              deepDone = false;
              deep.clear();
            });
            var before = _createdAtOf(_messages.first) ?? DateTime.now();
            for (var page = 0; page < 10 && mounted; page++) {
              final older = await _service.getOlderMessagesDecrypted(widget.conversationId, before);
              if (older.isEmpty) break;
              for (final m in older.reversed) {
                if (!m.isDeleted && (m.content ?? '').toLowerCase().contains(query)) {
                  deep.add(m);
                }
              }
              before = _createdAtOf(older.first) ?? before;
              if (ctx.mounted) setS(() {});
              if (deep.length >= 100) break;
            }
            if (ctx.mounted) {
              setS(() {
                busy = false;
                deepDone = true;
              });
            }
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.6,
              child: Column(
                children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    style: TextStyle(color: c.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Mesajlarda ara...',
                      prefixIcon: Icon(AppIcons.search, color: c.textSecondary),
                    ),
                    onChanged: (_) => setS(() {}),
                  ),
                  const SizedBox(height: AppSpace.s4),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: busy ? null : deepSearch,
                        icon: Icon(AppIcons.history, color: c.primary, size: 18),
                        label: Text(
                          busy ? 'Geçmiş taranıyor...' : 'Geçmişte ara',
                          style: TextStyle(color: c.primary),
                        ),
                      ),
                      if (busy)
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: c.primary),
                        ),
                      const Spacer(),
                      if (deepDone)
                        Text('${deep.length} geçmiş sonuç',
                            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                    ],
                  ),
                  const SizedBox(height: AppSpace.s4),
                  Expanded(
                    child: results.isEmpty
                        ? Center(
                            child: Text(
                              q.isEmpty ? 'Aramak için yazın' : 'Sonuç yok',
                              style: TextStyle(color: c.textSecondary),
                            ),
                          )
                        : ListView.builder(
                            itemCount: results.length,
                            itemBuilder: (_, i) {
                              final m = results[i];
                              final when = _createdAtOf(m);
                              final isLoaded = _messages.any((x) => x.id == m.id);
                              return ListTile(
                                title: Text(
                                  m.content ?? '',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: c.textPrimary),
                                ),
                                subtitle: Text(
                                  when == null
                                      ? ''
                                      : DateFormat('dd.MM.yyyy HH:mm').format(when),
                                  style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12),
                                ),
                                onTap: () {
                                  if (isLoaded) {
                                    Navigator.pop(ctx);
                                    _scrollToMessage(m.id);
                                  } else {
                                    showDialog<void>(
                                      context: ctx,
                                      builder: (dctx) => AlertDialog(
                                        backgroundColor: c.surface,
                                        title: Text(
                                          when == null
                                              ? 'Eski mesaj'
                                              : DateFormat('dd.MM.yyyy HH:mm').format(when),
                                          style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13),
                                        ),
                                        content: Text(m.content ?? '',
                                            style: TextStyle(color: c.textPrimary, height: 1.4)),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(dctx),
                                            child: const Text('Kapat'),
                                          ),
                                        ],
                                      ),
                                    );
                                  }
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _startReply(Message m) {
    if (m.isDeleted) return;
    setState(() => _replyTo = m);
    _inputFocus.requestFocus();
  }

  // ==========================================
  // MESAJLAR
  // ==========================================
  /// Açılışta önbellekteki son mesajları hemen göster (sunucu beklenmez).
  Future<void> _loadCachedMessages() async {
    // Tepkiler de önbellekten hemen gösterilir
    final cachedReactions = await LocalCache.loadReactions(widget.conversationId);
    if (mounted && cachedReactions.isNotEmpty && _reactionUsers.isEmpty) {
      setState(() => _reactionUsers = cachedReactions);
    }
    final cached = await LocalCache.loadMessages(widget.conversationId);
    if (!mounted || cached.isEmpty || _messages.isNotEmpty) return;
    setState(() {
      _messages = cached;
      _isLoading = false;
    });
    _settleThenShow();
  }

  void _subscribeToMessages() {
    // Mesajlar veri sağlayıcıdan (data_providers.dart) canlı olarak gelir
    _messagesSub = ref.listenManual<AsyncValue<List<Message>>>(
      messagesStreamProvider(widget.conversationId),
      (prev, next) {
        next.when(
          data: _onMessages,
          loading: () {},
          error: (e, _) {
            if (!mounted) return;
            setState(() => _isLoading = false);
            _showSnack('Mesajlar yüklenemedi: $e', isError: true);
          },
        );
      },
    );
  }

  /// Canlı mesaj güncellemesi: liste, kaydırma ve okundu bilgisi
  void _onMessages(List<Message> msgs) {
    if (!mounted) return;
    if (!mounted) return;

    final myId = _service.currentUser?.id;
    final wasNearBottom = _isNearBottom();
    final oldLastId = _messages.isNotEmpty ? _messages.last.id : null;
    final hasNewLast = msgs.isNotEmpty && msgs.last.id != oldLastId;
    final lastIsMine = msgs.isNotEmpty && msgs.last.senderId == myId;
    final lastIsFromOther = msgs.isNotEmpty && !lastIsMine;

    setState(() {
      _messages = _mergePending(msgs);
      _isLoading = false;
      if (hasNewLast && lastIsFromOther) {
        _isOtherTyping = false;
        if (!wasNearBottom) _newWhileAway++;
      }
    });

    if (_firstLoad) {
      _firstLoad = false;
      _settleThenShow();
    } else if (hasNewLast && (wasNearBottom || lastIsMine)) {
      _scrollToBottom(animated: false);
    }

    LocalCache.saveMessages(widget.conversationId, msgs);
    _markIncomingAsRead(msgs, myId);
    if (hasNewLast) _loadReactions();
  }

  /// Gelen mesaj varsa sohbeti okundu olarak işaretler (en fazla 1 sn'de bir).
  void _markIncomingAsRead(List<Message> msgs, String? myId) {
    if (!_isForeground) return;
    final hasIncoming = msgs.any((m) => m.senderId != myId);
    if (!hasIncoming) return;
    _markRead();
  }

  void _markRead() {
    // Son okunma zamanı alınmadan okundu işaretlenmez (ayırıcının doğru çalışması için)
    if (!_lastReadFetched) return;
    // Okundu bilgisi kapalıyken mesajlar okundu işaretlenmez
    if (!AppSettings.instance.showReadReceipts) return;
    if (!_isForeground) return;
    if (_markReadDebounce?.isActive ?? false) return;
    _markReadDebounce = Timer(const Duration(seconds: 1), () {});
    _service
        .markConversationRead(widget.conversationId)
        .then((_) => _refreshOtherReadAt());
  }

  // ==========================================
  // GÖRÜLDÜ (karşı tarafın okuma zamanı)
  // ==========================================
  void _subscribeToReads() {
    _readChannel = Supabase.instance.client
        .channel('read-${widget.conversationId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'conversation_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: widget.conversationId,
          ),
          callback: (_) => _refreshOtherReadAt(),
        )
        .subscribe();
  }

  String get _title => widget.isGroup
      ? (_groupNameOverride ?? widget.groupName ?? widget.otherUser.username)
      : widget.otherUser.username;

  /// Birebir sohbette sesli ya da görüntülü arama başlatır
  Future<void> _startDirectCall({required bool video}) async {
    try {
      await MeetService.instance.startCall(
        toId: widget.otherUser.id,
        toName: widget.otherUser.username,
        video: video,
      );
    } catch (e) {
      _showSnack('Arama başlatılamadı: $e', isError: true);
    }
  }

  /// Grup araması seçenekleri: sesli ya da görüntülü
  void _showGroupCallSheet() {
    final c = context.appColors;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: Icon(AppIcons.phone, color: c.primary),
              title: Text('Sesli grup araması', style: TextStyle(color: c.textPrimary)),
              onTap: () {
                Navigator.pop(ctx);
                _startGroupCallFromRoom(video: false);
              },
            ),
            ListTile(
              leading: Icon(AppIcons.video, color: c.primary),
              title: Text('Görüntülü grup araması', style: TextStyle(color: c.textPrimary)),
              onTap: () {
                Navigator.pop(ctx);
                _startGroupCallFromRoom(video: true);
              },
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  /// Grup üyelerine davet göndererek grup araması başlatır (en fazla 8 kişi)
  Future<void> _startGroupCallFromRoom({required bool video}) async {
    final me = _service.currentUser?.id;
    if (me == null) return;
    final others = _memberNames.keys.where((id) => id != me).toList();
    if (others.isEmpty) {
      _showSnack('Aramak için grupta başka üye yok', isError: true);
      return;
    }
    try {
      await MeetService.instance.startGroupCall(memberIds: [me, ...others], video: video);
    } catch (e) {
      _showSnack('Arama başlatılamadı: $e', isError: true);
    }
  }

  Future<void> _loadGroupMembers() async {
    final list = await _service.getGroupMembers(widget.conversationId);
    if (!mounted) return;
    setState(() {
      _memberNames = {for (final p in list) p.id: p.username};
      _memberAvatars
        ..clear()
        ..addAll({
          for (final p in list)
            if (p.avatarUrl != null) p.id: p.avatarUrl!,
        });
    });
  }

  /// Grup bilgilerini açar. Ad değiştiyse başlığı günceller, gruptan ayrılındıysa sohbeti kapatır.
  Future<void> _openGroupInfo() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => GroupInfoPage(
          conversationId: widget.conversationId,
          groupName: _title,
          createdBy: widget.groupCreatedBy,
        ),
      ),
    );
    if (!mounted || result == null) return;
    if (result == kGroupLeft) {
      Navigator.pop(context);
      return;
    }
    setState(() => _groupNameOverride = result);
    _loadGroupMembers();
  }

  Future<void> _refreshOtherReadAt() async {
    if (widget.isGroup) return; // grupta tek bir karşı taraf yok
    final t = await _service.getOtherReadAt(widget.conversationId);
    if (!mounted || t == _otherReadAt) return;
    setState(() => _otherReadAt = t);
  }

  /// Karşı taraf bu mesajı okudu mu? (mesaj zamanı <= karşının son okuma zamanı)
  bool _isReadByOther(Message m) {
    final r = _otherReadAt;
    final c = _createdAtOf(m);
    if (r == null || c == null) return false;
    return !c.isAfter(r);
  }

  // ==========================================
  // YAZIYOR... GÖSTERGESİ
  // ==========================================
  void _subscribeToTyping() {
    _typingChannel = _service.subscribeToTyping(
      widget.conversationId,
      (username) {
        if (!mounted) return;
        setState(() {
          _isOtherTyping = true;
          _typingName = username;
        });
        _typingTimer?.cancel();
        _typingTimer = Timer(const Duration(seconds: 4), () {
          if (mounted) setState(() => _isOtherTyping = false);
        });
      },
    );
  }

  /// Input bar'daki TextField'ın onChanged'ine bağlı.
  DateTime? _lastTypingSent;

  /// Yazarken her 2 saniyede bir "yazıyor" olayı gönderir (duraklamayı beklemez).
  void _onTyping(String text) {
    if (widget.isGroup) {
      final q = RegExp(r'@([^\s@]*)$').firstMatch(text)?.group(1);
      if (q != _mentionQuery) setState(() => _mentionQuery = q);
    }
    if (text.trim().isEmpty) return;
    final now = DateTime.now();
    if (_lastTypingSent == null ||
        now.difference(_lastTypingSent!) > const Duration(seconds: 2)) {
      _lastTypingSent = now;
      _sendTypingEvent();
    }
  }

  Widget _buildMentionList() {
    if (!widget.isGroup || _mentionQuery == null) return const SizedBox.shrink();
    final me = _service.currentUser?.id;
    final q = (_mentionQuery ?? '').toLowerCase();
    final items = _memberNames.entries
        .where((e) => e.key != me && e.value.toLowerCase().startsWith(q))
        .take(6)
        .toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      decoration: BoxDecoration(
        color: context.appColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: items
            .map((e) => ListTile(
                  dense: true,
                  title: Text('@${e.value}',
                      style: TextStyle(color: context.appColors.textPrimary)),
                  onTap: () => _insertMention(e.value),
                ))
            .toList(),
      ),
    );
  }

  void _insertMention(String name) {
    final replaced = _controller.text
        .replaceFirst(RegExp(r'@[^\s@]*$'), '@$name ');
    _controller.value = TextEditingValue(
      text: replaced,
      selection: TextSelection.collapsed(offset: replaced.length),
    );
    setState(() => _mentionQuery = null);
  }

  Future<void> _openMemberProfile(String id) async {
    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select()
          .eq('id', id)
          .maybeSingle();
      if (row == null || !mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProfilePreviewPage(
            profile: Profile.fromJson(Map<String, dynamic>.from(row)),
          ),
        ),
      );
    } catch (_) {}
  }

  Future<void> _sendTypingEvent() async {
    // Yazıyor göstergesi kapalıysa karşı tarafa bildirilmez
    if (!AppSettings.instance.showTypingIndicator) return;
    try {
      await _service.sendTypingEvent(
        widget.conversationId,
        (_service.currentUser?.userMetadata?['username'] ??
                _service.currentUser?.email?.split('@').first ??
                'Biri')
            .toString(),
      );
    } catch (_) {}
  }

  // ==========================================
  // SCROLL
  // ==========================================
  bool _isNearBottom() {
    if (!_scroll.hasClients) return true;
    return _scroll.position.pixels >= _scroll.position.maxScrollExtent - 100;
  }

  void _setupScrollListener() {
    _scroll.addListener(() {
      if (!mounted || !_scroll.hasClients) return;
      final near = _isNearBottom();
      final show = !near;
      if (show != _showScrollToBottom || (near && _newWhileAway != 0)) {
        setState(() {
          _showScrollToBottom = show;
          if (near) _newWhileAway = 0;
        });
      }
    });
  }

  /// Grup avatarının depo yolunu alır (başlıkta göstermek için)
  Future<void> _loadGroupAvatar() async {
    if (!widget.isGroup) return;
    try {
      final row = await Supabase.instance.client
          .from('conversations')
          .select('group_avatar_url')
          .eq('id', widget.conversationId)
          .maybeSingle();
      if (mounted) setState(() => _groupAvatarPath = row?['group_avatar_url'] as String?);
    } catch (_) {}
  }

  Future<void> _loadMyLastRead() async {
    try {
      final me = _service.currentUser?.id;
      if (me == null) {
        _lastReadFetched = true;
        return;
      }
      final row = await Supabase.instance.client
          .from('conversation_members')
          .select('last_read_at')
          .eq('conversation_id', widget.conversationId)
          .eq('user_id', me)
          .maybeSingle();
      final raw = row?['last_read_at'];
      if (mounted) {
        setState(() {
          _myLastReadAt = raw == null ? null : DateTime.tryParse(raw.toString())?.toLocal();
          _lastReadFetched = true;
        });
      }
      _markRead();
    } catch (_) {
      _lastReadFetched = true;
    }
  }

  /// İlk okunmamış mesajın indeksi (yoksa null)
  int? get _unreadIndex {
    final lr = _myLastReadAt;
    final me = _service.currentUser?.id;
    if (lr == null || me == null) return null;
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      final t = _createdAtOf(m);
      if (m.senderId != me && t != null && t.isAfter(lr)) return i;
    }
    return null;
  }

  void _jumpToUnread() {
    final idx = _unreadIndex;
    if (idx == null || !_scroll.hasClients) return;
    _stickBottom = false;
    final n = _messages.length;
    final max = _scroll.position.maxScrollExtent;
    final est = n <= 1 ? 0.0 : max * (idx / (n - 1));
    _scroll.jumpTo(est.clamp(0.0, max));
    setState(() => _unreadJumpHidden = true);
    var tries = 0;
    void attempt() {
      if (!mounted) return;
      final ctx = _unreadKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, alignment: 0.2, duration: const Duration(milliseconds: 250));
      } else if (tries < 4) {
        tries++;
        Future.delayed(const Duration(milliseconds: 120), attempt);
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
  }

  Widget _unreadDivider() {
    final c = context.appColors;
    return Padding(
      key: _unreadKey,
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s10),
      child: Row(
        children: [
          Expanded(child: Divider(color: c.primary.withOpacity(0.5))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s10),
            child: Text('Yeni mesajlar',
                style: TextStyle(color: c.primary, fontSize: AppFont.f12, fontWeight: FontWeight.w700)),
          ),
          Expanded(child: Divider(color: c.primary.withOpacity(0.5))),
        ],
      ),
    );
  }

  /// Sabitleme açıksa, düzen bittikten sonra listeyi en alta indirir
  void _keepAtBottom() {
    if (!_stickBottom || _stickQueued) return;
    _stickQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _stickQueued = false;
      if (!mounted || !_stickBottom || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      if ((max - _scroll.position.pixels).abs() > 0.5) _scroll.jumpTo(max);
    });
  }

  /// Listeyi en alta oturtur (düzen sabitlenene kadar), sonra görünür yapar
  Future<void> _settleThenShow() async {
    var stable = 0;
    for (var i = 0; i < 15 && mounted; i++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_scroll.hasClients) break;
      final max = _scroll.position.maxScrollExtent;
      if ((max - _scroll.position.pixels).abs() > 0.5) {
        _scroll.jumpTo(max);
        stable = 0;
      } else {
        stable++;
        if (stable >= 2) break;
      }
    }
    if (mounted && !_listReady) setState(() => _listReady = true);
  }

  /// İlk açılışta sayfa geçişi (ör. bildirimden açılış) bitene kadar sona kaydır
  void _scrollToBottomSettled() {
    for (final ms in [0, 120, 300, 600]) {
      Future.delayed(Duration(milliseconds: ms), () {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
  }

  void _scrollToBottom({bool animated = true}) {
    _stickBottom = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      if (animated) {
        _scroll.animateTo(
          max,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      } else {
        _scroll.jumpTo(max);
      }
    });
  }

  GlobalKey _keyFor(dynamic id) =>
      _messageKeys.putIfAbsent(id, () => GlobalKey());

  /// Alıntılanan mesaja kaydırır ve kısa süre vurgular.
  Future<void> _scrollToMessage(dynamic id) async {
    final idx = _messages.indexWhere((m) => m.id == id);
    if (idx < 0 || !_scroll.hasClients) {
      _showSnack('Mesaj bulunamadı');
      return;
    }

    // Liste tembel çizilir: öğe görünene kadar yaklaşık konuma atlayıp tekrar dene
    BuildContext? target;
    for (var attempt = 0; attempt < 8; attempt++) {
      target = _messageKeys[id]?.currentContext;
      if (target != null) break;
      final max = _scroll.position.maxScrollExtent;
      final denom = _messages.length > 1 ? _messages.length - 1 : 1;
      final approx = (max * idx / denom).clamp(0.0, max).toDouble();
      _scroll.jumpTo(approx);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    target ??= _messageKeys[id]?.currentContext;

    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        alignment: 0.3,
      );
    }
    if (!mounted) return;

    setState(() => _highlightId = id);
    Timer(const Duration(milliseconds: 1200), () {
      if (mounted && _highlightId == id) setState(() => _highlightId = null);
    });
  }

  // ==========================================
  // MESAJ GÖNDERME
  // ==========================================
  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final reply = _replyTo;
    _controller.clear();
    _lastTypingSent = null;
    HapticFeedback.lightImpact();

    // Mesaj hemen ekrana eklenir, gönderim arka planda yapılır
    final p = _Pend(text, reply?.id);
    _pend[p.localId] = p;
    setState(() {
      _replyTo = null;
      _messages = [
        ..._messages,
        p.toMessage(_service.currentUser?.id ?? '', widget.conversationId),
      ];
    });
    _scrollToBottom();
    unawaited(_flushPending(p));
  }

  void _openProfilePreview() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfilePreviewPage(
          profile: widget.otherUser,
          onMessageTap: () => Navigator.pop(context),
        ),
      ),
    );
  }

  // ==========================================
  // MEDYA İŞLEMLERİ
  // ==========================================
  void _showAttachmentMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: context.appColors.border,
                  borderRadius: AppR.r2,
                ),
              ),
              const SizedBox(height: AppSpace.s20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 14,
                children: [
                  if (Platform.isAndroid || Platform.isIOS)
                    _attachOption(AppIcons.camera, 'Kamera', Colors.teal,
                        () {
                      Navigator.pop(ctx);
                      _pickImage(fromCamera: true);
                    }),
                  _attachOption(AppIcons.image, 'Fotoğraf', Colors.blueGrey, () {
                    Navigator.pop(ctx);
                    _pickImage();
                  }),
                  _attachOption(AppIcons.video, 'Video', Colors.blue, () {
                    Navigator.pop(ctx);
                    _pickVideo();
                  }),
                  _attachOption(
                      AppIcons.file, 'Dosya', Colors.orange, () {
                    Navigator.pop(ctx);
                    _pickFile();
                  }),
                  _attachOption(AppIcons.music, 'Ses', Colors.green, () {
                    Navigator.pop(ctx);
                    _pickAudioFile();
                  }),
                  _attachOption(AppIcons.image, 'GIF', Colors.pink, () {
                    Navigator.pop(ctx);
                    _showGifSearch();
                  }),
                ],
              ),
              const SizedBox(height: AppSpace.s16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _attachOption(
      IconData icon, String label, Color color, VoidCallback onTap) {
    final c = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: AppR.r18,
      child: SizedBox(
        width: 78,
        child: Column(
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: color.withOpacity(0.14),
                borderRadius: AppR.r18,
                border: Border.all(color: color.withOpacity(0.35)),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(height: AppSpace.s8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textPrimary, fontSize: AppFont.f12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickImage({bool fromCamera = false}) async {
    try {
      if (fromCamera) {
        final picked = await MediaPicker.pickImage(
          source: ImageSource.camera,
          imageQuality: 80,
          maxWidth: 1920,
          maxHeight: 1920,
        );
        if (picked == null || !mounted) return;
        final ok = await _confirmSendImage(picked);
        if (ok != true) return;
        await _uploadMedia(picked, 'image');
        return;
      }

      final files = await MediaPicker.pickMultiImage(
        imageQuality: 80,
        maxWidth: 1920,
        maxHeight: 1920,
      );
      if (files.isEmpty || !mounted) return;

      if (files.length == 1) {
        final ok = await _confirmSendImage(files.first);
        if (ok != true) return;
        await _uploadMedia(files.first, 'image');
        return;
      }

      // Birden fazla fotoğraf: aynı albüm kimliğiyle sırayla gönderilir
      final albumId = newClientMessageId();
      for (final f in files) {
        if (!mounted) return;
        await _uploadMedia(f, 'image', albumId: albumId);
      }
    } catch (e) {
      _showSnack('Fotoğraf seçilemedi: $e', isError: true);
    }
  }

  Future<bool?> _confirmSendImage(File file) {
    return showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: context.appColors.surface,
        contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        content: ClipRRect(
          borderRadius: AppR.r12,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: Image.file(file, fit: BoxFit.contain),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text('İptal',
                style: TextStyle(color: context.appColors.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child:
                Text('Gönder', style: TextStyle(color: context.appColors.primary)),
          ),
        ],
      ),
    );
  }

  Future<void> _pickVideo() async {
    try {
      final picked =
          await MediaPicker.pickVideo(source: ImageSource.gallery);
      if (picked == null) return;
      await _uploadMedia(File(picked.path), 'video');
    } catch (e) {
      _showSnack('Video seçilemedi: $e', isError: true);
    }
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles();
      final picked = result?.files.single;
      final path = picked?.path;
      if (path == null) return;
      // Orijinal dosya adı (yerel kopya .bin olabilir)
      await _uploadMedia(File(path), 'file', originalName: picked!.name);
    } catch (e) {
      _showSnack('Dosya seçilemedi: $e', isError: true);
    }
  }

  Future<void> _pickAudioFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.audio,
      );
      final picked = result?.files.single;
      final path = picked?.path;
      if (path == null) return;
      await _uploadMedia(File(path), 'audio', originalName: picked!.name);
    } catch (e) {
      _showSnack('Ses dosyası seçilemedi: $e', isError: true);
    }
  }

  Future<void> _uploadMedia(File file, String type,
      {bool deleteAfter = false, String? albumId, String? originalName}) async {
    if (_isUploading) {
      _showSnack('Önceki yükleme devam ediyor');
      return;
    }

    setState(() => _isUploading = true);
    final reply = _replyTo;

    try {
      final size = await file.length();
      if (size > _maxUploadBytes) {
        _showSnack(
          'Dosya çok büyük (en fazla ${_maxUploadBytes ~/ (1024 * 1024)} MB)',
          isError: true,
        );
        return;
      }

      await _service.sendEncryptedMedia(
        originalName: originalName,
        conversationId: widget.conversationId,
        type: type,
        file: file,
        replyToId: reply?.id,
        albumId: albumId,
      );
      if (mounted) setState(() => _replyTo = null);
    } catch (e) {
      _showSnack('Hata: $e', isError: true);
    } finally {
      if (deleteAfter) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
      if (mounted) setState(() => _isUploading = false);
    }
  }

  // ==========================================
  // GIF ARAMA (Supabase Edge Function)
  // ==========================================
  Future<void> _showGifSearch() async {
    final selectedGifUrl = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _GifSearchSheet(),
    );

    if (selectedGifUrl == null || !mounted) return;

    final reply = _replyTo;
    try {
      await _service.sendMediaMessage(
        conversationId: widget.conversationId,
        type: 'gif',
        mediaPath: selectedGifUrl,
        replyToId: reply?.id,
      );
      if (mounted) setState(() => _replyTo = null);
    } catch (e) {
      _showSnack('GIF gönderilemedi: $e', isError: true);
    }
  }

  // ==========================================
  // SES KAYDI
  // ==========================================
  Future<void> _startRecording() async {
    // Sessiz çıkış olmasın: neden başlamadığını kullanıcıya göster
    if (_isRecording) return;
    if (_isUploading) {
      _showSnack('Önceki yükleme bitince tekrar deneyin');
      return;
    }
    if (_isStoppingRecording) {
      _isStoppingRecording = false; // takılı kalmış bayrağı sıfırla
    }

    try {
      if (!await _audioRecorder.hasPermission()) {
        _showSnack('Mikrofon izni gerekli. Ayarlardan mikrofona izin verin.', isError: true);
        return;
      }

      final dir = await getTemporaryDirectory();
      // Masaüstünde WAV (her platformda desteklenir), mobilde AAC/m4a
      final ext = isDesktopShell ? 'wav' : 'm4a';
      final path =
          '${dir.path}/audio_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final config = isDesktopShell
          ? const RecordConfig(encoder: AudioEncoder.wav)
          : const RecordConfig();

      await _audioRecorder.start(config, path: path);

      if (!mounted) {
        await _audioRecorder.cancel();
        return;
      }

      HapticFeedback.mediumImpact();
      setState(() {
        _isRecording = true;
        _recordSeconds = 0;
      });

      _waveBars.clear();
      _waveTimer?.cancel();
      _waveTimer = Timer.periodic(const Duration(milliseconds: 120), (_) async {
        if (!mounted || !_isRecording) return;
        double level = 0.15;
        try {
          final amp = await _audioRecorder.getAmplitude();
          // dBFS (-60..0) -> 0..1
          level = ((amp.current + 60) / 60).clamp(0.08, 1.0).toDouble();
        } catch (_) {}
        if (!mounted) return;
        setState(() {
          _waveBars.add(level);
          if (_waveBars.length > 28) _waveBars.removeAt(0);
        });
      });

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() => _recordSeconds++);
        if (_recordSeconds >= _maxRecordSeconds) _stopRecording();
      });
    } catch (e) {
      // Bu cihazda kayıt desteklenmiyorsa (bazı masaüstü ortamları) ses dosyası seçiciye yönlendir
      _showSnack('Ses kaydı başlatılamadı. Bir ses dosyası seçebilirsiniz.', isError: true);
      if (isDesktopShell) await _pickAudioFile();
    }
  }

  /// [send] = true  -> kaydı bitirir ve gönderir
  /// [send] = false -> kaydı iptal eder ve dosyayı siler
  Future<void> _stopRecording({bool send = true}) async {
    if (!_isRecording || _isStoppingRecording) return;
    _isStoppingRecording = true;
    _recordTimer?.cancel();
    _waveTimer?.cancel();

    final seconds = _recordSeconds;
    final tooShort = seconds < _minRecordSeconds;

    try {
      String? path;
      if (send && !tooShort) {
        path = await _audioRecorder.stop();
      } else {
        await _audioRecorder.cancel();
      }

      if (mounted) {
        setState(() {
          _isRecording = false;
          _recordSeconds = 0;
        });
      }

      if (send && tooShort) {
        _showSnack('Kayıt çok kısa');
      } else if (path != null && mounted) {
        await _uploadMedia(File(path), 'audio', deleteAfter: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isRecording = false;
          _recordSeconds = 0;
        });
      }
      _showSnack('Kayıt hatası: $e', isError: true);
    } finally {
      _isStoppingRecording = false;
    }
  }

  // ==========================================
  // YARDIMCILAR
  // ==========================================
  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    AppToast.show(context, msg, isError: isError);
  }

  DateTime? _createdAtOf(Message m) {
    try {
      final dynamic d = m;
      final v = d.createdAt;
      if (v is DateTime) return v.toLocal();
      if (v is String) return DateTime.tryParse(v)?.toLocal();
    } catch (_) {}
    return null;
  }

  String? _mediaPathOf(Message m) {
    final dynamic d = m;
    final getters = <dynamic Function()>[
      () => d.mediaPath,
      () => d.mediaUrl,
    ];
    for (final g in getters) {
      try {
        final v = g();
        if (v is String && v.isNotEmpty) return v;
      } catch (_) {}
    }
    return null;
  }

  dynamic _replyToIdOf(Message m) {
    try {
      final dynamic d = m;
      return d.replyToId;
    } catch (_) {
      return null;
    }
  }

  bool _isEditedOf(Message m) {
    try {
      final dynamic d = m;
      return d.isEdited == true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> _resolveMediaUrl(String path, [Message? msg]) {
    final secret = msg?.mediaSecret;
    if (msg != null && secret != null) {
      return E2eeMedia.instance
          .localPath(
            convId: msg.conversationId,
            storagePath: path,
            secret: secret,
            fileName: (secret['name'] ?? '').toString(),
          )
          .then<String?>((p) => p)
          .catchError((_) => null);
    }
    final cached = _urlCache[path];
    if (cached != null && cached.expiresAt.isAfter(DateTime.now())) {
      return cached.future;
    }

    final Future<String?> future = (() async {
      if (path.startsWith('http')) return path;
      try {
        return await Supabase.instance.client.storage
            .from(_kMediaBucket)
            .createSignedUrl(path, 3600);
      } catch (_) {
        return null;
      }
    })();

    _urlCache[path] =
        _CachedUrl(future, DateTime.now().add(const Duration(minutes: 50)));

    future.then((url) {
      if (url == null) {
        _urlCache[path] =
            _CachedUrl(future, DateTime.now().add(const Duration(seconds: 20)));
      }
    });
    return future;
  }

  String _previewText(Message m) {
    if (m.isDeleted) return 'Silinmiş mesaj';
    switch (m.type) {
      case 'image':
        return '📷 Fotoğraf';
      case 'video':
        return '🎥 Video';
      case 'audio':
      case 'voice':
        return '🎤 Ses';
      case 'gif':
        return 'GIF';
      case 'file':
        return '📎 Dosya';
      default:
        final raw = m.content ?? '';
        if (_stickerRe.hasMatch(raw) || _customStickerRe.hasMatch(raw)) return 'Çıkartma';
        return raw;
    }
  }

  bool _isSameDay(DateTime a, DateTime? b) {
    if (b == null) return false;
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _dateLabel(DateTime d) {
    final now = DateTime.now();
    if (_isSameDay(d, now)) return 'Bugün';
    if (_isSameDay(d, now.subtract(const Duration(days: 1)))) return 'Dün';
    return DateFormat('dd.MM.yyyy').format(d);
  }

  /// Tüm emojilerden tepki seçme paneli.
  void _showAllReactions(Message msg) {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surface,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: 300,
          child: GridView.builder(
            padding: const EdgeInsets.all(AppSpace.s12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 46,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
            ),
            itemCount: _kEmojis.length,
            itemBuilder: (_, i) => InkWell(
              borderRadius: AppR.r8,
              onTap: () {
                Navigator.pop(ctx);
                _toggleReaction(msg.id, _kEmojis[i]);
              },
              child: Center(
                child: Text(_kEmojis[i], style: const TextStyle(fontSize: AppFont.f24)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showMessageOptions(Message msg, bool isMine) {
    if (msg.isDeleted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: context.appColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: AppSpace.s12),
                decoration: BoxDecoration(
                  color: context.appColors.border,
                  borderRadius: AppR.r2,
                ),
              ),
              const SizedBox(height: AppSpace.s16),
              if (!msg.isDeleted)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: ['👍', '❤️', '😂', '😮', '😢', '🙏']
                      .map<Widget>((e) => InkWell(
                            borderRadius: AppR.r20,
                            onTap: () {
                              Navigator.pop(ctx);
                              _toggleReaction(msg.id, e);
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpace.s8),
                              child: Text(e,
                                  style: const TextStyle(fontSize: 26)),
                            ),
                          ))
                      .toList()
                    ..add(IconButton(
                      tooltip: 'Tüm tepkiler',
                      icon: Icon(AppIcons.smilePlus,
                          color: context.appColors.primary),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showAllReactions(msg);
                      },
                    )),
                ),
              const SizedBox(height: AppSpace.s8),
              ListTile(
                leading: Icon(AppIcons.reply, color: context.appColors.primary),
                title: Text('Yanıtla',
                    style: TextStyle(color: context.appColors.textPrimary)),
                onTap: () {
                  Navigator.pop(ctx);
                  _startReply(msg);
                },
              ),
              ListTile(
                leading: Icon(AppIcons.forward, color: context.appColors.primary),
                title: Text('İlet',
                    style: TextStyle(color: context.appColors.textPrimary)),
                onTap: () {
                  Navigator.pop(ctx);
                  _showForwardSheet(msg);
                },
              ),
              ListTile(
                leading: Icon(
                    _pinnedId == msg.id.toString()
                        ? AppIcons.pin
                        : AppIcons.pin,
                    color: context.appColors.primary),
                title: Text(
                    _pinnedId == msg.id.toString()
                        ? 'Sabitlemeyi kaldır'
                        : 'Sabitle',
                    style: TextStyle(color: context.appColors.textPrimary)),
                onTap: () {
                  Navigator.pop(ctx);
                  _setPinned(_pinnedId == msg.id.toString()
                      ? null
                      : msg.id.toString());
                },
              ),
              if (msg.type == 'text')
                ListTile(
                  leading: Icon(AppIcons.copy, color: context.appColors.primary),
                  title: Text('Kopyala',
                      style: TextStyle(color: context.appColors.textPrimary)),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: msg.content ?? ''));
                    Navigator.pop(ctx);
                    _showSnack('Kopyalandı');
                  },
                ),
              if (isMine) ...[
                if (msg.type == 'text')
                  ListTile(
                    leading: const Icon(AppIcons.pencil,
                        color: Colors.orange),
                    title: const Text('Düzenle',
                        style: TextStyle(color: Colors.orange)),
                    onTap: () {
                      Navigator.pop(ctx);
                      _editMessageDialog(msg);
                    },
                  ),
                ListTile(
                  leading: const Icon(AppIcons.trash2,
                      color: Colors.redAccent),
                  title: const Text('Sil',
                      style: TextStyle(color: Colors.redAccent)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final ok = await _confirmDialog('Mesajı Sil',
                        'Bu mesajı silmek istediğine emin misin?');
                    if (ok != true || !mounted) return;
                    try {
                      await _service.deleteMessage(msg.id);
                      _showSnack('Mesaj silindi');
                    } catch (e) {
                      _showSnack('Hata: $e', isError: true);
                    }
                  },
                ),
              ],
              const SizedBox(height: AppSpace.s8),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editMessageDialog(Message msg) async {
    final original = msg.content ?? '';
    final newText = await showDialog<String>(
      context: context,
      builder: (_) => _EditMessageDialog(initialText: original),
    );

    if (newText == null || !mounted) return;
    if (newText == original.trim()) return;

    try {
      await _service.editMessage(msg.id, newText);
      _showSnack('Mesaj düzenlendi');
    } catch (e) {
      _showSnack('Hata: $e', isError: true);
    }
  }

  Future<bool?> _confirmDialog(String title, String content) {
    return showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: context.appColors.surface,
        title: Text(title, style: TextStyle(color: context.appColors.textPrimary)),
        content: Text(content,
            style: TextStyle(color: context.appColors.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text('İptal',
                style: TextStyle(color: context.appColors.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sil', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onDraftChanged);
    _draftTimer?.cancel();
    _markReadDebounce?.cancel();
    _readPoll?.cancel();
    // Sohbetten çıkarken okundu yaz (liste sayacı hemen düşsün)
    unawaited(_service.markConversationRead(widget.conversationId));
    unawaited(_persistDraft(_controller.text));
    _inputFocus.dispose();
    AppState().clearActiveConversation();
    _typingTimer?.cancel();
    _typingDebounce?.cancel();
    _recordTimer?.cancel();
    _waveTimer?.cancel();

    if (_isRecording) {
      _audioRecorder
          .cancel()
          .catchError((_) {})
          .whenComplete(_audioRecorder.dispose);
    } else {
      _audioRecorder.dispose();
    }

    _messagesSub?.close();
    _typingChannel?.unsubscribe();
    _readChannel?.unsubscribe();
    _reactChannel?.unsubscribe();
    _metaChannel?.unsubscribe();
    _outboxTimer?.cancel();
    _service.unsubscribeTyping(widget.conversationId);
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ==========================================
  // UI
  // ==========================================
  @override
  Widget build(BuildContext context) {
    ref.watch(recordingProvider); // ses kaydı değişince ekranı yenile
    return Scaffold(
      backgroundColor: context.appColors.background,
      resizeToAvoidBottomInset: true,
      appBar: _buildAppBar(),
      body: Container(
        decoration: _wallpaperDecoration(),
        child: Column(
        children: [
          _buildPinnedBanner(),
          Expanded(
            child: _isLoading
                ? Center(child: AppLoader())
                : Container(
                    decoration: _wallpaperDecoration(),
                    child: _buildMessagesList(),
                  ),
          ),

          if (_isUploading)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: context.appColors.primary),
                  ),
                  SizedBox(width: AppSpace.s12),
                  Text('Medya yükleniyor...',
                      style: TextStyle(
                          color: context.appColors.textSecondary, fontSize: AppFont.f13)),
                ],
              ),
            ),

          if (_isOtherTyping)
            Padding(
              padding: const EdgeInsets.only(left: AppSpace.s12, bottom: AppSpace.s6),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.s14, vertical: AppSpace.s8),
                    decoration: BoxDecoration(
                      color: context.appColors.surface,
                      borderRadius: AppR.r18,
                    ),
                    child: const _TypingDots(),
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Text(
                    widget.isGroup
                        ? '${_typingName ?? 'Biri'} yazıyor'
                        : '${widget.otherUser.username} yazıyor',
                    style: TextStyle(
                        color: context.appColors.textSecondary, fontSize: AppFont.f12),
                  ),
                ],
              ),
            ),

          _buildMentionList(),
          _buildReplyPreview(),

          _isRecording ? _buildRecordingBar() : _buildInputBar(),
          if (_showEmoji && !_isRecording) _buildEmojiPanel(),
        ],
      ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final title = _title;
    final game = widget.isGroup ? null : widget.otherUser.activityText;
    final subtitle = widget.isGroup
        ? '${_memberNames.length} üye'
        : (_isOtherTyping
            ? 'yazıyor...'
            : (game != null
                ? game
                : (widget.otherUser.showOnlineStatus && widget.otherUser.isOnline
                    ? 'Çevrimiçi'
                    : 'Çevrimdışı')));
    return AppBar(
      backgroundColor: context.appColors.surface,
      elevation: 0,
      titleSpacing: 0,
      actions: [
        if (widget.isGroup)
          IconButton(
            tooltip: 'Grup araması',
            icon: Icon(AppIcons.phone, color: context.appColors.textSecondary),
            onPressed: _showGroupCallSheet,
          ),
        if (!widget.isGroup) ...[
          IconButton(
            tooltip: 'Sesli arama',
            icon: Icon(AppIcons.phone, color: context.appColors.textSecondary),
            onPressed: () => _startDirectCall(video: false),
          ),
          IconButton(
            tooltip: 'Görüntülü arama',
            icon: Icon(AppIcons.video, color: context.appColors.textSecondary),
            onPressed: () => _startDirectCall(video: true),
          ),
        ],
        IconButton(
          tooltip: 'Sohbet ayarları',
          icon: Icon(AppIcons.ellipsisVertical, color: context.appColors.textSecondary),
          onPressed: _showRoomSettings,
        ),
        IconButton(
          tooltip: 'Mesajlarda ara',
          icon: Icon(AppIcons.search, color: context.appColors.textSecondary),
          onPressed: _showSearchSheet,
        ),
      ],
      title: Row(
        children: [
          GestureDetector(
            onTap: widget.isGroup ? _openGroupInfo : _openProfilePreview,
            child: widget.isGroup
                ? GroupAvatar(path: _groupAvatarPath, radius: 20)
                : CircleAvatar(
                    backgroundColor: context.appColors.primary,
                    radius: 20,
                    backgroundImage: widget.otherUser.avatarUrl != null
                        ? CachedNetworkImageProvider(widget.otherUser.avatarUrl!)
                        : null,
                    child: widget.otherUser.avatarUrl == null
                        ? Text(
                            widget.otherUser.initial,
                            style: const TextStyle(
                              fontSize: AppFont.f16,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : null,
                  ),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: GestureDetector(
              onTap: widget.isGroup ? _openGroupInfo : null,
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppFont.f17,
                      fontWeight: FontWeight.w700,
                      color: context.appColors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: AppFont.f13,
                      color: (_isOtherTyping && !widget.isGroup)
                          ? context.appColors.primary
                          : context.appColors.textSecondary,
                      fontStyle: (_isOtherTyping && !widget.isGroup)
                          ? FontStyle.italic
                          : FontStyle.normal,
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

  // ==========================================
  // MESAJ LİSTESİ
  // ==========================================
  Widget _buildMessagesList() {
    if (_messages.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(AppIcons.sparkles,
                size: 56, color: context.appColors.primary.withOpacity(0.6)),
            const SizedBox(height: AppSpace.s16),
            Text(
              'İlk mesajı sen gönder!',
              style: TextStyle(color: context.appColors.textSecondary, fontSize: AppFont.f16),
            ),
          ],
        ),
      );
    }

    _keepAtBottom();
    return Stack(
      children: [
        Opacity(
          opacity: _listReady ? 1 : 0,
          child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            // Kaydırma (parmak ya da kayma) en alttan uzaklaşırsa sabitleme kapanır;
            // içerik büyümesi kaydırma pozisyonunu değiştirmediği için tetiklemez
            if (n is ScrollUpdateNotification && _scroll.hasClients) {
              final p = _scroll.position;
              if (p.pixels < p.maxScrollExtent - 60) {
                _stickBottom = false;
              } else if (p.pixels >= p.maxScrollExtent - 4) {
                _stickBottom = true;
              }
            }
            return false;
          },
          child: ListView.builder(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s8),
            itemCount: _messages.length,
            itemBuilder: (context, i) => _buildMessageItem(i),
          ),
        ),
        ),
        if (_unreadIndex != null && !_unreadJumpHidden)
          Positioned(
            top: AppSpace.s8,
            left: 0,
            right: 0,
            child: Center(
              child: ActionChip(
                avatar: Icon(AppIcons.arrowUp, size: 16, color: context.appColors.primary),
                label: Text('Yeni mesajlara git',
                    style: TextStyle(color: context.appColors.textPrimary, fontWeight: FontWeight.w600)),
                backgroundColor: context.appColors.surface,
                side: BorderSide(color: context.appColors.border),
                onPressed: _jumpToUnread,
              ),
            ),
          ),
        if (_showScrollToBottom)
          Positioned(
            right: AppSpace.s12,
            bottom: AppSpace.s12,
            child: Badge(
              isLabelVisible: _newWhileAway > 0,
              label: Text('$_newWhileAway'),
              child: FloatingActionButton.small(
                heroTag: 'chat_scroll_bottom_${widget.conversationId}',
                backgroundColor: context.appColors.surface,
                onPressed: () => _scrollToBottom(),
                child: Icon(AppIcons.chevronDown,
                    color: context.appColors.primary),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMessageItem(int i) {
    final core = _buildMessageItemCore(i);
    if (_unreadIndex == i) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [_unreadDivider(), core],
      );
    }
    return core;
  }

  Widget _buildMessageItemCore(int i) {
    final msg = _messages[i];
    final isMine = msg.senderId == _service.currentUser?.id;
    final createdAt = _createdAtOf(msg);
    final prevCreatedAt = i > 0 ? _createdAtOf(_messages[i - 1]) : null;
    final showDate = createdAt != null &&
        (i == 0 || !_isSameDay(createdAt, prevCreatedAt));

    final grouped =
        !showDate && i > 0 && _messages[i - 1].senderId == msg.senderId;
    final highlighted = _highlightId != null && _highlightId == msg.id;

    return KeyedSubtree(
      key: _keyFor(msg.id),
      child: Column(
        children: [
          if (showDate && createdAt != null) _buildDateChip(createdAt),
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            color: highlighted
                ? context.appColors.primary.withOpacity(0.15)
                : Colors.transparent,
            child: _SwipeToReply(
              enabled: !msg.isDeleted,
              onReply: () => _startReply(msg),
              onForward: () => _showForwardSheet(msg),
              child: _buildBubble(msg, isMine, createdAt, grouped: grouped),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateChip(DateTime d) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: AppSpace.s10),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s4),
        decoration: BoxDecoration(
          color: context.appColors.surface,
          borderRadius: AppR.r12,
        ),
        child: Text(
          _dateLabel(d),
          style: TextStyle(color: context.appColors.textSecondary, fontSize: AppFont.f12),
        ),
      ),
    );
  }

  Widget _buildBubble(Message msg, bool isMine, DateTime? createdAt,
      {bool grouped = false}) {
    final aid = msg.albumId;
    if (aid != null && msg.type == 'image' && !msg.isDeleted) {
      final group = _messages
          .where((m) => m.albumId == aid && m.type == 'image' && !m.isDeleted)
          .toList();
      if (group.length > 1) {
        if (group.first.id != msg.id) return const SizedBox.shrink();
        return _albumView(group, isMine);
      }
    }
    final core = _buildBubbleCore(msg, isMine, createdAt, grouped: grouped);
    if (!widget.isGroup || isMine) return core;
    final avatar = _memberAvatars[msg.senderId];
    final name = _memberNames[msg.senderId] ?? '?';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SizedBox(
          width: 40,
          child: grouped
              ? null
              : Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.s4),
                  child: GestureDetector(
                    onTap: () => _openMemberProfile(msg.senderId),
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: context.appColors.primary,
                      backgroundImage: avatar != null
                          ? CachedNetworkImageProvider(avatar)
                          : null,
                      child: avatar == null
                          ? Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                              style: const TextStyle(
                                  color: Colors.white, fontSize: AppFont.f11))
                          : null,
                    ),
                  ),
                ),
        ),
        Expanded(child: core),
      ],
    );
  }

  Widget _buildBubbleCore(Message msg, bool isMine, DateTime? createdAt,
      {bool grouped = false}) {
    // Geniş ekranda (PC) baloncuk en fazla 420 px, telefonda ekranın %78'i
    final screenW = MediaQuery.of(context).size.width;
    // Baloncuk en fazla ekranın %72'si (geniş ekranda 420 px)
    final maxW = screenW > 700 ? 420.0 : screenW * 0.72;
    final bubbleColor = isMine ? _bubbleAccent : context.appColors.surface;
    final textColor = isMine ? _ownTextColor : context.appColors.textPrimary;
    final metaColor = isMine ? _ownTextColor.withOpacity(0.7) : context.appColors.textSecondary;
    final read = isMine && _isReadByOther(msg);

    if (_isBigEmoji(msg)) {
      return Align(
        alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s4),
          child: Column(
            crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(msg.content!.trim(), style: const TextStyle(fontSize: AppFont.f44)),
              Text(DateFormat('HH:mm').format(msg.createdAt),
                  style: TextStyle(color: context.appColors.textSecondary, fontSize: AppFont.f11)),
            ],
          ),
        ),
      );
    }

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onDoubleTap: msg.isDeleted ? null : () => _toggleReaction(msg.id, '❤️'),
        onLongPress: () => _showMessageOptions(msg, isMine),
        child: Container(
          margin: EdgeInsets.only(top: grouped ? 0 : 2, bottom: 0),
          constraints: BoxConstraints(maxWidth: maxW),
          padding: _isMediaOnly(msg)
              ? const EdgeInsets.all(AppSpace.s2)
              : const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s8),
          decoration: BoxDecoration(
            color: _isMediaOnly(msg) ? Colors.transparent : bubbleColor,
            // Genel köşe 16 px; gönderen tarafındaki alt köşe 4 px (kuyruk)
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMine ? 16 : 4),
              bottomRight: Radius.circular(isMine ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.isGroup && !isMine && !grouped)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.s2),
                  child: Text(
                    _memberNames[msg.senderId] ?? 'Üye',
                    style: TextStyle(
                        color: context.appColors.primary,
                        fontSize: AppFont.f12,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              _buildQuotedReply(msg, isMine, textColor),
              if (msg.forwarded && !msg.isDeleted)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.s4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(AppIcons.forward,
                          size: 12,
                          color: isMine ? _ownTextColor.withOpacity(0.7) : context.appColors.textSecondary),
                      const SizedBox(width: AppSpace.s4),
                      Text('İletildi',
                          style: TextStyle(
                              color: isMine
                                  ? Colors.white70
                                  : context.appColors.textSecondary,
                              fontSize: AppFont.f11,
                              fontStyle: FontStyle.italic)),
                    ],
                  ),
                ),
              _buildMessageBody(msg, isMine, textColor),
              _buildReactionChips(msg),
              const SizedBox(height: AppSpace.s4),
              Align(
                alignment: Alignment.centerRight,
                widthFactor: 1,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!msg.isDeleted && _isEditedOf(msg))
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpace.s4),
                        child: Text('düzenlendi',
                            style: TextStyle(color: metaColor, fontSize: AppFont.f10)),
                      ),
                    if (createdAt != null)
                      Text(DateFormat('HH:mm').format(createdAt),
                          style: TextStyle(color: metaColor, fontSize: AppFont.f11)),
                    if (isMine && _pend[msg.id.toString()] != null) ...[
                      const SizedBox(width: AppSpace.s4),
                      GestureDetector(
                        onTap: _pend[msg.id.toString()]!.failed
                            ? () => _retryPending(_pend[msg.id.toString()]!)
                            : null,
                        child: Icon(
                          _pend[msg.id.toString()]!.failed
                              ? AppIcons.circleAlert
                              : AppIcons.clock,
                          size: 14,
                          color: _pend[msg.id.toString()]!.failed
                              ? Colors.redAccent
                              : metaColor,
                        ),
                      ),
                    ],
                    if (isMine && !msg.isDeleted && !widget.isGroup && _pend[msg.id.toString()] == null) ...[
                      const SizedBox(width: AppSpace.s4),
                      Icon(
                        read ? AppIcons.checkCheck : AppIcons.check,
                        size: 14,
                        color: read ? Colors.lightBlueAccent : metaColor,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuotedReply(Message msg, bool isMine, Color textColor) {
    final replyId = _replyToIdOf(msg);
    if (replyId == null || msg.isDeleted) return const SizedBox.shrink();

    Message? target;
    for (final m in _messages) {
      if (m.id == replyId) {
        target = m;
        break;
      }
    }

    final targetIsMine = target?.senderId == _service.currentUser?.id;
    final name = target == null
        ? 'Yanıtlanan mesaj'
        : (targetIsMine ? 'Sen' : widget.otherUser.username);

    final quote = Container(
      margin: const EdgeInsets.only(bottom: AppSpace.s6),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: textColor.withOpacity(0.08),
        borderRadius: AppR.r10,
        border: Border(
          left: BorderSide(
            color: isMine ? _ownTextColor.withOpacity(0.7) : context.appColors.primary,
            width: 3,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: isMine ? textColor : context.appColors.primary,
                  fontSize: AppFont.f12,
                  fontWeight: FontWeight.w700)),
          Text(
            target == null ? 'Mesaj bulunamadı' : _previewText(target),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: textColor.withOpacity(0.8), fontSize: AppFont.f12),
          ),
        ],
      ),
    );

    if (target == null) return quote;
    return GestureDetector(
      onTap: () => _scrollToMessage(replyId),
      child: quote,
    );
  }

  /// Metin: bağlantılar tıklanınca varsayılan tarayıcıda açılır, @etiket ve <@id> çalışır
  /// Kod bloğu: dil rozeti (ya da dosya simgesi), monospace metin, kopyalama düğmesi
  Widget _codeBlock(String raw, Color color) {
    final c = context.appColors;
    // İlk satır kısa bir etiketse (örn. "py", "dart") dil olarak al
    var code = raw;
    var lang = '';
    final nl = raw.indexOf('\n');
    if (nl >= 0) {
      final first = raw.substring(0, nl).trim();
      if (RegExp(r'^[A-Za-z0-9+#.-]{1,15}$').hasMatch(first)) {
        lang = first.toLowerCase();
        code = raw.substring(nl + 1);
      }
    }
    code = code.trimRight();

    Widget? header;
    if (lang.isNotEmpty) {
      final info = kCodeLangInfo[lang];
      final slug = kCodeDeviconName[lang];
      // Renkli etiket: logo yüklenemezse ya da bilinmeyen dilde görünen yedek
      final badge = info == null
          ? null
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: info[1] as Color,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                info[0] as String,
                style: TextStyle(
                  color: info[2] as Color,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            );
      header = Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (slug != null)
              SizedBox(
                width: 16,
                height: 16,
                child: SvgPicture.network(
                  'https://cdn.jsdelivr.net/gh/devicon/devicon/icons/$slug/$slug-original.svg',
                  width: 16,
                  height: 16,
                  placeholderBuilder: (_) => badge ?? const SizedBox(width: 16, height: 16),
                ),
              )
            else if (info != null)
              badge!
            else ...[
              // Bilinmeyen uzantı: dosya simgesi
              Icon(AppIcons.file, size: 14, color: c.textSecondary),
              const SizedBox(width: 4),
              Text(lang.toUpperCase(),
                  style: TextStyle(color: c.textSecondary, fontSize: 11, fontWeight: FontWeight.w700)),
            ],
            if (info != null) ...[
              const SizedBox(width: 6),
              Text(lang, style: TextStyle(color: c.textSecondary, fontSize: 11)),
            ],
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      decoration: BoxDecoration(
        color: c.background.withOpacity(0.6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (header != null) header,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  code,
                  style: TextStyle(
                    color: color,
                    fontSize: 13,
                    fontFamily: 'monospace',
                    height: 1.4,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Kopyala',
                visualDensity: VisualDensity.compact,
                icon: Icon(AppIcons.copy, size: 16, color: c.textSecondary),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (mounted) _showSnack('Kod kopyalandı');
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Açılmış gizli (spoiler) metinler
  final Set<String> _revealedSpoilers = {};

  /// Mesaj metni: satır bazlı biçimler (# başlık, > alıntı, - liste) + satır içi biçimler
  Widget _richText(String text, Color color) {
    // Kod blokları: ``` ... ``` (kopyalama düğmeli)
    final fence = RegExp(r'```([\s\S]*?)```');
    if (fence.hasMatch(text)) {
      final parts = <Widget>[];
      var i = 0;
      for (final m in fence.allMatches(text)) {
        if (m.start > i) parts.add(_richText(text.substring(i, m.start), color));
        parts.add(_codeBlock(m.group(1)!, color));
        i = m.end;
      }
      if (i < text.length) parts.add(_richText(text.substring(i), color));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: parts,
      );
    }
    final c = context.appColors;
    final rows = <Widget>[];
    for (final raw in text.split('\n')) {
      if (raw.startsWith('# ')) {
        rows.add(_richLine(raw.substring(2), color,
            style: TextStyle(color: color, fontSize: 19, fontWeight: FontWeight.w800)));
      } else if (raw.startsWith('> ')) {
        rows.add(Container(
          padding: const EdgeInsets.only(left: 8),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: c.primary, width: 3)),
          ),
          child: _richLine(raw.substring(2), color,
              style: TextStyle(
                  color: color.withOpacity(0.8), fontSize: 15, fontStyle: FontStyle.italic)),
        ));
      } else if (raw.startsWith('- ')) {
        rows.add(Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('• ', style: TextStyle(color: color, fontSize: 15)),
            Expanded(child: _richLine(raw.substring(2), color)),
          ],
        ));
      } else {
        rows.add(_richLine(raw, color));
      }
    }
    if (rows.length == 1) return rows.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: rows,
    );
  }

  Widget _richLine(String text, Color color, {TextStyle? style}) {
    final base = style ?? TextStyle(color: color, fontSize: 15);
    final urlRe = RegExp(
      r'https?://[^\s]+|(?<=^|\s)@all\b|[\w.+-]+@[\w-]+(?:\.[\w-]+)+',
      caseSensitive: false,
    );
    final spans = <InlineSpan>[];
    void addMentions(String part, [TextStyle? style]) {
      spans.addAll(buildMentionSpans(
        part,
        style ?? base,
        onTapProfile: (id) => _openShortIdProfile(id),
        onResolved: () {
          if (mounted) setState(() {});
        },
      ));
    }

    // Biçimlendirme: **kalın**, *italik*, ~~üstü çizili~~, `kod`
    final mdRe = RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*|~~(.+?)~~|`([^`]+)`|\|\|(.+?)\|\|');
    void addFormatted(String part) {
      var i = 0;
      for (final m in mdRe.allMatches(part)) {
        if (m.start > i) addMentions(part.substring(i, m.start));
        if (m.group(1) != null) {
          addMentions(m.group(1)!, base.copyWith(fontWeight: FontWeight.w800));
        } else if (m.group(2) != null) {
          addMentions(m.group(2)!, base.copyWith(fontStyle: FontStyle.italic));
        } else if (m.group(3) != null) {
          addMentions(m.group(3)!, base.copyWith(decoration: TextDecoration.lineThrough));
        } else if (m.group(4) != null) {
          addMentions(
            m.group(4)!,
            base.copyWith(fontFamily: 'monospace', backgroundColor: Colors.white12),
          );
        } else if (m.group(5) != null) {
          // Gizli metin: üzerine dokununca açılır/kapanır
          final key = '${part.hashCode}:${m.start}';
          final shown = _revealedSpoilers.contains(key);
          spans.add(TextSpan(
            text: m.group(5)!,
            style: shown ? base : base.copyWith(color: color, backgroundColor: color),
            recognizer: TapGestureRecognizer()
              ..onTap = () => setState(() {
                    if (shown) {
                      _revealedSpoilers.remove(key);
                    } else {
                      _revealedSpoilers.add(key);
                    }
                  }),
          ));
        }
        i = m.end;
      }
      if (i < part.length) addMentions(part.substring(i));
    }

    var last = 0;
    for (final m in urlRe.allMatches(text)) {
      if (m.start > last) addFormatted(text.substring(last, m.start));
      final url = m.group(0)!;
      if (url.contains('@') && !url.startsWith('http')) {
        // E-posta adresi: mail uygulamasında yeni mesaj
        spans.add(TextSpan(
          text: url,
          style: base.copyWith(decoration: TextDecoration.underline),
          recognizer: TapGestureRecognizer()..onTap = () => openMailTo(context, url),
        ));
        last = m.end;
        continue;
      }
      if (url.toLowerCase() == '@all') {
        // @all etiketi: kalın, ana renk
        spans.add(TextSpan(
          text: url,
          style: base.copyWith(
            color: context.appColors.primary,
            fontWeight: FontWeight.w800,
          ),
        ));
        last = m.end;
        continue;
      }
      spans.add(TextSpan(
        text: url,
        style: base.copyWith(decoration: TextDecoration.underline),
        recognizer: TapGestureRecognizer()..onTap = () => openExternalLink(context, url),
      ));
      last = m.end;
    }
    if (last < text.length) addFormatted(text.substring(last));
    return Text.rich(TextSpan(style: base, children: spans));
  }

  Widget _mentionText(String text, Color color) {
    final base = TextStyle(color: color, fontSize: 15);
    return Text.rich(TextSpan(
      style: base,
      children: buildMentionSpans(
        text,
        base,
        onTapProfile: (id) => _openShortIdProfile(id),
        onResolved: () {
          if (mounted) setState(() {});
        },
      ),
    ));
  }

  Future<void> _openShortIdProfile(int id) async {
    final row = await ShortIdResolver.instance.resolve(id);
    if (row == null || !mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfilePreviewPage(
          profile: Profile.fromJson({
            'id': row['id'],
            'username': row['username'],
            'full_name': row['full_name'],
            'avatar_url': row['avatar_url'],
            'status': row['status'],
            'mode': row['mode'],
          }),
        ),
      ),
    );
  }

  Widget _buildMessageBody(Message msg, bool isMine, Color textColor) {
    final stk = _stickerRe.firstMatch(msg.content ?? '');
    if (stk != null) return _stickerWidget(stk.group(1)!);
    final cstk = _customStickerRe.firstMatch(msg.content ?? '');
    if (cstk != null) {
      final sp = cstk.group(1)!;
      // Uzun basınca alınan çıkartma kendi koleksiyonuna eklenir
      return GestureDetector(
        onLongPress: () => _saveReceivedSticker(sp),
        child: _customStickerWidget(sp),
      );
    }
    if (msg.isDeleted) {
      return Text(
        'Bu mesaj silindi',
        style: TextStyle(
          color: textColor.withOpacity(0.6),
          fontStyle: FontStyle.italic,
          fontSize: AppFont.f14,
        ),
      );
    }

    if (msg.decryptFailed) {
      return Text(
        'Şifreli mesaj, bu cihazda çözülemiyor',
        style: TextStyle(
          color: textColor.withOpacity(0.7),
          fontStyle: FontStyle.italic,
          fontSize: AppFont.f14,
        ),
      );
    }

    switch (msg.type) {
      case 'image':
      case 'gif':
        return _mediaImage(msg);
      case 'video':
        return _mediaVideo(msg);
      case 'audio':
      case 'voice':
        return _mediaAudio(msg, textColor);
      case 'file':
        return _mediaFile(msg, textColor);
      default:
        final text = msg.content ?? '';
        final link = RegExp(r'https?://[^\s]+').firstMatch(text)?.group(0);
        final body = _richText(text, textColor);
        if (link == null) return body;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            body,
            _LinkPreviewCard(url: link, textColor: textColor),
          ],
        );
    }
  }

  // ---- Medya balonları ----
  Widget _mediaPlaceholder({double height = 160}) {
    return Container(
      width: 220,
      height: height,
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.2),
        borderRadius: AppR.r12,
      ),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
              strokeWidth: 2, color: context.appColors.primary),
        ),
      ),
    );
  }

  /// Sadece görsel/video olan mesaj (metin yok): balonsuz gösterilir
  bool _isMediaOnly(Message m) {
    final t = m.type;
    return (t == 'image' || t == 'gif' || t == 'video') &&
        (m.content ?? '').trim().isEmpty &&
        !m.isDeleted;
  }

  /// Sadece 1-3 emoji içeren mesaj (harf ya da rakam yok)
  bool _isBigEmoji(Message m) {
    final text = (m.content ?? '').trim();
    if (text.isEmpty || m.isDeleted || m.type != 'text') return false;
    if (text.runes.length > 6) return false;
    return RegExp(r'^[\p{Extended_Pictographic}\u200d\ufe0f\s]+$', unicode: true).hasMatch(text);
  }

  Widget _mediaError() {
    return Container(
      width: 220,
      height: 100,
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.2),
        borderRadius: AppR.r12,
      ),
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppIcons.imageOff, color: Colors.white54, size: 28),
            SizedBox(height: AppSpace.s6),
            Text('Medya yüklenemedi',
                style: TextStyle(color: Colors.white54, fontSize: AppFont.f12)),
          ],
        ),
      ),
    );
  }

  Widget _fixedMedia(Widget child) => ClipRRect(
        borderRadius: AppR.r12,
        child: SizedBox(width: _mediaSize, height: _mediaSize, child: child),
      );

  /// Albüm: aynı anda gönderilen fotoğraflar 2 sütunlu ızgara olarak
  Widget _albumView(List<Message> group, bool isMine) {
    final shown = group.take(4).toList();
    final extra = group.length - shown.length;
    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s2),
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (var i = 0; i < shown.length; i++)
                SizedBox(
                  width: 136,
                  height: 136,
                  child: ClipRRect(
                    borderRadius: AppR.r12,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _mediaImage(shown[i]),
                        if (i == shown.length - 1 && extra > 0)
                          Container(
                            color: Colors.black54,
                            alignment: Alignment.center,
                            child: Text(
                              '+$extra',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: AppFont.f22,
                                  fontWeight: FontWeight.w700),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mediaImage(Message msg) {
    final path = _mediaPathOf(msg);
    if (path == null) return _fixedMedia(_mediaError());

    final future = _mediaUrlFutures.putIfAbsent(
        path, () => _resolveMediaUrl(path, msg));
    return FutureBuilder<String?>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return _fixedMedia(_mediaPlaceholder());
        }
        final url = snap.data;
        if (url == null) return _fixedMedia(_mediaError());

        return GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => _ImageViewerPage(url: url)),
          ),
          child: _fixedMedia(url.startsWith('http')
              ? CachedNetworkImage(
                  imageUrl: url,
                  memCacheWidth: 440,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => _mediaPlaceholder(),
                  errorWidget: (_, __, ___) => _mediaError(),
                )
              : Image.file(
                  File(url),
                  cacheWidth: 440,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _mediaError(),
                )),
        );
      },
    );
  }

  Widget _mediaVideo(Message msg) {
    final path = _mediaPathOf(msg);
    if (path == null) return _mediaError();

    return GestureDetector(
      onTap: () => _openVideo(path, msg),
      child: Container(
        width: 220,
        height: 140,
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: AppR.r12,
        ),
        child: const Center(
          child: Icon(AppIcons.circlePlay, color: Colors.white, size: 52),
        ),
      ),
    );
  }

  Future<void> _openVideo(String path, Message msg) async {
    final url = await _resolveMediaUrl(path, msg);
    if (!mounted) return;
    if (url == null) {
      _showSnack('Video açılamadı', isError: true);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _VideoPlayerPage(url: url)),
    );
  }

  /// Dosyayı geçici klasöre indirir ve cihazdaki uygun uygulamayla açar.
  Future<void> _openFile(String path, Message msg) async {
    final url = await _resolveMediaUrl(path, msg);
    if (!mounted) return;
    if (url == null) {
      _showSnack('Dosya bağlantısı alınamadı', isError: true);
      return;
    }
    // Şifreli dosya zaten yerel olarak çözüldü
    if (!url.startsWith('http')) {
      await OpenFilex.open(url);
      return;
    }

    _showSnack('Dosya indiriliyor...');
    final client = HttpClient();
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${path.split('/').last}');

      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close();
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}');
      }
      await res.pipe(file.openWrite());

      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done) {
        _showSnack('Dosya açılamadı: ${result.message}', isError: true);
      }
    } catch (e) {
      _showSnack('Dosya indirilemedi: $e', isError: true);
    } finally {
      client.close();
    }
  }

  Widget _mediaAudio(Message msg, Color textColor) {
    final path = _mediaPathOf(msg);
    if (path == null) return _mediaError();
    return _AudioPlayerTile(
      key: ValueKey('audio_${msg.id}'),
      urlLoader: () => _resolveMediaUrl(path, msg),
      color: textColor,
      seed: msg.id.toString(),
    );
  }

  /// Dosya türüne göre renkli rozet (PDF, arşiv, belge, tablo, sunum, ses, metin)
  Widget _fileTypeBadge(String name) {
    final dot = name.lastIndexOf('.');
    final ext = dot == -1 ? '' : name.substring(dot + 1).toLowerCase();
    final spec = _fileSpec(ext);
    return Container(
      width: 44,
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s6),
      decoration: BoxDecoration(
        color: spec.color.withOpacity(0.18),
        borderRadius: AppR.r10,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(spec.icon, color: spec.color, size: 22),
          const SizedBox(height: AppSpace.s2),
          Text(
            ext.isEmpty ? 'DOSYA' : ext.toUpperCase().substring(0, ext.length > 4 ? 4 : ext.length),
            style: TextStyle(color: spec.color, fontSize: 9, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  ({IconData icon, Color color}) _fileSpec(String ext) {
    switch (ext) {
      case 'pdf':
        return (icon: AppIcons.fileText, color: AppBrand.cEF4444);
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return (icon: AppIcons.fileArchive, color: AppBrand.cF59E0B);
      case 'doc':
      case 'docx':
        return (icon: AppIcons.fileText, color: AppBrand.c3B82F6);
      case 'xls':
      case 'xlsx':
      case 'csv':
        return (icon: AppIcons.table, color: AppBrand.c22C55E);
      case 'ppt':
      case 'pptx':
        return (icon: AppIcons.presentation, color: AppBrand.cF97316);
      case 'mp3':
      case 'wav':
      case 'm4a':
      case 'ogg':
        return (icon: AppIcons.fileAudio, color: AppBrand.cA855F7);
      case 'txt':
      case 'md':
        return (icon: AppIcons.newspaper, color: AppBrand.c94A3B8);
      default:
        return (icon: AppIcons.file, color: AppBrand.c94A3B8);
    }
  }

  Widget _mediaFile(Message msg, Color textColor) {
    final path = _mediaPathOf(msg);
    if (path == null) return _mediaError();
    final name = path.split('/').last;

    return InkWell(
      onTap: () => _openFile(path, msg),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _fileTypeBadge(name),
          const SizedBox(width: AppSpace.s10),
          Flexible(
            child: Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: textColor, fontSize: AppFont.f14),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // YANIT ÖNİZLEME / GİRİŞ / KAYIT ÇUBUKLARI
  // ==========================================
  Widget _buildReplyPreview() {
    if (_replyTo == null) return const SizedBox.shrink();
    final r = _replyTo!;
    final mine = r.senderId == _service.currentUser?.id;

    return Container(
      color: context.appColors.surface,
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      child: Row(
        children: [
          Container(width: 3, height: 36, color: context.appColors.primary),
          const SizedBox(width: AppSpace.s10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mine ? 'Sen' : widget.otherUser.username,
                  style: TextStyle(
                    color: context.appColors.primary,
                    fontSize: AppFont.f12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _previewText(r),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: context.appColors.textSecondary, fontSize: AppFont.f13),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(AppIcons.x, color: context.appColors.textSecondary),
            onPressed: () => setState(() => _replyTo = null),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar() {
    final c = context.appColors;
    const double h = 48; // hap şeklinin yüksekliği
    // Dış katman şeffaf: yalnızca hap görünür, arka planda kutu yok
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
        child: Container(
          constraints: const BoxConstraints(minHeight: h),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4, vertical: AppSpace.s4),
          decoration: BoxDecoration(
            color: c.surfaceVariant,
            borderRadius: BorderRadius.circular(h / 2),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _pillIcon(c, AppIcons.circlePlus, _isUploading ? null : _showAttachmentMenu),
              Expanded(
                child: Shortcuts(
                  shortcuts: isDesktopShell
                      ? const {
                          SingleActivator(LogicalKeyboardKey.keyF, control: true): _FindIntent(),
                          SingleActivator(LogicalKeyboardKey.keyF, control: true, shift: true): _FindIntent(),
                          SingleActivator(LogicalKeyboardKey.keyE, control: true): _EmojiIntent(),
                          SingleActivator(LogicalKeyboardKey.keyE, alt: true): _EmojiIntent(),
                          SingleActivator(LogicalKeyboardKey.keyT, alt: true): _EmojiIntent(),
                          SingleActivator(LogicalKeyboardKey.keyG, alt: true): _GifIntent(),
                          SingleActivator(LogicalKeyboardKey.keyA, alt: true): _AttachIntent(),
                          SingleActivator(LogicalKeyboardKey.keyR, alt: true): _ReplyLastIntent(),
                          SingleActivator(LogicalKeyboardKey.keyD, alt: true): _ForwardLastIntent(),
                          SingleActivator(LogicalKeyboardKey.arrowUp, control: true): _EditLastIntent(),
                          SingleActivator(LogicalKeyboardKey.keyI, alt: true): _InfoIntent(),
                          SingleActivator(LogicalKeyboardKey.keyP, alt: true): _InfoIntent(),
                          SingleActivator(LogicalKeyboardKey.digit8, alt: true): _StarIntent(),
                          SingleActivator(LogicalKeyboardKey.period, shift: true): _SpeedUpIntent(),
                          SingleActivator(LogicalKeyboardKey.comma, shift: true): _SpeedDownIntent(),
                          SingleActivator(LogicalKeyboardKey.enter): _SendIntent(),
                          SingleActivator(LogicalKeyboardKey.escape): _CancelIntent(),
                        }
                      : const {},
                  child: Actions(
                    actions: {
                      _SendIntent: CallbackAction<_SendIntent>(onInvoke: (_) {
                        _send();
                        return null;
                      }),
                      _FindIntent: CallbackAction<_FindIntent>(onInvoke: (_) {
                        _showSearchSheet();
                        return null;
                      }),
                      _EmojiIntent: CallbackAction<_EmojiIntent>(onInvoke: (_) {
                        _toggleEmoji();
                        return null;
                      }),
                      _GifIntent: CallbackAction<_GifIntent>(onInvoke: (_) {
                        _showGifSearch();
                        return null;
                      }),
                      _AttachIntent: CallbackAction<_AttachIntent>(onInvoke: (_) {
                        _showAttachmentMenu();
                        return null;
                      }),
                      _ReplyLastIntent: CallbackAction<_ReplyLastIntent>(onInvoke: (_) {
                        final m = _lastMessage(mine: false);
                        if (m != null) _startReply(m);
                        return null;
                      }),
                      _ForwardLastIntent: CallbackAction<_ForwardLastIntent>(onInvoke: (_) {
                        final m = _lastMessage(mine: null);
                        if (m != null) _showForwardSheet(m);
                        return null;
                      }),
                      _EditLastIntent: CallbackAction<_EditLastIntent>(onInvoke: (_) {
                        final m = _lastMessage(mine: true);
                        if (m != null) _editMessageDialog(m);
                        return null;
                      }),
                      _StarIntent: CallbackAction<_StarIntent>(onInvoke: (_) {
                        final m = _lastMessage(mine: null);
                        if (m != null) _toggleStar(m);
                        return null;
                      }),
                      _SpeedUpIntent: CallbackAction<_SpeedUpIntent>(onInvoke: (_) {
                        _AudioPlayerTileState.active?.stepSpeed(1);
                        return null;
                      }),
                      _SpeedDownIntent: CallbackAction<_SpeedDownIntent>(onInvoke: (_) {
                        _AudioPlayerTileState.active?.stepSpeed(-1);
                        return null;
                      }),
                      _InfoIntent: CallbackAction<_InfoIntent>(onInvoke: (_) {
                        if (widget.isGroup) {
                          _openGroupInfo();
                        } else {
                          _openProfilePreview();
                        }
                        return null;
                      }),
                      _CancelIntent: CallbackAction<_CancelIntent>(onInvoke: (_) {
                        setState(() {
                          if (_showEmoji) {
                            _showEmoji = false;
                          } else {
                            _replyTo = null;
                          }
                        });
                        return null;
                      }),
                    },
                    child: TextField(
                  controller: _controller,
                  focusNode: _inputFocus,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(color: c.textPrimary, fontSize: 15),
                  onChanged: _onTyping,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s6, vertical: AppSpace.s10),
                    hintText: 'Mesaj yaz...',
                    hintStyle: TextStyle(color: c.textHint),
                  ),
                ),
                    ),
                  ),
                ),
              _pillIcon(
                c,
                _showEmoji ? AppIcons.keyboard : AppIcons.smile,
                _toggleEmoji,
                tooltip: 'Emoji ve çıkartmalar',
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _controller,
                builder: (context, value, _) {
                  final hasText = value.text.trim().isNotEmpty;
                  return Material(
                    color: c.primary,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: hasText
                          ? (_isSending ? null : () => _send())
                          : () => _startRecording(),
                      onLongPress: hasText && !_isSending ? () => _scheduleFlow() : null,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          hasText ? AppIcons.send : AppIcons.mic,
                          color: Colors.white,
                          size: 19,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pillIcon(AppColors c, IconData icon, VoidCallback? onTap, {String? tooltip}) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(AppSpace.s6),
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      icon: Icon(icon, color: c.textSecondary, size: 22),
    );
  }

  /// Canlı ses dalgası: son örneklerin seviyesi çubuk olarak
  Widget _waveform(Color color) {
    return SizedBox(
      height: 28,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          for (final v in _waveBars)
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 3,
              height: 4 + 24 * v,
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                color: color.withOpacity(0.5 + 0.5 * v),
                borderRadius: AppR.r2,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRecordingBar() {
    final mm = (_recordSeconds ~/ 60).toString().padLeft(2, '0');
    final ss = (_recordSeconds % 60).toString().padLeft(2, '0');

    return Container(
      color: context.appColors.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(AppIcons.trash2, color: Colors.redAccent),
                onPressed: () => _stopRecording(send: false),
              ),
              const Icon(AppIcons.circle,
                  color: Colors.redAccent, size: 14),
              const SizedBox(width: AppSpace.s8),
              Text(
                '$mm:$ss',
                style: TextStyle(
                    color: context.appColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: AppSpace.s10),
              Expanded(child: _waveform(context.appColors.primary)),
              const SizedBox(width: AppSpace.s6),
              CircleAvatar(
                backgroundColor: context.appColors.primary,
                radius: 22,
                child: IconButton(
                  icon: const Icon(AppIcons.send, color: Colors.white, size: 20),
                  onPressed: () => _stopRecording(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// KAYDIRARAK YANITLA
// ============================================================
class _SwipeToReply extends StatefulWidget {
  final Widget child;
  final VoidCallback onReply; // sola kaydır: yanıtla
  final VoidCallback? onForward; // sağa kaydır: ilet
  final bool enabled;
  const _SwipeToReply({
    required this.child,
    required this.onReply,
    this.onForward,
    this.enabled = true,
  });

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply> {
  static const double _trigger = 56;
  static const double _max = 72;
  double _dx = 0; // + sağa, - sola
  bool _triggered = false;

  void _reset() {
    if (!mounted) return;
    setState(() {
      _dx = 0;
      _triggered = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final c = context.appColors;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) {
        setState(() => _dx = (_dx + d.delta.dx).clamp(-_max, _max).toDouble());
        if (!_triggered && _dx.abs() >= _trigger) {
          _triggered = true;
          HapticFeedback.selectionClick();
        }
      },
      onHorizontalDragEnd: (_) {
        if (_triggered) {
          if (_dx > 0) {
            widget.onForward?.call(); // soldan sağa: ilet
          } else {
            widget.onReply(); // sağdan sola: yanıtla
          }
        }
        _reset();
      },
      onHorizontalDragCancel: _reset,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Sağa kaydırınca iletme simgesi (sol tarafta belirir)
          if (_dx > 0)
            Positioned(
              left: 8,
              top: 0,
              bottom: 0,
              child: Center(
                child: Opacity(
                  opacity: (_dx / _trigger).clamp(0.0, 1.0).toDouble(),
                  child: Icon(AppIcons.forward, color: c.primary),
                ),
              ),
            ),
          // Sola kaydırınca yanıtla simgesi (sağ tarafta belirir)
          if (_dx < 0)
            Positioned(
              right: 8,
              top: 0,
              bottom: 0,
              child: Center(
                child: Opacity(
                  opacity: (-_dx / _trigger).clamp(0.0, 1.0).toDouble(),
                  child: Icon(AppIcons.reply, color: c.primary),
                ),
              ),
            ),
          Transform.translate(offset: Offset(_dx, 0), child: widget.child),
        ],
      ),
    );
  }
}

// ============================================================
// SES OYNATICI
// ============================================================
class _AudioPlayerTile extends StatefulWidget {
  final Future<String?> Function() urlLoader;
  final Color color;
  final String seed;
  const _AudioPlayerTile({
    super.key,
    required this.urlLoader,
    required this.color,
    required this.seed,
  });

  @override
  State<_AudioPlayerTile> createState() => _AudioPlayerTileState();
}

class _AudioPlayerTileState extends State<_AudioPlayerTile> {
  static _AudioPlayerTileState? _current;

  static const List<double> _speeds = [1.0, 1.5, 2.0];
  int _speedIndex = 0;

  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Duration?>? _durSub;
  Duration _duration = Duration.zero;
  bool _loading = false;
  bool _loaded = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _durSub = _player.durationStream.listen((d) {
      if (d != null && mounted) setState(() => _duration = d);
    });
  }

  @override
  void dispose() {
    if (_current == this) _current = null;
    _durSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  /// Klavye kısayolu için: son oynatılan sesli mesaj
  static _AudioPlayerTileState? active;

  /// Hızı bir adım ileri (+1) ya da geri (-1) alır
  Future<void> stepSpeed(int dir) async {
    _speedIndex = (_speedIndex + dir) % _speeds.length;
    if (_speedIndex < 0) _speedIndex += _speeds.length;
    try {
      await _player.setSpeed(_speeds[_speedIndex]);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _cycleSpeed() async {
    _speedIndex = (_speedIndex + 1) % _speeds.length;
    try {
      await _player.setSpeed(_speeds[_speedIndex]);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _toggle() async {
    if (_loading) return;
    _AudioPlayerTileState.active = this;
    try {
      if (!_loaded) {
        setState(() {
          _loading = true;
          _failed = false;
        });
        final url = await widget.urlLoader();
        if (url == null) throw Exception('url yok');
        if (url.startsWith('http')) {
          await _player.setUrl(url);
        } else {
          await _player.setFilePath(url);
        }
        _loaded = true;
        if (mounted) setState(() => _loading = false);
      }

      final completed = _player.processingState == ProcessingState.completed;
      if (_player.playing && !completed) {
        await _player.pause();
      } else {
        if (completed) await _player.seek(Duration.zero);
        if (_current != null && _current != this) {
          unawaited(_current!._player.pause());
        }
        _current = this;
        unawaited(_player.play());
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      child: Row(
        children: [
          StreamBuilder<PlayerState>(
            stream: _player.playerStateStream,
            builder: (context, snap) {
              final st = snap.data;
              final showPause = (st?.playing ?? false) &&
                  st?.processingState != ProcessingState.completed;

              if (_loading) {
                return const SizedBox(
                  width: 40,
                  height: 40,
                  child: Padding(
                    padding: EdgeInsets.all(AppSpace.s10),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              }
              return IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                icon: Icon(
                  _failed
                      ? AppIcons.circleAlert
                      : (showPause ? AppIcons.pause : AppIcons.play),
                  color: widget.color,
                  size: 28,
                ),
                onPressed: _toggle,
              );
            },
          ),
          Expanded(
            child: StreamBuilder<Duration>(
              stream: _player.positionStream,
              builder: (context, snap) {
                final pos = snap.data ?? Duration.zero;
                final total = _duration.inMilliseconds;
                final value = total == 0
                    ? 0.0
                    : (pos.inMilliseconds / total).clamp(0.0, 1.0);

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        thumbShape:
                            const RoundSliderThumbShape(enabledThumbRadius: 5),
                        overlayShape: SliderComponentShape.noOverlay,
                        activeTrackColor: widget.color,
                        inactiveTrackColor: widget.color.withOpacity(0.3),
                        thumbColor: widget.color,
                      ),
                      child: _Waveform(
                        seed: widget.seed,
                        progress: value,
                        color: widget.color,
                        onSeek: _loaded && total > 0
                            ? (v) => _player.seek(
                                Duration(milliseconds: (v * total).round()))
                            : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: AppSpace.s8),
                      child: Row(
                        children: [
                          Text(
                            _loaded
                                ? '${_fmt(pos)} / ${_fmt(_duration)}'
                                : 'Ses',
                            style: TextStyle(
                                color: widget.color.withOpacity(0.8),
                                fontSize: AppFont.f11),
                          ),
                          const Spacer(),
                          if (_loaded)
                            GestureDetector(
                              onTap: _cycleSpeed,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpace.s6, vertical: 1),
                                decoration: BoxDecoration(
                                  borderRadius: AppR.r8,
                                  border: Border.all(
                                      color: widget.color.withOpacity(0.6)),
                                ),
                                child: Text(
                                  _speeds[_speedIndex] ==
                                          _speeds[_speedIndex].roundToDouble()
                                      ? '${_speeds[_speedIndex].toInt()}x'
                                      : '${_speeds[_speedIndex]}x',
                                  style: TextStyle(
                                      color: widget.color, fontSize: AppFont.f10),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// TAM EKRAN RESİM
// ============================================================
class _ImageViewerPage extends StatelessWidget {
  final String url;
  const _ImageViewerPage({required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: url.startsWith('http')
              ? CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.contain,
                  placeholder: (_, __) =>
                      CircularProgressIndicator(color: context.appColors.primary),
                  errorWidget: (_, __, ___) => const Icon(
                      AppIcons.imageOff,
                      color: Colors.white54,
                      size: 48),
                )
              : Image.file(File(url), fit: BoxFit.contain),
        ),
      ),
    );
  }
}

// ============================================================
// TAM EKRAN VİDEO
// ============================================================
class _VideoPlayerPage extends StatefulWidget {
  final String url;
  const _VideoPlayerPage({required this.url});

  @override
  State<_VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<_VideoPlayerPage> {
  static const List<double> _speeds = [1.0, 1.5, 2.0];

  VideoPlayerController? _vc;
  Timer? _hideTimer;
  bool _error = false;
  bool _controlsVisible = true;
  int _speedIndex = 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final vc = widget.url.startsWith('http')
        ? VideoPlayerController.networkUrl(Uri.parse(widget.url))
        : VideoPlayerController.file(File(widget.url));
    _vc = vc;
    try {
      await vc.initialize();
      if (!mounted) return;
      await vc.play();
      if (!mounted) return;
      setState(() {});
      _scheduleHide();
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _vc?.dispose();
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      final vc = _vc;
      if (mounted && vc != null && vc.value.isPlaying) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _scheduleHide();
  }

  Future<void> _togglePlay() async {
    final vc = _vc;
    if (vc == null) return;
    try {
      final v = vc.value;
      final ended = v.duration > Duration.zero && v.position >= v.duration;
      if (v.isPlaying && !ended) {
        await vc.pause();
        _hideTimer?.cancel();
      } else {
        if (ended) await vc.seekTo(Duration.zero);
        await vc.play();
        _scheduleHide();
      }
    } catch (_) {}
  }

  Future<void> _cycleSpeed() async {
    final vc = _vc;
    if (vc == null) return;
    _speedIndex = (_speedIndex + 1) % _speeds.length;
    try {
      await vc.setPlaybackSpeed(_speeds[_speedIndex]);
    } catch (_) {}
    if (mounted) setState(() {});
    _scheduleHide();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Widget _buildControls(VideoPlayerController vc) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: vc,
      builder: (context, v, _) {
        final pos = v.position;
        final dur = v.duration;
        final ended = dur > Duration.zero && pos >= dur;
        final showPause = v.isPlaying && !ended;
        final speed = _speeds[_speedIndex];

        return Container(
          color: Colors.black26,
          child: SafeArea(
            child: Column(
              children: [
                const Spacer(),
                IconButton(
                  iconSize: 64,
                  color: Colors.white,
                  icon: Icon(showPause
                      ? AppIcons.circlePause
                      : AppIcons.circlePlay),
                  onPressed: _togglePlay,
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      VideoProgressIndicator(
                        vc,
                        allowScrubbing: true,
                        colors: VideoProgressColors(
                          playedColor: context.appColors.primary,
                          bufferedColor: Colors.white24,
                          backgroundColor: Colors.white12,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s8),
                      Row(
                        children: [
                          Text(
                            '${_fmt(pos)} / ${_fmt(dur)}',
                            style: const TextStyle(
                                color: Colors.white, fontSize: AppFont.f12),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: _cycleSpeed,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpace.s8, vertical: AppSpace.s2),
                              decoration: BoxDecoration(
                                borderRadius: AppR.r8,
                                border: Border.all(color: Colors.white70),
                              ),
                              child: Text(
                                speed == speed.roundToDouble()
                                    ? '${speed.toInt()}x'
                                    : '${speed}x',
                                style: const TextStyle(
                                    color: Colors.white, fontSize: AppFont.f12),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final vc = _vc;
    final ready = vc != null && vc.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: _error
          ? const Center(
              child: Text('Video oynatılamadı',
                  style: TextStyle(color: Colors.white70)),
            )
          : !ready
              ? Center(child: AppLoader())
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleControls,
                  child: Stack(
                    children: [
                      Center(
                        child: AspectRatio(
                          aspectRatio: vc.value.aspectRatio > 0
                              ? vc.value.aspectRatio
                              : 16 / 9,
                          child: VideoPlayer(vc),
                        ),
                      ),
                      Positioned.fill(
                        child: AnimatedOpacity(
                          opacity: _controlsVisible ? 1 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: IgnorePointer(
                            ignoring: !_controlsVisible,
                            child: _buildControls(vc),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}

// ============================================================
// GIF ARAMA SAYFASI (Supabase Edge Function)
// ============================================================
class _GifSearchSheet extends StatefulWidget {
  const _GifSearchSheet();

  @override
  State<_GifSearchSheet> createState() => _GifSearchSheetState();
}

class _GifSearchSheetState extends State<_GifSearchSheet> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  List<String> _gifs = [];
  bool _loading = false;
  bool _error = false;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _search(q.trim());
    });
  }

  Future<void> _search(String query) async {
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _error = false;
    });

    try {
      final res = await Supabase.instance.client.functions.invoke(
        _kGifFunctionName,
        body: {'query': query, 'q': query, 'limit': 30},
      );
      final urls = _parseGifs(res.data);
      if (!mounted || id != _requestId) return;
      setState(() {
        _gifs = urls;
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

  /// Farklı GIF servislerinin cevap biçimlerini tolere eder.
  static List<String> _parseGifs(dynamic data) {
    dynamic d = data;
    if (d is String) {
      try {
        d = jsonDecode(d);
      } catch (_) {}
    }
    if (d is Map) {
      d = d['results'] ?? d['gifs'] ?? d['data'] ?? d['items'] ?? [];
    }
    if (d is! List) return [];

    final out = <String>[];
    for (final item in d) {
      final url = _extractUrl(item);
      if (url != null) out.add(url);
    }
    return out;
  }

  static String? _extractUrl(dynamic item) {
    if (item is String) return item.startsWith('http') ? item : null;
    if (item is! Map) return null;

    for (final k in ['url', 'gif', 'gif_url', 'media_url', 'src']) {
      final v = item[k];
      if (v is String && v.startsWith('http')) return v;
    }
    try {
      final v = item['images']['fixed_height']['url'];
      if (v is String && v.startsWith('http')) return v;
    } catch (_) {}
    try {
      final v = item['media_formats']['gif']['url'];
      if (v is String && v.startsWith('http')) return v;
    } catch (_) {}
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.7;

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: context.appColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: AppSpace.s12),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: context.appColors.border,
                borderRadius: AppR.r2,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpace.s12),
              child: TextField(
                controller: _searchController,
                onChanged: _onChanged,
                style: TextStyle(color: context.appColors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'GIF ara...',
                  hintStyle: TextStyle(color: context.appColors.textSecondary),
                  prefixIcon:
                      Icon(AppIcons.search, color: context.appColors.textSecondary),
                  filled: true,
                  fillColor: context.appColors.background,
                  contentPadding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
                  border: OutlineInputBorder(
                    borderRadius: AppR.r24,
                    borderSide: BorderSide(color: context.appColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: AppR.r24,
                    borderSide: BorderSide(color: context.appColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: AppR.r24,
                    borderSide: BorderSide(color: context.appColors.primary),
                  ),
                ),
              ),
            ),
            Expanded(child: _buildResults()),
          ],
        ),
      ),
    );
  }

  Widget _buildResults() {
    if (_loading) {
      return Center(child: AppLoader());
    }
    if (_error) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('GIF\'ler yüklenemedi',
                style: TextStyle(color: context.appColors.textSecondary)),
            TextButton(
              onPressed: () => _search(_searchController.text.trim()),
              child: Text('Tekrar dene',
                  style: TextStyle(color: context.appColors.primary)),
            ),
          ],
        ),
      );
    }
    if (_gifs.isEmpty) {
      return Center(
        child: Text('Sonuç bulunamadı',
            style: TextStyle(color: context.appColors.textSecondary)),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: _gifs.length,
      itemBuilder: (context, i) {
        final url = _gifs[i];
        return GestureDetector(
          onTap: () => Navigator.pop(context, url),
          child: ClipRRect(
            borderRadius: AppR.r12,
            child: CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              placeholder: (_, __) =>
                  Container(color: Colors.black.withOpacity(0.2)),
              errorWidget: (_, __, ___) => Container(
                color: Colors.black.withOpacity(0.2),
                child: const Icon(AppIcons.imageOff,
                    color: Colors.white54),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ============================================================
// "YAZIYOR" ANİMASYONU (üç nokta)
// ============================================================
class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        Widget dot(int i) {
          final t = (_c.value - i * 0.2) % 1.0;
          final lift = (t < 0.5 ? t : 1 - t) * 2;
          return Transform.translate(
            offset: Offset(0, -4 * lift),
            child: Container(
              width: 7,
              height: 7,
              margin: const EdgeInsets.symmetric(horizontal: AppSpace.s2),
              decoration: BoxDecoration(
                color: context.appColors.primary.withOpacity(0.4 + 0.6 * lift),
                shape: BoxShape.circle,
              ),
            ),
          );
        }

        return SizedBox(
          height: 14,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [dot(0), dot(1), dot(2)],
          ),
        );
      },
    );
  }
}


// ============================================================
// SES DALGA FORMU (görsel; mesaja özgü, dokunarak ileri sarma)
// ============================================================
class _Waveform extends StatelessWidget {
  final String seed;
  final double progress;
  final Color color;
  final void Function(double)? onSeek;

  const _Waveform({
    required this.seed,
    required this.progress,
    required this.color,
    this.onSeek,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      void seekAt(double dx) {
        if (onSeek == null || c.maxWidth <= 0) return;
        onSeek!((dx / c.maxWidth).clamp(0.0, 1.0));
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => seekAt(d.localPosition.dx),
        onHorizontalDragUpdate: (d) => seekAt(d.localPosition.dx),
        child: SizedBox(
          height: 28,
          width: double.infinity,
          child: CustomPaint(
            painter: _WavePainter(seed: seed, progress: progress, color: color),
          ),
        ),
      );
    });
  }
}

class _WavePainter extends CustomPainter {
  final String seed;
  final double progress;
  final Color color;

  _WavePainter({required this.seed, required this.progress, required this.color});

  static const int _bars = 36;

  @override
  void paint(Canvas canvas, Size size) {
    final barW = size.width / _bars;
    final played = Paint()..color = color;
    final idle = Paint()..color = color.withOpacity(0.35);
    final h = seed.codeUnits.fold<int>(7, (a, b) => (a * 31 + b) & 0x7fffffff);
    for (var i = 0; i < _bars; i++) {
      // Mesaja özgü, sabit ama doğal görünen yükseklikler
      final v = ((h ^ (i * 2654435761 & 0x7fffffff)) % 70 + 30) / 100.0;
      final barH = size.height * v;
      final x = i * barW + barW * 0.2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, (size.height - barH) / 2, barW * 0.6, barH),
        const Radius.circular(2),
      );
      canvas.drawRRect(rect, (i / _bars) <= progress ? played : idle);
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) =>
      old.progress != progress || old.seed != seed || old.color != color;
}

// ============================================================
// BAĞLANTI ÖNİZLEME KARTI
// ============================================================
class _LinkPreviewCard extends StatefulWidget {
  final String url;
  final Color textColor;
  const _LinkPreviewCard({required this.url, required this.textColor});

  @override
  State<_LinkPreviewCard> createState() => _LinkPreviewCardState();
}

class _LinkPreviewCardState extends State<_LinkPreviewCard> {
  late final Future<Map<String, dynamic>?> _future =
      SupabaseService().linkPreview(widget.url);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _future,
      builder: (context, snap) {
        final d = snap.data;
        if (d == null) return const SizedBox.shrink();
        final title = (d['title'] ?? '').toString();
        final desc = (d['description'] ?? '').toString();
        final image = d['image']?.toString();
        if (title.isEmpty && image == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: AppSpace.s6),
          child: InkWell(
            borderRadius: AppR.r10,
            onTap: () => openExternalLink(context, widget.url),
            child: Container(
              width: 220,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.18),
                borderRadius: AppR.r10,
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (image != null && image.isNotEmpty)
                    Image.network(image,
                        height: 110,
                        width: 220,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                  Padding(
                    padding: const EdgeInsets.all(AppSpace.s8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (title.isNotEmpty)
                          Text(title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: widget.textColor,
                                  fontSize: AppFont.f13,
                                  fontWeight: FontWeight.w600)),
                        if (desc.isNotEmpty)
                          Text(desc,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: widget.textColor.withOpacity(0.8),
                                  fontSize: AppFont.f12)),
                        Text((d['site'] ?? '').toString(),
                            style: TextStyle(
                                color: widget.textColor.withOpacity(0.6),
                                fontSize: AppFont.f11)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ============================================================
// ANINDA GÖSTERİLEN GÖNDERİLEN MESAJ
// ============================================================
class _Pend {
  final String localId = 'local_${DateTime.now().microsecondsSinceEpoch}';
  final String clientId = newClientMessageId();
  final String text;
  final String? replyToId;
  final DateTime at = DateTime.now();
  bool failed = false;

  _Pend(this.text, this.replyToId);

  Message toMessage(String me, String convId) => Message(
        id: localId,
        conversationId: convId,
        senderId: me,
        content: text,
        type: 'text',
        replyToId: replyToId,
        createdAt: at,
      );
}

// ============================================================
// ÇIKARTMALAR: cihazda çizilen renkli rozetler (ağ gerektirmez)
// ============================================================
class _StickerSpec {
  final String id;
  final IconData icon;
  final List<Color> colors;
  const _StickerSpec(this.id, this.icon, this.colors);
}

const List<_StickerSpec> kStickers = [
  _StickerSpec('heart', AppIcons.heart, [AppBrand.cF472B6, AppBrand.cEF4444]),
  _StickerSpec('star', AppIcons.star, [AppBrand.cFDE68A, AppBrand.cF59E0B]),
  _StickerSpec('thumbs', AppIcons.thumbsUp, [AppBrand.c60A5FA, AppBrand.c2563EB]),
  _StickerSpec('fire', AppIcons.flame, [AppBrand.cFB923C, AppBrand.cEF4444]),
  _StickerSpec('party', AppIcons.partyPopper, [AppBrand.cA1A1AA, AppBrand.c52525B]),
  _StickerSpec('smile', AppIcons.smile, [AppBrand.cFDE68A, AppBrand.cF59E0B]),
  _StickerSpec('cake', AppIcons.cake, [AppBrand.cFBCFE8, AppBrand.cDB2777]),
  _StickerSpec('rocket', AppIcons.rocket, [AppBrand.c93C5FD, AppBrand.c1D4ED8]),
  _StickerSpec('coffee', AppIcons.coffee, [AppBrand.cD6B48A, AppBrand.c92400E]),
  _StickerSpec('music', AppIcons.music, [AppBrand.c86EFAC, AppBrand.c15803D]),
  _StickerSpec('sun', AppIcons.sun, [AppBrand.cFDE68A, AppBrand.cEA580C]),
  _StickerSpec('bolt', AppIcons.zap, [AppBrand.c67E8F9, AppBrand.c0891B2]),
];