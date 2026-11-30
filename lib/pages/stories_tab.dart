// ============================================================
// lib/pages/stories_tab.dart
// (.txt olarak verildi. Projeye eklerken adını stories_tab.dart yapın.)
// Durum sekmesi: arkadaş hikayeleri, kendi hikayen, çoklu foto/video ekleme.
// Sınırlar: dosya en fazla 15 MB, video en fazla 3 dk, bir paylaşımda en fazla 10 öğe.
// Gerekli paket: video_player (pubspec.yaml'a ekleyin)
// ============================================================

import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../core/theme.dart';
import '../services/friend_service.dart';

const List<int> kStoryColors = [
  0xFF7C3AED, 0xFF2563EB, 0xFF0D9488, 0xFFDB2777, 0xFFEA580C, 0xFF16A34A, 0xFF1F2937,
];
const int kMaxStoryBytes = 15 * 1024 * 1024; // 15 MB
const int kMaxVideoMs = 180000; // 3 dakika
const int kMaxStoryItems = 10; // bir paylaşımda en fazla öğe

class _Draft {
  final File file;
  final bool isVideo;
  final int? durationMs;
  const _Draft({required this.file, required this.isVideo, this.durationMs});
}

String _mmss(int ms) {
  final s = ms ~/ 1000;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

class StoriesTab extends StatefulWidget {
  const StoriesTab({super.key});

  @override
  State<StoriesTab> createState() => _StoriesTabState();
}

class _StoriesTabState extends State<StoriesTab> {
  final _sb = Supabase.instance.client;
  List<Map<String, dynamic>> _feed = [];
  List<Map<String, dynamic>> _mine = [];
  bool _loading = true;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_loaded) setState(() => _loading = true);
    try {
      final results = await Future.wait<dynamic>([
        _sb.rpc('feed_stories'),
        _sb.rpc('my_stories'),
      ]);
      if (!mounted) return;
      setState(() {
        _feed = (results[0] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _mine = (results[1] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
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
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'stories_add',
        backgroundColor: c.primary,
        foregroundColor: Colors.white,
        onPressed: _openComposer,
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Hikaye ekle'),
      ),
      body: SafeArea(
        child: _loading
            ? Center(child: CircularProgressIndicator(color: c.primary))
            : RefreshIndicator(
                color: c.primary,
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  children: [
                    Text('Durum', style: TextStyle(color: c.textPrimary, fontSize: 26, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('Arkadaşlarınız ve seçtiğiniz kişiler 24 saat görür.',
                        style: TextStyle(color: c.textSecondary, fontSize: 13)),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 96,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _ring(
                            c,
                            label: 'Senin hikayen',
                            avatar: null,
                            seen: true,
                            hasStory: _mine.isNotEmpty,
                            onTap: _openMine,
                            addBadge: true,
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
                    const SizedBox(height: 22),
                    if (groups.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: Column(
                          children: [
                            Icon(Icons.auto_stories_outlined, size: 56, color: c.textSecondary),
                            const SizedBox(height: 12),
                            Text('Henüz arkadaş hikayesi yok',
                                style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            Text('Arkadaşlarınız paylaştığında burada görünür.',
                                textAlign: TextAlign.center, style: TextStyle(color: c.textSecondary)),
                          ],
                        ),
                      ),
                    ...groups.map((items) {
                      final first = items.first;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          tileColor: c.surface,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          leading: _avatar(c, first['avatar_url'] as String?, first['username'] as String?,
                              _hasUnseen(items)),
                          title: Text((first['username'] ?? '').toString(),
                              style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700)),
                          subtitle: Text('${items.length} hikaye · ${_ago(first['created_at'])}',
                              style: TextStyle(color: c.textSecondary, fontSize: 13)),
                          onTap: () => _openOwner(items),
                        ),
                      );
                    }),
                  ],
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
      bool addBadge = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 74,
        margin: const EdgeInsets.only(right: 12),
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
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: c.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.background, width: 2),
                      ),
                      child: const Icon(Icons.add, size: 14, color: Colors.white),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textSecondary, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  String _ago(dynamic iso) {
    final t = DateTime.tryParse('$iso')?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'şimdi';
    if (d.inHours < 1) return '${d.inMinutes} dk önce';
    return '${d.inHours} sa önce';
  }
}

// ============================================================
// HİKAYE OLUŞTURMA: çoklu foto/video, 15 MB ve 3 dk sınırı
// ============================================================
class StoryComposerPage extends StatefulWidget {
  const StoryComposerPage({super.key});

  @override
  State<StoryComposerPage> createState() => _StoryComposerPageState();
}

class _StoryComposerPageState extends State<StoryComposerPage> {
  final _sb = Supabase.instance.client;
  final _text = TextEditingController();
  final _picker = ImagePicker();
  int _colorIndex = 0;
  final List<_Draft> _drafts = [];
  bool _custom = false;
  final Set<String> _allowed = {};
  List<Map<String, dynamic>> _friends = [];
  bool _posting = false;
  String? _progressLabel;

  @override
  void dispose() {
    _text.dispose();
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

  Future<int?> _probeDuration(File file) async {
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

  Future<void> _pickImages() async {
    final room = kMaxStoryItems - _drafts.length;
    if (room <= 0) {
      _snack('En fazla $kMaxStoryItems öğe ekleyebilirsiniz', error: true);
      return;
    }
    final picked = await _picker.pickMultiImage(maxWidth: 1080, imageQuality: 85);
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
    final p = await _picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(minutes: 3),
    );
    if (p == null) return;
    final file = File(p.path);
    if (await file.length() > kMaxStoryBytes) {
      _snack('Video 15 MB sınırını aşıyor', error: true);
      return;
    }
    final ms = await _probeDuration(file);
    if (ms == null) {
      _snack('Video okunamadı', error: true);
      return;
    }
    if (ms > kMaxVideoMs) {
      _snack('Video en fazla 3 dakika olabilir', error: true);
      return;
    }
    setState(() => _drafts.add(_Draft(file: file, isVideo: true, durationMs: ms)));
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
                const SizedBox(height: 12),
                Text('Seçtiğim kişiler (${_allowed.length})',
                    style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 8),
                Flexible(
                  child: _friends.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(24),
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
                  padding: const EdgeInsets.all(16),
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

  Future<void> _create({
    required String kind,
    required String? body,
    required int? bg,
    required String? path,
    required int? durationMs,
    required String audience,
    required List<String>? allowed,
  }) {
    return _sb.rpc('create_story', params: {
      'p_kind': kind,
      'p_body': body,
      'p_bg': bg,
      'p_media': path,
      'p_audience': audience,
      'p_allowed': allowed,
      'p_duration_ms': durationMs,
    });
  }

  Future<void> _post() async {
    final body = _text.text.trim();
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
    try {
      if (_drafts.isEmpty) {
        await _create(
          kind: 'text', body: body, bg: kStoryColors[_colorIndex], path: null,
          durationMs: null, audience: audience, allowed: allowed,
        );
      } else {
        for (var i = 0; i < _drafts.length; i++) {
          final d = _drafts[i];
          if (mounted) setState(() => _progressLabel = '${i + 1}/${_drafts.length} yükleniyor');
          final isMov = d.file.path.toLowerCase().endsWith('.mov');
          final ext = d.isVideo ? (isMov ? 'mov' : 'mp4') : 'jpg';
          final mime = d.isVideo ? (isMov ? 'video/quicktime' : 'video/mp4') : 'image/jpeg';
          final path = '$uid/${DateTime.now().millisecondsSinceEpoch}_$i.$ext';
          await _sb.storage.from('stories').upload(
                path,
                d.file,
                fileOptions: FileOptions(contentType: mime),
              );
          await _create(
            kind: d.isVideo ? 'video' : 'image',
            body: body.isEmpty ? null : body,
            bg: null,
            path: path,
            durationMs: d.durationMs,
            audience: audience,
            allowed: allowed,
          );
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
          margin: const EdgeInsets.only(right: 10),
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
                      Icon(Icons.play_circle_fill, color: c.primary, size: 38),
                      const SizedBox(height: 4),
                      Text(_mmss(d.durationMs ?? 0), style: TextStyle(color: c.textSecondary, fontSize: 12)),
                    ],
                  ),
                )
              : null,
        ),
        Positioned(
          top: 4,
          right: 14,
          child: GestureDetector(
            onTap: _posting ? null : () => setState(() => _drafts.removeAt(i)),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
              child: const Icon(Icons.close, size: 14, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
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
                ? Text(_progressLabel ?? '', style: TextStyle(color: c.primary, fontSize: 13))
                : Text('Paylaş', style: TextStyle(color: c.primary, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!hasMedia)
            AspectRatio(
              aspectRatio: 9 / 14,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  color: Color(kStoryColors[_colorIndex]),
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(20),
                child: TextField(
                  controller: _text,
                  maxLines: null,
                  textAlign: TextAlign.center,
                  maxLength: 280,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700),
                  decoration: const InputDecoration(
                    hintText: 'Bir şey yaz...',
                    hintStyle: TextStyle(color: Colors.white70),
                    border: InputBorder.none,
                    counterText: '',
                    filled: false,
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
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              maxLength: 280,
              style: TextStyle(color: c.textPrimary),
              decoration: const InputDecoration(
                hintText: 'Açıklama (isteğe bağlı)',
                counterText: '',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              if (!hasMedia)
                ...List.generate(kStoryColors.length, (i) => GestureDetector(
                      onTap: () => setState(() => _colorIndex = i),
                      child: Container(
                        width: 30,
                        height: 30,
                        margin: const EdgeInsets.only(right: 10),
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
                tooltip: 'Fotoğraf ekle',
                onPressed: _posting ? null : _pickImages,
                icon: Icon(Icons.image_outlined, color: c.primary),
              ),
              IconButton(
                tooltip: 'Video ekle (en fazla 3 dk, 15 MB)',
                onPressed: _posting ? null : _pickVideo,
                icon: Icon(Icons.videocam_outlined, color: c.primary),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('KİMLER GÖRSÜN',
              style: TextStyle(color: c.textSecondary, fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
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
              icon: Icon(Icons.edit_outlined, color: c.primary),
              label: Text('Kişileri düzenle', style: TextStyle(color: c.primary)),
            ),
          const SizedBox(height: 10),
          Text(
            'Hikayeler 24 saat sonra kaybolur. Foto ve video en fazla 15 MB, video en fazla 3 dk. '
            'Bir paylaşımda en fazla $kMaxStoryItems öğe.',
            style: TextStyle(color: c.textSecondary, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// HİKAYE GÖRÜNTÜLEYİCİ: foto ve video, video süresine göre ilerleme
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
  int _token = 0; // eski yüklemelerin sonuçlarını yok saymak için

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
    super.dispose();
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
    if ((n['kind'] == 'image' || n['kind'] == 'video') && n['media_path'] != null) {
      _signedFor(n['media_path'] as String);
    }
  }

  Future<void> _disposeVideo() async {
    final v = _video;
    _video = null;
    _videoReady = false;
    _videoFailed = false;
    await v?.dispose();
  }

  Future<void> _show() async {
    final token = ++_token;
    _progress.stop();
    _progress.reset();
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
      final len = v.value.duration.inMilliseconds;
      _progress.duration = Duration(milliseconds: len > 0 ? len : 5000);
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
  }

  void _resume() {
    _progress.forward();
    _video?.play();
  }

  String _timeAgo(dynamic iso) {
    final t = DateTime.tryParse('$iso')?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'şimdi';
    if (d.inHours < 1) return '${d.inMinutes} dk önce';
    return '${d.inHours} sa önce';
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
                  padding: const EdgeInsets.all(24),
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
          padding: const EdgeInsets.all(28),
          child: Text(cur['body']?.toString() ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
        ),
      );
    }
    if (_isVideo) {
      if (_videoFailed) {
        return const Center(child: Icon(Icons.error_outline, color: Colors.white70, size: 48));
      }
      if (!_videoReady || _video == null) {
        return const Center(child: CircularProgressIndicator(color: Colors.white));
      }
      return Center(
        child: AspectRatio(
          aspectRatio: _video!.value.aspectRatio,
          child: VideoPlayer(_video!),
        ),
      );
    }
    return _signedUrl == null
        ? const Center(child: CircularProgressIndicator(color: Colors.white))
        : CachedNetworkImage(imageUrl: _signedUrl!, fit: BoxFit.contain);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final cur = _cur;
    final isText = cur['kind'] == 'text';
    final bg = isText ? Color((cur['bg_color'] as num?)?.toInt() ?? kStoryColors[0]) : Colors.black;
    final caption = (cur['body'] ?? '').toString();

    return Scaffold(
      backgroundColor: bg,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final w = MediaQuery.of(context).size.width;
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
                  left: 20,
                  right: 20,
                  bottom: 30,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(caption,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 16)),
                  ),
                ),
              Positioned(
                top: 8,
                left: 10,
                right: 10,
                child: Row(
                  children: List.generate(widget.items.length, (i) {
                    return Expanded(
                      child: Container(
                        height: 3,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(3),
                        ),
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
                top: 20,
                left: 14,
                right: 14,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.isMine ? 'Senin hikayen' : (cur['username'] ?? '').toString(),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                          Text(_timeAgo(cur['created_at']),
                              style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                    ),
                    if (widget.isMine) ...[
                      TextButton.icon(
                        onPressed: _showViewers,
                        icon: const Icon(Icons.visibility_outlined, color: Colors.white),
                        label: Text('${cur['views'] ?? 0}', style: const TextStyle(color: Colors.white)),
                      ),
                      IconButton(
                        onPressed: _delete,
                        icon: Icon(Icons.delete_outline, color: c.danger),
                      ),
                    ],
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
