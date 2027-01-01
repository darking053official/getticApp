// ============================================================
// lib/pages/stories_tab.dart
// (.txt olarak verildi. Projeye eklerken adını stories_tab.dart yapın.)
// Durum sekmesi: arkadaş hikayeleri, kendi hikayen, foto/video, müzik ve not.
// Sınırlar: dosya en fazla 15 MB, video ve müzik en fazla 3 dk, paylaşımda en fazla 10 öğe,
// not en fazla 60 karakter.
// Gerekli paketler (pubspec.yaml): video_player, audioplayers, file_picker
// ============================================================

import '../widgets/app_loader.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import '../widgets/desktop_title_bar.dart';
import 'image_edit_page.dart';
import 'video_trim_page.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import '../services/media_picker.dart';
import '../services/supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../core/theme.dart';
import '../services/friend_service.dart';
import '../core/data_providers.dart';
import '../widgets/social_feed.dart';
import '../core/design_tokens.dart';

const List<int> kStoryColors = [
  0xFF52525B, 0xFF2563EB, 0xFF0D9488, 0xFFDB2777, 0xFFEA580C, 0xFF16A34A, 0xFF1F2937,
];
/// Veritabanı int4 olduğu için renk 32-bit işaretli değer olarak saklanır
int storyColorToDb(int argb) => argb >= 0x80000000 ? argb - 0x100000000 : argb;

/// Veritabanından okunan değeri ARGB rengine çevirir
int storyColorFromDb(int v) => v & 0xFFFFFFFF;

const int kMaxStoryBytes = 15 * 1024 * 1024; // 15 MB
const int kMaxMediaMs = 180000; // video ve müzik: 3 dakika
const int kMaxStoryItems = 10; // bir paylaşımda en fazla öğe
const int kMaxNoteChars = 60;

class _Draft {
  final File file;
  final bool isVideo;
  final int? durationMs;
  int? trimStart; // ms, yalnızca video için
  int? trimEnd; // ms, yalnızca video için
  _Draft({required this.file, required this.isVideo, this.durationMs});
}

/// Hikaye kırpma aralıkları: hikaye kimliği -> [başlangıç ms, bitiş ms]
final Map<String, List<int>> _trimCache = {};

String _mmss(int ms) {
  final s = ms ~/ 1000;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

String _timeAgoOf(dynamic iso) {
  final t = DateTime.tryParse('$iso')?.toLocal();
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'şimdi';
  if (d.inHours < 1) return '${d.inMinutes} dk önce';
  return '${d.inHours} sa önce';
}

class StoriesTab extends ConsumerStatefulWidget {
  const StoriesTab({super.key});

  @override
  ConsumerState<StoriesTab> createState() => _StoriesTabState();
}

class _StoriesTabState extends ConsumerState<StoriesTab> {
  final _sb = Supabase.instance.client;
  List<Map<String, dynamic>> _feed = [];
  List<Map<String, dynamic>> _mine = [];
  bool _loading = true;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    // Hikaye tablosu canlı dinlenir (data_providers.dart)
    ref.read(storiesRealtimeProvider);
    _load();
  }

  Future<void> _loadTrims() async {
    try {
      final rows = await _sb.rpc('story_trims') as List;
      _trimCache
        ..clear()
        ..addAll({
          for (final r in rows)
            (r as Map)['story_id'].toString(): [r['start_ms'] as int, r['end_ms'] as int],
        });
    } catch (_) {}
  }

  String? _myAvatar; // kendi profil fotoğrafı

  Future<void> _loadMyAvatar() async {
    final me = _sb.auth.currentUser?.id;
    if (me == null) return;
    try {
      final row = await _sb.from('profiles').select('avatar_url').eq('id', me).maybeSingle();
      if (mounted && row != null) setState(() => _myAvatar = row['avatar_url'] as String?);
    } catch (_) {}
  }

  Future<void> _load() async {
    if (!_loaded) setState(() => _loading = true);
    unawaited(_loadTrims());
    unawaited(_loadMyAvatar());
    try {
      final feed = await ref.refresh(feedStoriesProvider.future);
      final mine = await ref.refresh(myStoriesProvider.future);
      if (!mounted) return;
      setState(() {
        _feed = feed;
        _mine = mine;
        _loading = false;
        _loaded = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _snack('Hikayeler yüklenemedi: $e', error: true);
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    final c = context.appColors;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? c.danger : c.primary,
    ));
  }

  Map<String, List<Map<String, dynamic>>> get _grouped {
    final map = <String, List<Map<String, dynamic>>>{};
    for (final s in _feed) {
      map.putIfAbsent(s['owner_id'].toString(), () => []).add(s);
    }
    return map;
  }

  bool _hasUnseen(List<Map<String, dynamic>> items) => items.any((s) => s['viewed'] != true);

  Future<void> _openComposer() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const StoryComposerPage()),
    );
    if (created == true) _load();
  }

  void _openOwner(List<Map<String, dynamic>> items) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => StoryViewerPage(items: items, isMine: false)),
    ).then((_) => _load());
  }

  void _openMine() {
    if (_mine.isEmpty) {
      _openComposer();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StoryViewerPage(
          items: _mine
              .map((m) => {
                    'story_id': m['story_id'],
                    'kind': m['kind'],
                    'body': m['body'],
                    'bg_color': m['bg_color'],
                    'media_path': m['media_path'],
                    'duration_ms': m['duration_ms'],
                    'audio_path': m['audio_path'],
                    'music_id': m['music_id'],
                    'music_title': m['music_title'],
                    'music_artist': m['music_artist'],
                    'music_start_ms': m['music_start_ms'],
                    'note': m['note'],
                    'created_at': m['created_at'],
                    'viewed': true,
                    'views': m['views'],
                  })
              .toList(),
          isMine: true,
        ),
      ),
    ).then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final groups = _grouped.values.toList();
    groups.sort((x, y) => (_hasUnseen(x) ? 0 : 1).compareTo(_hasUnseen(y) ? 0 : 1));

    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: _loading
            ? Center(child: AppLoader())
            : RefreshIndicator(
                color: c.primary,
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  children: [
                    Text('Sosyal', style: TextStyle(color: c.textPrimary, fontSize: 26, fontWeight: FontWeight.w800)),
                    const SizedBox(height: AppSpace.s4),
                    Text('Arkadaşlarınız ve seçtiğiniz kişiler 24 saat görür.',
                        style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13)),
                    const SizedBox(height: AppSpace.s18),
                    // Instagram tarzı: hikaye halkaları üstte, gönderi akışı altta
                    const SizedBox(height: AppSpace.s6),
                    SizedBox(
                      height: 96,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _ring(
                            c,
                            label: 'Senin hikayen',
                            avatar: _myAvatar,
                            seen: true,
                            hasStory: _mine.isNotEmpty,
                            onTap: _openMine,
                            addBadge: true,
                            onAddTap: _openComposer,
                          ),
                          ...groups.map((items) {
                            final first = items.first;
                            return _ring(
                              c,
                              label: (first['username'] ?? '').toString(),
                              avatar: first['avatar_url'] as String?,
                              seen: !_hasUnseen(items),
                              hasStory: true,
                              onTap: () => _openOwner(items),
                            );
                          }),
                        ],
                      ),
                    ),
                    if (groups.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, bottom: 4),
                        child: Text('Arkadaşlarınız hikaye paylaştığında burada görünür.',
                            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                      ),
                    Divider(color: c.border.withOpacity(0.6), height: 24),
                    const SocialFeedSection(),
                    const SizedBox(height: 22),
                  ],
                ),
              ),
          ),
        ),
      ),
    );
  }

  Widget _avatar(AppColors c, String? url, String? name, bool unseen) {
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: unseen ? LinearGradient(colors: [c.primary, c.primary.withOpacity(0.4)]) : null,
        border: unseen ? null : Border.all(color: c.border, width: 2),
      ),
      child: CircleAvatar(
        radius: 22,
        backgroundColor: c.primary,
        backgroundImage: url != null ? CachedNetworkImageProvider(url) : null,
        child: url == null
            ? Text((name ?? '?').isNotEmpty ? (name ?? '?')[0].toUpperCase() : '?',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))
            : null,
      ),
    );
  }

  Widget _ring(AppColors c,
      {required String label,
      required String? avatar,
      required bool seen,
      required bool hasStory,
      required VoidCallback onTap,
      bool addBadge = false,
      VoidCallback? onAddTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 74,
        margin: const EdgeInsets.only(right: AppSpace.s12),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                _avatar(c, avatar, label, hasStory && !seen),
                if (addBadge)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onAddTap ?? onTap,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: c.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.background, width: 2),
                        ),
                        child: const Icon(AppIcons.plus, size: 14, color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.s6),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// HİKAYE OLUŞTURMA: foto/video, müzik, not
// ============================================================
/// Masaüstü klavye kısayolları (hikaye oluşturma)
class _PostIntent extends Intent {
  const _PostIntent();
}

class _BackIntent extends Intent {
  const _BackIntent();
}

class _PickIntent extends Intent {
  const _PickIntent();
}

class StoryComposerPage extends StatefulWidget {
  const StoryComposerPage({super.key});

  @override
  State<StoryComposerPage> createState() => _StoryComposerPageState();
}

class _StoryComposerPageState extends State<StoryComposerPage> {
  final _sb = Supabase.instance.client;
  final _text = TextEditingController();
  final _note = TextEditingController();
  int _colorIndex = 0;
  final List<_Draft> _drafts = [];
  MusicSelection? _track;
  bool _custom = false;
  final Set<String> _allowed = {};
  List<Map<String, dynamic>> _friends = [];
  bool _posting = false;
  String? _progressLabel;

  @override
  void dispose() {
    _text.dispose();
    _note.dispose();
    super.dispose();
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    final c = context.appColors;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? c.danger : c.primary,
    ));
  }

  Future<int?> _probeVideo(File file) async {
    final c = VideoPlayerController.file(file);
    try {
      await c.initialize();
      return c.value.duration.inMilliseconds;
    } catch (_) {
      return null;
    } finally {
      await c.dispose();
    }
  }

  Future<int?> _probeAudio(String path) async {
    final p = AudioPlayer();
    try {
      await p.setSourceDeviceFile(path);
      final d = await p.getDuration();
      return d?.inMilliseconds;
    } catch (_) {
      return null;
    } finally {
      await p.dispose();
    }
  }

  /// Fotoğraf taslağını düzenleme sayfasında açar, sonucu taslağın yerine koyar
  Future<void> _editDraft(int i) async {
    final d = _drafts[i];
    if (d.isVideo) {
      if (Platform.isLinux) {
        _snack('Video kırpma bu cihazda desteklenmiyor', error: true);
        return;
      }
      final total = d.durationMs ?? 0;
      if (total <= 0) return;
      final res = await Navigator.push<List<int>>(
        context,
        MaterialPageRoute(
          builder: (_) => VideoTrimPage(
            file: d.file,
            durationMs: total,
            initialStartMs: d.trimStart ?? 0,
            initialEndMs: d.trimEnd ?? total,
          ),
        ),
      );
      if (res != null && mounted) {
        setState(() {
          d.trimStart = res[0];
          d.trimEnd = res[1];
        });
      }
      return;
    }
    final res = await Navigator.push<File>(
      context,
      MaterialPageRoute(builder: (_) => ImageEditPage(source: d.file)),
    );
    if (res != null && mounted) {
      setState(() => _drafts[i] = _Draft(file: res, isVideo: false));
    }
  }

  Future<void> _pickImages() async {
    final room = kMaxStoryItems - _drafts.length;
    if (room <= 0) {
      _snack('En fazla $kMaxStoryItems öğe ekleyebilirsiniz', error: true);
      return;
    }
    final picked = await MediaPicker.pickMultiImage(maxWidth: 1080, imageQuality: 85);
    if (picked.isEmpty) return;
    var skipped = 0;
    for (final p in picked.take(room)) {
      final file = File(p.path);
      if (await file.length() > kMaxStoryBytes) {
        skipped++;
        continue;
      }
      _drafts.add(_Draft(file: file, isVideo: false));
    }
    if (picked.length > room) _snack('Yalnızca $room öğe eklendi (en fazla $kMaxStoryItems)');
    if (skipped > 0) _snack('$skipped dosya 15 MB sınırını aşıyor, eklenmedi', error: true);
    if (mounted) setState(() {});
  }

  Future<void> _pickVideo() async {
    if (_drafts.length >= kMaxStoryItems) {
      _snack('En fazla $kMaxStoryItems öğe ekleyebilirsiniz', error: true);
      return;
    }
    final p = await MediaPicker.pickVideo(source: ImageSource.gallery, maxDuration: const Duration(minutes: 3));
    if (p == null) return;
    final file = File(p.path);
    if (await file.length() > kMaxStoryBytes) {
      _snack('Video 15 MB sınırını aşıyor', error: true);
      return;
    }
    final ms = await _probeVideo(file);
    if (ms == null) {
      _snack('Video okunamadı', error: true);
      return;
    }
    if (ms > kMaxMediaMs) {
      _snack('Video en fazla 3 dakika olabilir', error: true);
      return;
    }
    setState(() => _drafts.add(_Draft(file: file, isVideo: true, durationMs: ms)));
  }

  /// Cihazdan seçilen müziği hikaye deposuna yükler; kimlik "local:<yol>" olur
  Future<MusicSelection?> _resolveTrack(String uid) async {
    final t = _track;
    if (t == null || !t.id.startsWith('pending:')) return t;
    final src = File(t.id.substring('pending:'.length));
    final dot = src.path.lastIndexOf('.');
    final ext = dot >= 0 ? src.path.substring(dot + 1).toLowerCase() : 'm4a';
    final path = '$uid/music_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _sb.storage.from('stories').upload(
          path,
          src,
          fileOptions: FileOptions(contentType: _audioMime(src.path)),
        );
    return MusicSelection(
      id: 'local:$path',
      title: t.title,
      artist: t.artist,
      license: t.license,
      durationMs: t.durationMs,
      startMs: t.startMs,
      clipMs: t.clipMs,
    );
  }

  Future<void> _pickMusic() async {
    final sel = await pickMusicTrack(context);
    if (sel != null && mounted) setState(() => _track = sel);
  }

  String _audioMime(String path) {
    final p = path.toLowerCase();
    if (p.endsWith('.mp3')) return 'audio/mpeg';
    if (p.endsWith('.wav')) return 'audio/wav';
    if (p.endsWith('.aac')) return 'audio/aac';
    return 'audio/mp4'; // m4a ve diğerleri
  }

  String _audioExt(String path) {
    final p = path.toLowerCase();
    if (p.endsWith('.mp3')) return 'mp3';
    if (p.endsWith('.wav')) return 'wav';
    if (p.endsWith('.aac')) return 'aac';
    return 'm4a';
  }

  Future<void> _loadFriends() async {
    if (_friends.isNotEmpty) return;
    try {
      final f = await FriendService.instance.friends();
      if (mounted) setState(() => _friends = f);
    } catch (_) {}
  }

  Future<void> _pickAudience() async {
    await _loadFriends();
    if (!mounted) return;
    final c = context.appColors;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: AppSpace.s12),
                Text('Seçtiğim kişiler (${_allowed.length})',
                    style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700, fontSize: AppFont.f16)),
                const SizedBox(height: AppSpace.s8),
                Flexible(
                  child: _friends.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(AppSpace.s24),
                          child: Text('Henüz arkadaşınız yok.', style: TextStyle(color: c.textSecondary)),
                        )
                      : ListView(
                          shrinkWrap: true,
                          children: _friends.map((f) {
                            final id = f['id'].toString();
                            return CheckboxListTile(
                              activeColor: c.primary,
                              value: _allowed.contains(id),
                              title: Text((f['username'] ?? '').toString(), style: TextStyle(color: c.textPrimary)),
                              onChanged: (v) {
                                setS(() {});
                                setState(() => v == true ? _allowed.add(id) : _allowed.remove(id));
                              },
                            );
                          }).toList(),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpace.s16),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<String?> _create({
    required String kind,
    required String? body,
    required int? bg,
    required String? path,
    required int? durationMs,
    required String audience,
    required List<String>? allowed,
    required String? audioPath,
    required String? note,
    Map<String, dynamic>? music,
  }) async {
    final r = await _sb.rpc('create_story', params: {
      'p_kind': kind,
      'p_body': body,
      'p_bg': bg,
      'p_media': path,
      'p_audience': audience,
      'p_allowed': allowed,
      'p_duration_ms': durationMs,
      'p_audio': audioPath,
      'p_note': note,
      'p_music': music,
    });
    return r?.toString();
  }

  Future<void> _post() async {
    final body = _text.text.trim();
    final note = _note.text.trim();
    if (_drafts.isEmpty && body.isEmpty) {
      _snack('Bir metin yazın ya da fotoğraf/video seçin', error: true);
      return;
    }
    if (_custom && _allowed.isEmpty) {
      _snack('Paylaşacağınız kişileri seçin', error: true);
      return;
    }
    setState(() => _posting = true);
    final uid = _sb.auth.currentUser!.id;
    final audience = _custom ? 'custom' : 'friends';
    final allowed = _custom ? _allowed.toList() : null;
    final noteOrNull = note.isEmpty ? null : note;
    try {
      // Müzik bir kez yüklenir, paylaşılan tüm hikayeler aynı dosyayı kullanır
      final track = await _resolveTrack(uid);
      const String? audioPath = null; // müzik katalogdan (track_id) bağlanır

      if (_drafts.isEmpty) {
        await _create(
          kind: 'text', body: body, bg: storyColorToDb(kStoryColors[_colorIndex]), path: null, durationMs: null,
          audience: audience, allowed: allowed, audioPath: audioPath, note: noteOrNull,
          music: track?.toJson(),
        );
      } else {
        for (var i = 0; i < _drafts.length; i++) {
          final d = _drafts[i];
          if (mounted) setState(() => _progressLabel = '${i + 1}/${_drafts.length} yükleniyor');
          final isMov = d.file.path.toLowerCase().endsWith('.mov');
          final ext = d.isVideo ? (isMov ? 'mov' : 'mp4') : 'jpg';
          final mime = d.isVideo ? (isMov ? 'video/quicktime' : 'video/mp4') : 'image/jpeg';
          final path = '$uid/${DateTime.now().millisecondsSinceEpoch}_$i.$ext';
          await _sb.storage.from('stories').upload(path, d.file, fileOptions: FileOptions(contentType: mime));
          final sid = await _create(
            kind: d.isVideo ? 'video' : 'image',
            body: body.isEmpty ? null : body,
            bg: null,
            path: path,
            durationMs: d.durationMs,
            audience: audience,
            allowed: allowed,
            audioPath: audioPath,
            note: noteOrNull,
            music: track?.toJson(),
          );
          if (d.isVideo && d.trimEnd != null && sid != null) {
            await _sb.rpc('set_story_trim', params: {
              'p_story': sid.toString(),
              'p_start': d.trimStart ?? 0,
              'p_end': d.trimEnd,
            });
          }
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      _snack('Paylaşılamadı: $e', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _posting = false;
          _progressLabel = null;
        });
      }
    }
  }

  Widget _thumb(AppColors c, int i) {
    final d = _drafts[i];
    return Stack(
      children: [
        Container(
          width: 96,
          height: 150,
          margin: const EdgeInsets.only(right: AppSpace.s10),
          decoration: BoxDecoration(
            color: c.surfaceVariant,
            borderRadius: BorderRadius.circular(16),
            image: d.isVideo ? null : DecorationImage(image: FileImage(d.file), fit: BoxFit.cover),
          ),
          child: d.isVideo
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(AppIcons.circlePlay, color: c.primary, size: 38),
                      const SizedBox(height: AppSpace.s4),
                      Text(_mmss(d.durationMs ?? 0), style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                    ],
                  ),
                )
              : null,
        ),
        Positioned(
          top: AppSpace.s4,
          right: 44,
            child: GestureDetector(
              onTap: _posting ? null : () => _editDraft(i),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                child: const Icon(AppIcons.pencil, size: 14, color: Colors.white),
              ),
            ),
          ),
        Positioned(
          top: AppSpace.s4,
          right: AppSpace.s14,
          child: GestureDetector(
            onTap: _posting ? null : () => setState(() => _drafts.removeAt(i)),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
              child: const Icon(AppIcons.x, size: 14, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Masaüstünde: Ctrl+Enter paylaşır, Esc geri döner, Ctrl+O fotoğraf seçer
    return Shortcuts(
      shortcuts: isDesktopShell
          ? const {
              SingleActivator(LogicalKeyboardKey.enter, control: true): _PostIntent(),
              SingleActivator(LogicalKeyboardKey.escape): _BackIntent(),
              SingleActivator(LogicalKeyboardKey.keyO, control: true): _PickIntent(),
            }
          : const {},
      child: Actions(
        actions: {
          _PostIntent: CallbackAction<_PostIntent>(onInvoke: (_) {
            if (!_posting) _post();
            return null;
          }),
          _BackIntent: CallbackAction<_BackIntent>(onInvoke: (_) {
            Navigator.maybePop(context);
            return null;
          }),
          _PickIntent: CallbackAction<_PickIntent>(onInvoke: (_) {
            if (!_posting) _pickImages();
            return null;
          }),
        },
        child: _buildComposer(context),
      ),
    );
  }

  Widget _buildComposer(BuildContext context) {
    final c = context.appColors;
    final hasMedia = _drafts.isNotEmpty;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(hasMedia ? 'Yeni hikaye (${_drafts.length})' : 'Yeni hikaye'),
        backgroundColor: c.background,
        elevation: 0,
        actions: [
          TextButton(
            onPressed: _posting ? null : _post,
            child: _posting
                ? Text(_progressLabel ?? '', style: TextStyle(color: c.primary, fontSize: AppFont.f13))
                : Text('Paylaş', style: TextStyle(color: c.primary, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: isDesktopShell ? 960 : 560),
          child: LayoutBuilder(
            builder: (ctx, box) {
              final wide = isDesktopShell && box.maxWidth >= 640;
              final preview = <Widget>[
          if (!hasMedia)
            Center(
              child: SizedBox(
                width: isDesktopShell ? 300 : double.infinity,
                child: AspectRatio(
              aspectRatio: 9 / 14,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  color: Color(kStoryColors[_colorIndex]),
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(AppSpace.s20),
                child: TextField(
                  controller: _text,
                  maxLines: null,
                  textAlign: TextAlign.center,
                  maxLength: 280,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(color: Colors.white, fontSize: AppFont.f24, fontWeight: FontWeight.w700),
                  decoration: const InputDecoration(
                    hintText: 'Bir şey yaz...',
                    hintStyle: TextStyle(color: Colors.white70),
                    border: InputBorder.none,
                    counterText: '',
                    filled: false,
                  ),
                ),
              ),
                ),
              ),
            )
          else ...[
            SizedBox(
              height: 150,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: List.generate(_drafts.length, (i) => _thumb(c, i)),
              ),
            ),
            const SizedBox(height: AppSpace.s12),
            TextField(
              controller: _text,
              maxLength: 280,
              style: TextStyle(color: c.textPrimary),
              decoration: const InputDecoration(hintText: 'Açıklama (isteğe bağlı)', counterText: ''),
              onChanged: (_) => setState(() {}),
            ),
          ],
              ];
              final rest = <Widget>[
          const SizedBox(height: AppSpace.s14),
          Row(
            children: [
              if (!hasMedia)
                ...List.generate(kStoryColors.length, (i) => GestureDetector(
                      onTap: () => setState(() => _colorIndex = i),
                      child: Container(
                        width: 30,
                        height: 30,
                        margin: const EdgeInsets.only(right: AppSpace.s10),
                        decoration: BoxDecoration(
                          color: Color(kStoryColors[i]),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: _colorIndex == i ? Colors.white : Colors.transparent, width: 2.5),
                        ),
                      ),
                    )),
              const Spacer(),
              IconButton(
                tooltip: isDesktopShell ? 'Fotoğraf ekle (Ctrl+O)' : 'Fotoğraf ekle',
                onPressed: _posting ? null : _pickImages,
                icon: Icon(AppIcons.image, color: c.primary),
              ),
              IconButton(
                tooltip: 'Video ekle (en fazla 3 dk, 15 MB)',
                onPressed: _posting ? null : _pickVideo,
                icon: Icon(AppIcons.video, color: c.primary),
              ),
              IconButton(
                tooltip: 'Müzik ekle (en fazla 3 dk, 15 MB)',
                onPressed: _posting ? null : _pickMusic,
                icon: Icon(AppIcons.music, color: c.primary),
              ),
            ],
          ),
          if (_track != null)
            Container(
              margin: const EdgeInsets.only(bottom: AppSpace.s10),
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12, vertical: AppSpace.s8),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  Icon(AppIcons.music, color: c.primary, size: 20),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_track!.title,
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700)),
                        Text('${_track!.artist} · ${_mmss(_track!.startMs)}’den çalar',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Parçayı kaldır',
                    onPressed: _posting ? null : () => setState(() => _track = null),
                    icon: Icon(AppIcons.x, color: c.textSecondary, size: 18),
                  ),
                ],
              ),
            ),
          TextField(
            controller: _note,
            maxLength: kMaxNoteChars,
            style: TextStyle(color: c.textPrimary),
            decoration: InputDecoration(
              hintText: 'Not ekle (en fazla $kMaxNoteChars karakter)',
              counterText: '',
              prefixIcon: Icon(AppIcons.stickyNote, color: c.textSecondary),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpace.s14),
          Text('KİMLER GÖRSÜN',
              style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700)),
          const SizedBox(height: AppSpace.s8),
          RadioListTile<bool>(
            contentPadding: EdgeInsets.zero,
            activeColor: c.primary,
            value: false,
            groupValue: _custom,
            title: Text('Arkadaşlarım', style: TextStyle(color: c.textPrimary)),
            subtitle: Text('Tüm arkadaşlarınız görür', style: TextStyle(color: c.textSecondary)),
            onChanged: (v) => setState(() => _custom = v!),
          ),
          RadioListTile<bool>(
            contentPadding: EdgeInsets.zero,
            activeColor: c.primary,
            value: true,
            groupValue: _custom,
            title: Text('Seçtiğim kişiler', style: TextStyle(color: c.textPrimary)),
            subtitle: Text(
              _custom ? '${_allowed.length} kişi seçildi' : 'Yalnızca seçtiğiniz kişiler görür',
              style: TextStyle(color: c.textSecondary),
            ),
            onChanged: (v) {
              setState(() => _custom = v!);
              _pickAudience();
            },
          ),
          if (_custom)
            TextButton.icon(
              onPressed: _pickAudience,
              icon: Icon(AppIcons.pencil, color: c.primary),
              label: Text('Kişileri düzenle', style: TextStyle(color: c.primary)),
            ),
          const SizedBox(height: AppSpace.s10),
          Text(
            'Hikayeler 24 saat sonra kaybolur. Foto, video ve müzik en fazla 15 MB, '
            'video ve müzik en fazla 3 dk. Paylaşımda en fazla $kMaxStoryItems öğe.',
            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12, height: 1.4),
          ),
              ];
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 340,
                      child: ListView(
                        padding: const EdgeInsets.all(AppSpace.s16),
                        children: preview,
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(AppSpace.s16),
                        children: rest,
                      ),
                    ),
                  ],
                );
              }
              return ListView(
                padding: const EdgeInsets.all(AppSpace.s16),
                children: [...preview, ...rest],
              );
            },
          ),
          ),
        ),
    );
  }
}

// ============================================================
// HİKAYE GÖRÜNTÜLEYİCİ: foto, video, müzik, not
// ============================================================
class StoryViewerPage extends StatefulWidget {
  final List<Map<String, dynamic>> items;
  final bool isMine;
  const StoryViewerPage({super.key, required this.items, required this.isMine});

  @override
  State<StoryViewerPage> createState() => _StoryViewerPageState();
}

class _StoryViewerPageState extends State<StoryViewerPage> with SingleTickerProviderStateMixin {
  final _sb = Supabase.instance.client;
  late final AnimationController _progress =
      AnimationController(vsync: this, duration: const Duration(seconds: 5));
  int _index = 0;
  String? _signedUrl;
  VideoPlayerController? _video;
  bool _videoReady = false;
  bool _videoFailed = false;
  AudioPlayer? _bgm;
  Timer? _clipTimer;
  int _token = 0;

  static final Map<String, String> _urlCache = {};

  Map<String, dynamic> get _cur => widget.items[_index];
  bool get _isVideo => _cur['kind'] == 'video';

  @override
  void initState() {
    super.initState();
    _progress.addStatusListener((s) {
      if (s == AnimationStatus.completed) _next();
    });
    _show();
  }

  @override
  void dispose() {
    _progress.dispose();
    _video?.dispose();
    _clipTimer?.cancel();
    _bgm?.dispose();
    _replyCtl.dispose();
    super.dispose();
  }

  // ---- Hikaye yanıtı ve tepki: sahibine birebir sohbette mesaj olarak gider ----
  final TextEditingController _replyCtl = TextEditingController();
  bool _sendingReply = false;

  Future<void> _sendReply(String text) async {
    final owner = _cur['owner_id']?.toString();
    final body = text.trim();
    if (owner == null || body.isEmpty || _sendingReply) return;
    setState(() => _sendingReply = true);
    try {
      final svc = SupabaseService();
      final convId = await svc.findDirectConversation(owner) ?? await svc.createConversation(owner);
      await svc.sendMessage(convId, 'Hikayene yanıt: $body');
      _replyCtl.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Yanıt gönderildi')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gönderilemedi: $e')));
      }
    } finally {
      if (mounted) setState(() => _sendingReply = false);
    }
  }

  Widget _replyBar(AppColors c) {
    const emojis = ['❤️', '😂', '😮', '😢', '👏', '🔥'];
    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.s12, 0, AppSpace.s12, AppSpace.s12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final e in emojis)
                  GestureDetector(
                    onTap: _sendingReply ? null : () => _sendReply(e),
                    child: Text(e, style: const TextStyle(fontSize: 24)),
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _replyCtl,
                    maxLength: 300,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Yanıt ver…',
                      hintStyle: const TextStyle(color: Colors.white60),
                      counterText: '',
                      isDense: true,
                      filled: true,
                      fillColor: Colors.black54,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: Colors.white24),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.s8),
                IconButton(
                  onPressed: _sendingReply ? null : () => _sendReply(_replyCtl.text),
                  icon: Icon(AppIcons.send, color: Colors.white),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _signedFor(String path) async {
    final hit = _urlCache[path];
    if (hit != null) return hit;
    try {
      final url = await _sb.storage.from('stories').createSignedUrl(path, 3600);
      _urlCache[path] = url;
      return url;
    } catch (_) {
      return null;
    }
  }

  void _preloadNext() {
    if (_index + 1 >= widget.items.length) return;
    final n = widget.items[_index + 1];
    for (final key in ['media_path']) {
      final p = n[key];
      if (p != null) _signedFor(p as String);
    }
  }

  Future<void> _stopMusic() async {
    _clipTimer?.cancel();
    final p = _bgm;
    _bgm = null;
    await p?.stop();
    await p?.dispose();
  }

  Future<void> _disposeVideo() async {
    final v = _video;
    _video = null;
    _videoReady = false;
    _videoFailed = false;
    await v?.dispose();
  }

  Future<void> _playTrack(Map<String, dynamic> cur, int token) async {
    if (isDesktopShell) return; // masaüstünde hikaye müziği çalınmaz
    final id = cur['music_id'] as String?;
    if (id == null) return;
    final p = AudioPlayer();
    try {
      final url = await musicStreamUrl(id);
      if (url == null) {
        await p.dispose();
        return;
      }
      await p.setSourceUrl(url);
      final start = (cur['music_start_ms'] as num?)?.toInt() ?? 0;
      if (start > 0) await p.seek(Duration(milliseconds: start));
      if (!mounted || token != _token) {
        await p.dispose();
        return;
      }
      _bgm = p;
      await p.resume();
      final clip = (cur['music_clip_ms'] as num?)?.toInt() ?? kStoryClipMs;
      _clipTimer?.cancel();
      _clipTimer = Timer(Duration(milliseconds: clip), () => _stopMusic());
    } catch (_) {
      await p.dispose();
    }
  }

  Future<void> _show() async {
    final token = ++_token;
    _progress.stop();
    _progress.reset();
    await _stopMusic();
    await _disposeVideo();
    if (!mounted) return;
    setState(() => _signedUrl = null);

    final cur = _cur;
    if (!widget.isMine) {
      try {
        await _sb.rpc('mark_story_viewed', params: {'p_story': cur['story_id']});
      } catch (_) {}
    }
    if (!mounted || token != _token) return;

    final audioPath = cur['audio_path'] as String?;
    final path = cur['media_path'] as String?;

    if (cur['kind'] == 'video' && path != null) {
      final url = await _signedFor(path);
      if (!mounted || token != _token) return;
      if (url == null) {
        setState(() => _videoFailed = true);
        _progress.duration = const Duration(seconds: 5);
        _progress.forward();
        return;
      }
      final v = VideoPlayerController.networkUrl(Uri.parse(url));
      try {
        await v.initialize().timeout(const Duration(seconds: 12));
      } catch (_) {
        await v.dispose();
        if (!mounted || token != _token) return;
        setState(() => _videoFailed = true);
        _progress.duration = const Duration(seconds: 5);
        _progress.forward();
        return;
      }
      if (!mounted || token != _token) {
        await v.dispose();
        return;
      }
      _video = v;
      // Müzik varsa videonun kendi sesi kapatılır
      if (audioPath != null || cur['music_id'] != null) await v.setVolume(0);
      final len = v.value.duration.inMilliseconds;
      _progress.duration = Duration(milliseconds: len > 0 ? len : 5000);
      // Kırpılmış video: yalnızca seçilen aralık oynar
      final tr = _trimCache[cur['story_id']?.toString() ?? ''];
      if (tr != null) {
        await v.seekTo(Duration(milliseconds: tr[0]));
        _progress.duration = Duration(milliseconds: tr[1] - tr[0]);
        v.addListener(() {
          if (v.value.position.inMilliseconds >= tr[1] - 50) {
            v.seekTo(Duration(milliseconds: tr[0]));
          }
        });
      }
      setState(() => _videoReady = true);
      await v.play();
      _progress.forward();
    } else {
      if (path != null) {
        final url = await _signedFor(path);
        if (!mounted || token != _token) return;
        setState(() => _signedUrl = url);
      }
      _progress.duration = const Duration(seconds: 5);
      _progress.forward();
    }

    if (cur['music_id'] != null) await _playTrack(cur, token);
    _preloadNext();
  }

  void _next() {
    if (_index < widget.items.length - 1) {
      setState(() => _index++);
      _show();
    } else {
      Navigator.pop(context);
    }
  }

  void _prev() {
    if (_index > 0) {
      setState(() => _index--);
      _show();
    } else {
      _progress.reset();
      _progress.forward();
      _video?.seekTo(Duration.zero);
    }
  }

  void _pause() {
    _progress.stop();
    _video?.pause();
    _bgm?.pause();
  }

  void _resume() {
    _progress.forward();
    _video?.play();
    _bgm?.resume();
  }

  Future<void> _showViewers() async {
    _pause();
    final c = context.appColors;
    try {
      final rows = await _sb.rpc('story_viewers', params: {'p_story': _cur['story_id']}) as List;
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: c.surface,
        builder: (_) => SafeArea(
          child: rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(AppSpace.s24),
                  child: Text('Henüz gören yok', style: TextStyle(color: c.textSecondary)),
                )
              : ListView(
                  shrinkWrap: true,
                  children: rows.map((r) {
                    final m = Map<String, dynamic>.from(r as Map);
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: c.primary,
                        child: Text((m['username'] ?? '?').toString()[0].toUpperCase(),
                            style: const TextStyle(color: Colors.white)),
                      ),
                      title: Text((m['username'] ?? '').toString(), style: TextStyle(color: c.textPrimary)),
                    );
                  }).toList(),
                ),
        ),
      );
    } finally {
      if (mounted) _resume();
    }
  }

  Future<void> _delete() async {
    _pause();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hikaye silinsin mi?'),
        content: const Text('Bu hikaye herkes için kaldırılır.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true) {
      _resume();
      return;
    }
    try {
      await _sb.rpc('delete_story', params: {'p_story': _cur['story_id']});
      if (mounted) Navigator.pop(context);
    } catch (e) {
      _resume();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Silinemedi: $e')));
      }
    }
  }

  Widget _media(AppColors c) {
    final cur = _cur;
    if (cur['kind'] == 'text') {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s28),
          child: Text(cur['body']?.toString() ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
        ),
      );
    }
    if (_isVideo) {
      if (_videoFailed) {
        return const Center(child: Icon(AppIcons.circleAlert, color: Colors.white70, size: 48));
      }
      if (!_videoReady || _video == null) {
        return const Center(child: AppLoader());
      }
      return Center(
        child: AspectRatio(aspectRatio: _video!.value.aspectRatio, child: VideoPlayer(_video!)),
      );
    }
    return _signedUrl == null
        ? const Center(child: AppLoader())
        : CachedNetworkImage(imageUrl: _signedUrl!, fit: BoxFit.contain);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final cur = _cur;
    final isText = cur['kind'] == 'text';
    final bg = isText
        ? Color(storyColorFromDb((cur['bg_color'] as num?)?.toInt() ?? kStoryColors[0]))
        : Colors.black;
    final caption = (cur['body'] ?? '').toString();
    final note = (cur['note'] ?? '').toString();
    final hasMusic = cur['music_id'] != null;

    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
      backgroundColor: bg,
      body: LayoutBuilder(
        builder: (context, box) {
          // PC'de (geniş ekran) 9:16 çerçeve, telefonda tam ekran
          final desktopFrame = box.maxWidth > 560;
          final w = desktopFrame ? 420.0 : box.maxWidth;
          final h = desktopFrame ? (box.maxHeight > 780 ? 780.0 : box.maxHeight) : box.maxHeight;
          return Center(
            child: SizedBox(
              width: w,
              height: h,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(desktopFrame ? 18 : 0),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) {
                    d.localPosition.dx < w / 3 ? _prev() : _next();
                  },
                  onLongPressStart: (_) => _pause(),
                  onLongPressEnd: (_) => _resume(),
                  child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(child: _media(c)),
              if (!isText && caption.isNotEmpty)
                Positioned(
                  left: AppSpace.s20,
                  right: AppSpace.s20,
                  bottom: 30,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpace.s12),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(14)),
                    child: Text(caption,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: AppFont.f16)),
                  ),
                ),
              if (note.isNotEmpty)
                Positioned(
                  top: 84,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 260),
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s14, vertical: AppSpace.s8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10)],
                      ),
                      child: Text(note,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.black87, fontSize: AppFont.f14, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
              if (hasMusic)
                Positioned(
                  top: 54,
                  left: AppSpace.s14,
                  right: AppSpace.s14,
                  child: Row(
                    children: [
                      const Icon(AppIcons.music, color: Colors.white, size: 16),
                      const SizedBox(width: AppSpace.s4),
                      Expanded(
                        child: Text(
                          '${cur['music_title'] ?? ''} · ${cur['music_artist'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: AppFont.f12),
                        ),
                      ),
                    ],
                  ),
                ),
              if (!widget.isMine)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(top: false, child: _replyBar(c)),
                ),
              Positioned(
                top: AppSpace.s8,
                left: AppSpace.s10,
                right: AppSpace.s10,
                child: Row(
                  children: List.generate(widget.items.length, (i) {
                    return Expanded(
                      child: Container(
                        height: 3,
                        margin: const EdgeInsets.symmetric(horizontal: AppSpace.s2),
                        decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(3)),
                        child: i < _index
                            ? Container(color: Colors.white)
                            : i == _index
                                ? AnimatedBuilder(
                                    animation: _progress,
                                    builder: (_, __) => FractionallySizedBox(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: _progress.value,
                                      child: Container(color: Colors.white),
                                    ),
                                  )
                                : const SizedBox(),
                      ),
                    );
                  }),
                ),
              ),
              Positioned(
                top: AppSpace.s20,
                left: AppSpace.s14,
                right: AppSpace.s14,
                child: Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.isMine ? 'Senin hikayen' : (cur['username'] ?? '').toString(),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                            ),
                            Text(_timeAgoOf(cur['created_at']),
                                style: const TextStyle(color: Colors.white70, fontSize: AppFont.f12)),
                          ],
                        ),
                      ),
                    ),
                    if (widget.isMine) ...[
                      TextButton.icon(
                        onPressed: _showViewers,
                        icon: const Icon(AppIcons.eye, color: Colors.white),
                        label: Text('${cur['views'] ?? 0}', style: const TextStyle(color: Colors.white)),
                      ),
                      IconButton(onPressed: _delete, icon: Icon(AppIcons.trash2, color: c.danger)),
                    ],
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(AppIcons.x, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
                  ),
                ),
              ),
            );
        },
      ),
    ),
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
      _next();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _prev();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.pop(context);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
}

// ============================================================
// MÜZİK: Audius açık API'si. Yalnızca ticari kullanıma açık CC lisanslı parçalar.
// Parça uygulamaya kopyalanmaz, Audius yayın adresinden akar.
// Sunucu da aynı lisans kuralını zorunlu tutar.
// ============================================================
const String kAudiusApp = 'gettic';
const String kAudiusBase = 'https://api.audius.co/v1';

/// Hikaye müziğinin çalınacağı adres.
/// Katalog parçası: Audius akış adresi. Cihazdan yüklenen dosya: "local:<depo yolu>" (imzalı bağlantı).
Future<String?> musicStreamUrl(String id) async {
  if (id.startsWith('local:')) {
    try {
      return await Supabase.instance.client.storage
          .from('stories')
          .createSignedUrl(id.substring(6), 3600);
    } catch (_) {
      return null;
    }
  }
  return '$kAudiusBase/tracks/$id/stream?app_name=$kAudiusApp';
}
const int kStoryClipMs = 15000; // hikaye müziği en fazla 15 sn çalar

class MusicSelection {
  final String id;
  final String title;
  final String artist;
  final String license;
  final int durationMs;
  final int startMs;
  final int clipMs;
  const MusicSelection({
    required this.id,
    required this.title,
    required this.artist,
    required this.license,
    required this.durationMs,
    required this.startMs,
    required this.clipMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'license': license,
        'duration_ms': durationMs,
        'start_ms': startMs,
        'clip_ms': clipMs,
      };

  String get streamUrl => '$kAudiusBase/tracks/$id/stream?app_name=$kAudiusApp';
}

/// Lisans metnini sadeleştirir: "CC-BY-SA-4.0" -> "cc by sa 4.0"
String normalizeLicense(String license) {
  return license
      .toLowerCase()
      .replaceAll(RegExp(r'[-_]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Yalnızca ticari kullanıma açık CC lisansları: CC BY, CC BY-SA, CC0, kamu malı.
/// NC (ticari olmayan) ve "All Rights Reserved" elenir.
bool isCommercialCc(String license) {
  final l = normalizeLicense(license);
  if (l.isEmpty || l.contains('nc')) return false;
  return l.startsWith('cc by') || l.startsWith('cc0') || l.startsWith('public domain');
}

Future<List<Map<String, dynamic>>> audiusSearch(String q) async {
  final out = <Map<String, dynamic>>[];
  for (var page = 0; page < 4; page++) {
    final batch = await _audiusPage(q, offset: page * 50);
    if (batch.isEmpty) break;
    out.addAll(batch);
    if (out.where((m) => m['_ok'] == true).length >= 15) break;
  }
  return out;
}

Future<List<Map<String, dynamic>>> _audiusPage(String q, {int offset = 0}) async {
  final uri = Uri.parse('$kAudiusBase/tracks/search').replace(queryParameters: {
    'query': q,
    'app_name': kAudiusApp,
    'limit': '50',
    'offset': '$offset',
  });
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.getUrl(uri);
    req.headers.set('User-Agent', 'gettic-app');
    final res = await req.close();
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode != 200) throw Exception('Audius HTTP ${res.statusCode}');
    final data = (jsonDecode(body) as Map)['data'] as List? ?? [];
    return data
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((m) => m['id'] != null)
        .map((m) {
          final lic = (m['license'] ?? '').toString();
          final dur = (m['duration'] as num?)?.toInt() ?? 0;
          m['_lic'] = normalizeLicense(lic);
          m['_ok'] = isCommercialCc(lic) && dur > 0 && dur <= 180;
          return m;
        })
        .toList();
  } finally {
    client.close();
  }
}

Future<MusicSelection?> pickMusicTrack(BuildContext context) {
  return showModalBottomSheet<MusicSelection>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.appColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => const _MusicPickerSheet(),
  );
}

class _MusicPickerSheet extends StatefulWidget {
  const _MusicPickerSheet();

  @override
  State<_MusicPickerSheet> createState() => _MusicPickerSheetState();
}

class _MusicPickerSheetState extends State<_MusicPickerSheet> {
  final _search = TextEditingController(text: 'lofi');
  final AudioPlayer _preview = AudioPlayer();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = [];
  bool _loading = false;
  String? _error;
  String? _playingId;

  @override
  void initState() {
    super.initState();
    _run('lofi');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _preview.dispose();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _run(q.trim().isEmpty ? 'lofi' : q.trim()));
  }

  Future<void> _run(String q) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await audiusSearch(q);
      if (!mounted) return;
      setState(() {
        _results = rows.where((m) => m['_ok'] == true).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Müzik kaynağına ulaşılamadı';
      });
    }
  }

  Future<void> _togglePreview(Map<String, dynamic> t) async {
    // Windows/Linux: ses altyapısı kararsız olabiliyor, önizleme kapalı
    if (isDesktopShell) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Müzik önizlemesi bu cihazda kapalı. Parça yine de seçilebilir.'),
      ));
      return;
    }
    final id = t['id'].toString();
    if (_playingId == id) {
      await _preview.stop();
      setState(() => _playingId = null);
      return;
    }
    try {
      await _preview.stop();
      final url = await musicStreamUrl(id);
      if (url == null) return;
      await _preview.setSourceUrl(url);
      await _preview.resume();
      if (mounted) setState(() => _playingId = id);
    } catch (_) {}
  }

  /// Cihazdan ses dosyası seçer. Yükleme gönderimde yapılır (kimlik "pending:" ile başlar).
  Future<void> _pickDevice() async {
    try {
      await _preview.stop();
    } catch (_) {}
    final res = await FilePicker.platform.pickFiles(type: FileType.audio);
    final f = res?.files.single;
    if (f == null || f.path == null) return;
    if (!mounted) return;
    final title = f.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    Navigator.pop(
      context,
      MusicSelection(
        id: 'pending:${f.path}',
        title: title.isEmpty ? 'Ses' : title,
        artist: 'Cihazdan',
        license: 'kullanıcı dosyası',
        durationMs: 0,
        startMs: 0,
        clipMs: 15000,
      ),
    );
  }

  Future<void> _choose(Map<String, dynamic> t) async {
    try { await _preview.stop(); } catch (_) {}
    // Süre verisi yoksa 30 sn varsay (cast hatası olmasın)
    final durationMs = ((t['duration'] as num?)?.toInt() ?? 30) * 1000;
    // Slider'da max > min zorunlu: 3 sn'lik parçada da çökmesin
    final maxClip = math.max(4.0, (durationMs / 1000).clamp(3.0, 30.0).toDouble());
    var clipSec = (kStoryClipMs / 1000).clamp(3.0, maxClip).toDouble();
    var startSec = 0.0;
    if (!mounted) return;
    final chosen = await showDialog<Map<String, int>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final maxStart = ((durationMs / 1000) - clipSec).clamp(0.0, double.infinity).toDouble();
          if (startSec > maxStart) startSec = maxStart;
          return AlertDialog(
            title: Text((t['title'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text((t['user']?['name'] ?? '').toString()),
                const SizedBox(height: AppSpace.s14),
                Text('Başlangıç: ${_mmss((startSec * 1000).round())}'),
                Slider(
                  value: startSec.clamp(0.0, maxStart > 0 ? maxStart : 1.0),
                  min: 0,
                  max: maxStart > 0 ? maxStart : 1.0,
                  onChanged: maxStart <= 0 ? null : (v) => setS(() => startSec = v),
                ),
                const SizedBox(height: AppSpace.s6),
                Text('Uzunluk: ${clipSec.round()} sn (en fazla 30 sn)'),
                Slider(
                  value: clipSec,
                  min: 3,
                  max: maxClip,
                  divisions: maxClip > 3 ? (maxClip - 3).round() : null,
                  onChanged: (v) => setS(() => clipSec = v),
                ),
                const SizedBox(height: AppSpace.s4),
                Text('Lisans: ${t['_lic']}', style: const TextStyle(fontSize: AppFont.f12)),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
              TextButton(
                onPressed: () => Navigator.pop(ctx, {
                  'start': (startSec * 1000).round(),
                  'clip': (clipSec * 1000).round(),
                }),
                child: const Text('Seç'),
              ),
            ],
          );
        },
      ),
    );
    if (chosen == null || !mounted) return;
    Navigator.pop(
      context,
      MusicSelection(
        id: t['id'].toString(),
        title: (t['title'] ?? '').toString(),
        artist: (t['user']?['name'] ?? '').toString(),
        license: (t['_lic'] ?? '').toString(),
        durationMs: durationMs,
        startMs: chosen['start']!,
        clipMs: chosen['clip']!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            const SizedBox(height: AppSpace.s10),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: AppSpace.s14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
              child: TextField(
                controller: _search,
                onChanged: _onChanged,
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Müzik ara',
                  prefixIcon: Icon(AppIcons.search, color: c.textSecondary),
                ),
              ),
            ),
            const SizedBox(height: AppSpace.s4),
            Text(
              _loading ? '' : '${_results.length} uygun parça bulundu',
              style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12),
            ),
            Expanded(
              child: _loading
                  ? Center(child: AppLoader())
                  : _error != null
                      ? Center(child: Text(_error!, style: TextStyle(color: c.textSecondary)))
                      : _results.isEmpty
                          ? Center(child: Text('Sonuç yok', style: TextStyle(color: c.textSecondary)))
                          : ListView.builder(
                              itemCount: _results.length,
                              itemBuilder: (_, i) {
                                final t = _results[i];
                                final playing = _playingId == t['id'].toString();
                                final secs = ((t['duration'] as num?)?.toInt() ?? 0) * 1000;
                                final ok = t['_ok'] == true;
                                return ListTile(
                                  leading: IconButton(
                                    icon: Icon(playing ? AppIcons.circleStop : AppIcons.circlePlay,
                                        color: c.primary, size: 32),
                                    onPressed: () => _togglePreview(t),
                                  ),
                                  title: Text((t['title'] ?? '').toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: ok ? c.textPrimary : c.textSecondary,
                                          fontWeight: FontWeight.w600)),
                                  subtitle: Text(
                                    '${t['user']?['name'] ?? ''} · ${_mmss(secs)}\n'
                                    '${ok ? t['_lic'] : 'Kullanılamaz: ${t['license'] ?? 'lisans bilgisi yok'}'}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12),
                                  ),
                                  trailing: Icon(ok ? AppIcons.chevronRight : AppIcons.ban,
                                      color: ok ? c.primary : c.textSecondary),
                                  onTap: ok
                                      ? () => _choose(t)
                                      : () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                          content: Text('Bu parça ticari kullanıma açık değil'))),
                                );
                              },
                            ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.s16, AppSpace.s8, AppSpace.s16, AppSpace.s12),
              child: SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: _pickDevice,
                  icon: Icon(AppIcons.folder, size: 18),
                  label: const Text('Cihazdan seç'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}