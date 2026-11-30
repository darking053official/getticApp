// ============================================================
// lib/pages/stories_tab.dart
// (.txt olarak verildi. Projeye eklerken adını stories_tab.dart yapın.)
// Durum sekmesi: arkadaşların hikayeleri, kendi hikayen, hikaye ekleme,
// görüntüleyici (ilerleme çubuğu, 5 sn), görenler listesi ve silme.
// Hikayeler 24 saat sonra görünmez olur. Kitle: arkadaşlarım veya seçtiklerim.
// ============================================================

import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme.dart';
import '../services/friend_service.dart';

const List<int> kStoryColors = [
  0xFF7C3AED, 0xFF2563EB, 0xFF0D9488, 0xFFDB2777, 0xFFEA580C, 0xFF16A34A, 0xFF1F2937,
];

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

  String? get _uid => _sb.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool _loaded = false;

  Future<void> _load() async {
    // İlk açılışta göstergeyi göster; sonraki yüklemelerde mevcut içerik ekranda kalır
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

  /// Hikayeleri kullanıcıya göre gruplar (sıra korunur)
  Map<String, List<Map<String, dynamic>>> get _grouped {
    final map = <String, List<Map<String, dynamic>>>{};
    for (final s in _feed) {
      map.putIfAbsent(s['owner_id'].toString(), () => []).add(s);
    }
    return map;
  }

  Future<void> _openComposer() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const StoryComposerPage()),
    );
    if (created == true) _load();
  }

  bool _hasUnseen(List<Map<String, dynamic>> items) => items.any((s) => s['viewed'] != true);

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
          items: _mine.map((m) => {
                'story_id': m['story_id'],
                'kind': m['kind'],
                'body': m['body'],
                'bg_color': m['bg_color'],
                'media_path': m['media_path'],
                'created_at': m['created_at'],
                'viewed': true,
                'views': m['views'],
              }).toList(),
          isMine: true,
        ),
      ),
    ).then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final groups = _grouped.values.toList();
    // Görülmemiş hikayesi olanlar önce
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
                            final unseen = items.any((s) => s['viewed'] != true);
                            return _ring(
                              c,
                              label: (first['username'] ?? '').toString(),
                              avatar: first['avatar_url'] as String?,
                              seen: !unseen,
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
                                textAlign: TextAlign.center,
                                style: TextStyle(color: c.textSecondary)),
                          ],
                        ),
                      ),
                    ...groups.map((items) {
                      final first = items.first;
                      final unseen = items.any((s) => s['viewed'] != true);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          tileColor: c.surface,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          leading: _avatar(c, first['avatar_url'] as String?, first['username'] as String?, unseen),
                          title: Text((first['username'] ?? '').toString(),
                              style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700)),
                          subtitle: Text(
                            '${items.length} hikaye · ${_ago(first['created_at'])}',
                            style: TextStyle(color: c.textSecondary, fontSize: 13),
                          ),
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
        gradient: unseen
            ? LinearGradient(colors: [c.primary, c.primary.withOpacity(0.4)])
            : null,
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
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
// HİKAYE OLUŞTURMA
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
  File? _image;
  bool _custom = false;
  final Set<String> _allowed = {};
  List<Map<String, dynamic>> _friends = [];
  bool _posting = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final p = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 1080, imageQuality: 85);
    if (p != null) setState(() => _image = File(p.path));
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
                            final on = _allowed.contains(id);
                            return CheckboxListTile(
                              activeColor: c.primary,
                              value: on,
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

  Future<void> _post() async {
    final isImage = _image != null;
    final body = _text.text.trim();
    if (!isImage && body.isEmpty) {
      _snack('Bir metin yazın ya da fotoğraf seçin', error: true);
      return;
    }
    if (_custom && _allowed.isEmpty) {
      _snack('Paylaşacağınız kişileri seçin', error: true);
      return;
    }
    setState(() => _posting = true);
    try {
      String? path;
      if (isImage) {
        final uid = _sb.auth.currentUser!.id;
        path = '$uid/${DateTime.now().millisecondsSinceEpoch}.jpg';
        await _sb.storage.from('stories').upload(path, _image!,
            fileOptions: const FileOptions(contentType: 'image/jpeg'));
      }
      await _sb.rpc('create_story', params: {
        'p_kind': isImage ? 'image' : 'text',
        'p_body': isImage ? (body.isEmpty ? null : body) : body,
        'p_bg': isImage ? null : kStoryColors[_colorIndex],
        'p_media': path,
        'p_audience': _custom ? 'custom' : 'friends',
        'p_allowed': _custom ? _allowed.toList() : null,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      _snack('Paylaşılamadı: $e', error: true);
    } finally {
      if (mounted) setState(() => _posting = false);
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

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: const Text('Yeni hikaye'),
        backgroundColor: c.background,
        elevation: 0,
        actions: [
          TextButton(
            onPressed: _posting ? null : _post,
            child: _posting
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text('Paylaş', style: TextStyle(color: c.primary, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AspectRatio(
            aspectRatio: 9 / 14,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                color: Color(kStoryColors[_colorIndex]),
                image: _image != null ? DecorationImage(image: FileImage(_image!), fit: BoxFit.cover) : null,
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
          ),
          const SizedBox(height: 16),
          Row(
            children: [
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
              IconButton(onPressed: _pickImage, icon: Icon(Icons.image_outlined, color: c.primary)),
              if (_image != null)
                IconButton(onPressed: () => setState(() => _image = null), icon: Icon(Icons.close, color: c.danger)),
            ],
          ),
          const SizedBox(height: 18),
          Text('KİMLER GÖRSÜN', style: TextStyle(color: c.textSecondary, fontSize: 11, fontWeight: FontWeight.w700)),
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
            subtitle: Text(_custom ? '${_allowed.length} kişi seçildi' : 'Yalnızca seçtiğiniz kişiler görür',
                style: TextStyle(color: c.textSecondary)),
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
          Text('Hikayeler 24 saat sonra kaybolur.', style: TextStyle(color: c.textSecondary, fontSize: 12)),
        ],
      ),
    );
  }
}

// ============================================================
// HİKAYE GÖRÜNTÜLEYİCİ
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

  Map<String, dynamic> get _cur => widget.items[_index];

  // Oturum boyunca imzalı URL önbelleği (her geçişte yeniden imzalanmaz)
  static final Map<String, String> _urlCache = {};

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
    if (n['kind'] == 'image' && n['media_path'] != null) {
      _signedFor(n['media_path'] as String);
    }
  }

  String _timeAgo(dynamic iso) {
    final t = DateTime.tryParse('$iso')?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'şimdi';
    if (d.inHours < 1) return '${d.inMinutes} dk önce';
    return '${d.inHours} sa önce';
  }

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
    super.dispose();
  }

  Future<void> _show() async {
    _progress.stop();
    _progress.reset();
    setState(() => _signedUrl = null);
    final cur = _cur;
    if (!widget.isMine) {
      try {
        await _sb.rpc('mark_story_viewed', params: {'p_story': cur['story_id']});
      } catch (_) {}
    }
    if (cur['kind'] == 'image' && cur['media_path'] != null) {
      final url = await _signedFor(cur['media_path'] as String);
      if (mounted && url != null) setState(() => _signedUrl = url);
    }
    _preloadNext();
    if (mounted) _progress.forward();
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
    }
  }

  Future<void> _showViewers() async {
    _progress.stop();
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
      if (mounted) _progress.forward();
    }
  }

  Future<void> _delete() async {
    _progress.stop();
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
      _progress.forward();
      return;
    }
    try {
      await _sb.rpc('delete_story', params: {'p_story': _cur['story_id']});
      if (mounted) Navigator.pop(context);
    } catch (e) {
      _progress.forward();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Silinemedi: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final cur = _cur;
    final isText = cur['kind'] == 'text';
    final bg = isText ? Color((cur['bg_color'] as num?)?.toInt() ?? kStoryColors[0]) : Colors.black;

    return Scaffold(
      backgroundColor: bg,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final w = MediaQuery.of(context).size.width;
          d.localPosition.dx < w / 3 ? _prev() : _next();
        },
        onLongPressStart: (_) => _progress.stop(),
        onLongPressEnd: (_) => _progress.forward(),
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: isText
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Text(cur['body']?.toString() ?? '',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                        ),
                      )
                    : _signedUrl == null
                        ? const Center(child: CircularProgressIndicator(color: Colors.white))
                        : Column(
                            children: [
                              Expanded(child: CachedNetworkImage(imageUrl: _signedUrl!, fit: BoxFit.contain)),
                              if ((cur['body'] ?? '').toString().isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Text(cur['body'].toString(),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(color: Colors.white, fontSize: 18)),
                                ),
                            ],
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
