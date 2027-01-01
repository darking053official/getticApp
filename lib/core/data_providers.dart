// ============================================================
// lib/core/data_providers.dart
// (.txt olarak verildi. Projeye eklerken adını data_providers.dart yapın.)
// Riverpod veri sağlayıcıları (aşama 2): arkadaşlar, istekler, hikayeler.
// Sayfalar ref.watch ile dinler; değişiklikten sonra ref.refresh / ref.invalidate ile yenilenir.
// ============================================================

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import '../models/message.dart';
import '../models/profile.dart';
import '../services/friend_service.dart';
import '../services/supabase_service.dart';

final supabaseProvider = Provider<SupabaseClient>((ref) => Supabase.instance.client);

List<Map<String, dynamic>> _asMaps(dynamic res) =>
    (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// Arkadaş listesi; her arkadaşa profil kimliği ve avatar eklenir (short_id ile)
final myFriendsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  // my_friends fonksiyonu id, username ve avatar_url alanlarını zaten döndürür
  return FriendService.instance.friends();
});

/// Bana gelen arkadaşlık istekleri
final incomingRequestsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  return FriendService.instance.incoming();
});

/// Hikaye tablosundaki her değişiklikte (ekleme, silme, güncelleme) hikaye sağlayıcılarını yeniler.
/// Ardışık değişiklikler için 400 ms bekler. Sayfa bunu izlediği sürece açık kalır.
final storiesRealtimeProvider = Provider<void>((ref) {
  final sb = ref.watch(supabaseProvider);
  Timer? debounce;
  final channel = sb
      .channel('stories-realtime')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'stories',
        callback: (_) {
          debounce?.cancel();
          debounce = Timer(const Duration(milliseconds: 400), () {
            ref.invalidate(feedStoriesProvider);
            ref.invalidate(myStoriesProvider);
          });
        },
      )
      .subscribe();
  ref.onDispose(() {
    debounce?.cancel();
    sb.removeChannel(channel);
  });
});

/// Arkadaşlık tablosundaki her değişiklikte (istek, kabul, silme) arkadaş listesini ve istekleri yeniler.
/// Ardışık değişiklikler için 400 ms bekler. Arkadaş sayfası bunu okuduğu sürece açık kalır.
final friendsRealtimeProvider = Provider<void>((ref) {
  final sb = ref.watch(supabaseProvider);
  Timer? debounce;
  final channel = sb
      .channel('friendships-realtime')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'friendships',
        callback: (_) {
          debounce?.cancel();
          debounce = Timer(const Duration(milliseconds: 400), () {
            ref.invalidate(myFriendsProvider);
            ref.invalidate(incomingRequestsProvider);
          });
        },
      )
      .subscribe();
  ref.onDispose(() {
    debounce?.cancel();
    sb.removeChannel(channel);
  });
});

/// Arkadaşların hikayeleri (feed)
final feedStoriesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final sb = ref.watch(supabaseProvider);
  return _asMaps(await sb.rpc('feed_stories'));
});

/// Kendi hikayelerim
final myStoriesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final sb = ref.watch(supabaseProvider);
  return _asMaps(await sb.rpc('my_stories'));
});

// ---------- Aşama 2: sohbet listesi ve mesajlar ----------

/// Servis örneği (SupabaseService mevcut akışları ve RPC'leri sağlar)
final supabaseServiceProvider = Provider<SupabaseService>((ref) => SupabaseService());

/// Sohbet listesi: okunmamış sayılarıyla birlikte (chat_list_summary)
final chatConversationsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  return ref.watch(supabaseServiceProvider).getMyConversationsWithUnread();
});

/// Bir sohbetin mesajları: canlı akış (yeni mesajlar otomatik gelir)
final messagesStreamProvider =
    StreamProvider.autoDispose.family<List<Message>, String>((ref, conversationId) {
  return ref.watch(supabaseServiceProvider).streamMessages(conversationId);
});

// ---------- Aşama 1: ayarlar ve profil ----------

/// Uygulama ayarları (tema, ses, bildirim tercihleri). Değişince bağımlı widget'lar yeniden çizilir.
final appSettingsProvider = ChangeNotifierProvider<AppSettings>((ref) => AppSettings.instance);

/// Oturum açmış kullanıcının profili (yoksa null)
final myProfileProvider = FutureProvider.autoDispose<Profile?>((ref) async {
  return ref.watch(supabaseServiceProvider).getMyProfile();
});

// ---------- Aşama 3: yerel durum (ses kaydı) ----------

class RecordingState {
  final bool isRecording;
  final bool isStopping;
  final int seconds;
  const RecordingState({this.isRecording = false, this.isStopping = false, this.seconds = 0});

  RecordingState copyWith({bool? isRecording, bool? isStopping, int? seconds}) => RecordingState(
        isRecording: isRecording ?? this.isRecording,
        isStopping: isStopping ?? this.isStopping,
        seconds: seconds ?? this.seconds,
      );
}

class RecordingNotifier extends Notifier<RecordingState> {
  @override
  RecordingState build() => const RecordingState();

  void setRecording(bool v) => state = state.copyWith(isRecording: v);
  void setStopping(bool v) => state = state.copyWith(isStopping: v);
  void setSeconds(int v) => state = state.copyWith(seconds: v);
}

/// Sohbet ekranındaki ses kaydı durumu (kayıt açık mı, durduruluyor mu, kaç saniye)
final recordingProvider =
    NotifierProvider<RecordingNotifier, RecordingState>(RecordingNotifier.new);

// ---------- Aşama 3: grup görüşmesi kontrolleri ----------

class CallControlsState {
  final bool muted;
  final bool cameraOff;
  final bool noiseSuppression;
  final bool floatingVisible;
  final double volume;
  const CallControlsState({
    this.muted = false,
    this.cameraOff = false,
    this.noiseSuppression = true,
    this.floatingVisible = true,
    this.volume = 1.0,
  });

  CallControlsState copyWith({
    bool? muted,
    bool? cameraOff,
    bool? noiseSuppression,
    bool? floatingVisible,
    double? volume,
  }) =>
      CallControlsState(
        muted: muted ?? this.muted,
        cameraOff: cameraOff ?? this.cameraOff,
        noiseSuppression: noiseSuppression ?? this.noiseSuppression,
        floatingVisible: floatingVisible ?? this.floatingVisible,
        volume: volume ?? this.volume,
      );
}

class CallControlsNotifier extends Notifier<CallControlsState> {
  @override
  CallControlsState build() => CallControlsState(
        noiseSuppression: AppSettings.instance.callNoiseSuppression,
      );

  void setMuted(bool v) => state = state.copyWith(muted: v);
  void setCameraOff(bool v) => state = state.copyWith(cameraOff: v);
  void setNoiseSuppression(bool v) => state = state.copyWith(noiseSuppression: v);
  void setFloatingVisible(bool v) => state = state.copyWith(floatingVisible: v);
  void setVolume(double v) => state = state.copyWith(volume: v);

  /// Yeni görüşmede varsayılanlara dön (önceki görüşmenin durumu taşınmasın)
  void reset() => state = CallControlsState(
        noiseSuppression: AppSettings.instance.callNoiseSuppression,
      );
}

/// Grup görüşmesi kontrolleri: mikrofon, kamera, gürültü engelleme, yüzen kart, ses seviyesi
final groupCallControlsProvider =
    NotifierProvider<CallControlsNotifier, CallControlsState>(CallControlsNotifier.new);

// ---------- Aşama 3: canlı görüşme göstergeleri ----------

class CallLiveState {
  final Set<String> speaking;
  final bool localSpeaking;
  final int? pingMs;
  const CallLiveState({this.speaking = const {}, this.localSpeaking = false, this.pingMs});
}

class CallLiveNotifier extends Notifier<CallLiveState> {
  @override
  CallLiveState build() => const CallLiveState();

  /// Değer değişmediyse durumu güncellemez (her 350 ms'de gereksiz yeniden çizimi önler)
  void update({required Set<String> speaking, required bool localSpeaking, required int? pingMs}) {
    final same = state.localSpeaking == localSpeaking &&
        state.pingMs == pingMs &&
        state.speaking.length == speaking.length &&
        state.speaking.containsAll(speaking);
    if (same) return;
    state = CallLiveState(
      speaking: Set<String>.from(speaking),
      localSpeaking: localSpeaking,
      pingMs: pingMs,
    );
  }

  void reset() => state = const CallLiveState();
}

/// Konuşan katılımcılar, yerel konuşma durumu ve gecikme (ms)
final callLiveProvider = NotifierProvider<CallLiveNotifier, CallLiveState>(CallLiveNotifier.new);

// ---------- Aşama 4: sayfalar ----------

/// Bir grubun üyeleri (conversationId'ye göre ayrı önbellek)
final groupMembersProvider =
    FutureProvider.autoDispose.family<List<Profile>, String>((ref, conversationId) {
  return ref.watch(supabaseServiceProvider).getGroupMembers(conversationId);
});

/// Engellenen kullanıcılar
final blockedUsersProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final sb = ref.watch(supabaseProvider);
  return _asMaps(await sb.rpc('my_blocked_users'));
});

/// Açık oturumlar (cihazlar)
final mySessionsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final sb = ref.watch(supabaseProvider);
  return _asMaps(await sb.rpc('my_sessions'));
});

/// Son aramalar (kendi gönderdiğim ve bana gelen davetler, en yeni 50)
final callHistoryProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final sb = ref.watch(supabaseProvider);
  final me = sb.auth.currentUser?.id;
  if (me == null) return [];
  final rows = await sb
      .from('meet_invites')
      .select()
      .or('from_id.eq.$me,to_id.eq.$me')
      .order('created_at', ascending: false)
      .limit(50);
  return List<Map<String, dynamic>>.from(rows);
});

// ---------- Sosyal: gönderi akışı ----------

/// Gönderi akışı (en yeni 30): yazarın profili ve medyalar birlikte
final postsFeedProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final sb = ref.watch(supabaseProvider);
  final rows = await sb
      .from('posts')
      .select('id, author_id, caption, audio_title, audio_path, visibility, created_at, '
          'profiles!author_id(id, username, avatar_url), post_media(path, kind, position), '
          'post_likes(user_id), post_comments(id)')
      .order('created_at', ascending: false)
      .limit(30);
  return List<Map<String, dynamic>>.from(rows);
});

/// Bir gönderinin yorumları (en eskiden en yeniye)
final postCommentsProvider =
    FutureProvider.autoDispose.family<List<Map<String, dynamic>>, String>((ref, postId) async {
  final sb = ref.watch(supabaseProvider);
  final rows = await sb
      .from('post_comments')
      .select('id, author_id, body, created_at, profiles!author_id(username, avatar_url)')
      .eq('post_id', postId)
      .order('created_at', ascending: true);
  return List<Map<String, dynamic>>.from(rows);
});

// ---------- Bildirimler (beğeni ve yorum) ----------

/// Bana gelen bildirimler (en yeni 50), gönderen profiliyle birlikte
/// Bildirim türü ayarı açık mı? (Ayarlar > Bildirimler)
bool _notifAllowed(String? kind, AppSettings s) {
  switch (kind) {
    case 'like':
      return s.notifSocialLikes;
    case 'comment':
      return s.notifSocialComments;
    case 'post_shared':
      return s.notifSocialShared;
    default:
      return true;
  }
}

final notificationsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final sb = ref.watch(supabaseProvider);
  // Ayar değişince liste yeniden süzülür
  final settings = ref.watch(appSettingsProvider);
  final me = sb.auth.currentUser?.id;
  if (me == null) return [];
  final rows = await sb
      .from('notifications')
      .select('id, kind, post_id, is_read, created_at, actor:profiles!actor_id(username, avatar_url)')
      .eq('user_id', me)
      .order('created_at', ascending: false)
      .limit(50);
  return List<Map<String, dynamic>>.from(rows)
      .where((n) => _notifAllowed(n['kind']?.toString(), settings))
      .toList();
});

/// Okunmamış bildirim sayısı
final unreadNotificationsProvider = Provider.autoDispose<int>((ref) {
  final list = ref.watch(notificationsProvider).valueOrNull ?? const <Map<String, dynamic>>[];
  return list.where((n) => n['is_read'] != true).length;
});

/// Bildirim tablosundaki yeni kayıtlarda (yalnızca bana ait) listeyi yeniler
final notificationsRealtimeProvider = Provider<void>((ref) {
  final sb = ref.watch(supabaseProvider);
  final me = sb.auth.currentUser?.id;
  if (me == null) return;
  final channel = sb
      .channel('notifications-$me')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'notifications',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: me,
        ),
        callback: (_) => ref.invalidate(notificationsProvider),
      )
      .subscribe();
  ref.onDispose(() => sb.removeChannel(channel));
});

// ---------- Gönderi araması (sunucu tarafı, tüm gönderilerde) ----------

const String _kPostSelect =
    'id, author_id, caption, audio_title, audio_path, visibility, created_at, edited_at, '
    'profiles!author_id(id, username, avatar_url), post_media(path, kind, position), '
    'post_likes(user_id), post_comments(id)';

/// Gönderi araması: açıklama, ses adı ve kullanıcı adında. RLS sayesinde yalnızca görebildiklerin gelir.
final postSearchProvider =
    FutureProvider.autoDispose.family<List<Map<String, dynamic>>, String>((ref, query) async {
  final sb = ref.watch(supabaseProvider);
  // Filtre sözdizimini bozan karakterleri temizle
  final q = query.replaceAll(RegExp(r'[,()*%]'), ' ').trim();
  if (q.isEmpty) return [];

  final byText = await sb
      .from('posts')
      .select(_kPostSelect)
      .or('caption.ilike.*$q*,audio_title.ilike.*$q*')
      .order('created_at', ascending: false)
      .limit(30);

  final byUser = await sb
      .from('posts')
      .select(_kPostSelect.replaceFirst('profiles!author_id(', 'profiles!author_id!inner('))
      .ilike('profiles.username', '%$q%')
      .order('created_at', ascending: false)
      .limit(30);

  // İki sonucu birleştir (aynı gönderi iki kez gelmesin), en yeni önce
  final merged = <String, Map<String, dynamic>>{};
  for (final row in [...List<Map<String, dynamic>>.from(byText), ...List<Map<String, dynamic>>.from(byUser)]) {
    merged[row['id'].toString()] = Map<String, dynamic>.from(row);
  }
  final out = merged.values.toList()
    ..sort((a, b) => (b['created_at'] ?? '').toString().compareTo((a['created_at'] ?? '').toString()));
  return out.take(30).toList();
});

// ---------- Aşama 4: sohbet listesi arama metni ----------

/// Sohbet listesindeki arama metni (ekran değişince de korunur)
final chatSearchQueryProvider = StateProvider<String>((ref) => '');

// ---------- Gönderi kaydetme ----------

/// Kaydettiğim gönderilerin kimlikleri (kart üzerinde işaret için)
final savedPostIdsProvider = FutureProvider.autoDispose<Set<String>>((ref) async {
  final sb = ref.watch(supabaseProvider);
  final me = sb.auth.currentUser?.id;
  if (me == null) return <String>{};
  final rows = await sb.from('post_saves').select('post_id').eq('user_id', me);
  return {for (final r in rows) r['post_id'].toString()};
});

/// Kaydettiğim gönderiler (en yeni kaydedilen önce)
final savedPostsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final sb = ref.watch(supabaseProvider);
  final me = sb.auth.currentUser?.id;
  if (me == null) return [];
  final rows = await sb
      .from('post_saves')
      .select('posts!post_id!inner($_kPostSelect)')
      .eq('user_id', me)
      .order('created_at', ascending: false)
      .limit(50);
  return [
    for (final r in rows)
      if (r['posts'] is Map) Map<String, dynamic>.from(r['posts'] as Map),
  ];
});