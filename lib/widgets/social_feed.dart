// ============================================================
// lib/widgets/social_feed.dart
// (.txt olarak verildi. Projeye eklerken adını social_feed.dart yapın.)
// Sosyal akışı: gönderi kartları (profil fotoğrafı, kullanıcı adı, seçenekler,
// açıklama, çoklu medya). Beğeni ve yorum sonraki adımda.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:audioplayers/audioplayers.dart';
import 'package:video_player/video_player.dart';

import '../core/data_providers.dart';
import '../pages/stories_tab.dart' show musicStreamUrl;
import '../pages/video_feed_page.dart';
import '../core/design_tokens.dart';
import '../core/theme.dart';
import '../pages/post_composer_page.dart';
import '../pages/saved_posts_page.dart';
import 'desktop_title_bar.dart';

/// Gönderi akışı bölümü (Sosyal sekmesinde hikaye halkalarının altında)
class SocialFeedSection extends ConsumerStatefulWidget {
  const SocialFeedSection({super.key});

  @override
  ConsumerState<SocialFeedSection> createState() => _SocialFeedSectionState();
}

class _SocialFeedSectionState extends ConsumerState<SocialFeedSection> {
  final _search = TextEditingController();
  String _query = '';
  bool _showSearch = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Gönderi araması: kullanıcı adı, açıklama ve ses adında arar (büyük/küçük harf duyarsız)
  List<Map<String, dynamic>> _filter(List<Map<String, dynamic>> list) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list.where((p) {
      final prof = (p['profiles'] is Map) ? Map<String, dynamic>.from(p['profiles'] as Map) : <String, dynamic>{};
      final user = (prof['username'] ?? '').toString().toLowerCase();
      final caption = (p['caption'] ?? '').toString().toLowerCase();
      final audio = (p['audio_title'] ?? '').toString().toLowerCase();
      return user.contains(q) || caption.contains(q) || audio.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final posts = ref.watch(postsFeedProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_showSearch) ...[
        TextField(
          controller: _search,
          autofocus: true,
          onChanged: (v) => setState(() => _query = v),
          style: TextStyle(color: c.textPrimary),
          decoration: InputDecoration(
            hintText: 'Gönderi ara (kişi, açıklama, ses)',
            hintStyle: TextStyle(color: c.textHint),
            prefixIcon: Icon(AppIcons.search, size: 18, color: c.textSecondary),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    icon: Icon(AppIcons.x, size: 18, color: c.textSecondary),
                    onPressed: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                  ),
            isDense: true,
            filled: true,
            fillColor: c.surface,
            border: OutlineInputBorder(borderRadius: AppR.r12, borderSide: BorderSide(color: c.border)),
            enabledBorder: OutlineInputBorder(borderRadius: AppR.r12, borderSide: BorderSide(color: c.border)),
          ),
        ),
        const SizedBox(height: AppSpace.s12),
        ],
        Row(
          children: [
            Expanded(
              child: Text('GÖNDERİLER',
                  style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11,
                      fontWeight: FontWeight.w700, letterSpacing: 1.1)),
            ),
            IconButton(
              tooltip: 'Kaydedilenler',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SavedPostsPage()),
              ),
              icon: Icon(AppIcons.bookmark, color: c.textSecondary, size: 20),
            ),
            IconButton(
              tooltip: 'Gönderi ara',
              onPressed: () => setState(() {
                _showSearch = !_showSearch;
                if (!_showSearch) {
                  _search.clear();
                  _query = '';
                }
              }),
              icon: Icon(AppIcons.search, color: _showSearch ? c.primary : c.textSecondary, size: 20),
            ),
            TextButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PostComposerPage()),
              ),
              icon: Icon(AppIcons.plus, size: 16, color: c.primary),
              label: Text('Gönderi paylaş', style: TextStyle(color: c.primary, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s10),
        (_query.trim().length >= 2 ? ref.watch(postSearchProvider(_query.trim())) : posts).when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('Gönderiler yüklenemedi', style: TextStyle(color: c.danger)),
          ),
          data: (list) {
            if (list.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text('Henüz gönderi yok.',
                    textAlign: TextAlign.center, style: TextStyle(color: c.textSecondary)),
              );
            }
            final shown = _filter(list);
            if (shown.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text('Aramayla eşleşen gönderi yok',
                    textAlign: TextAlign.center, style: TextStyle(color: c.textSecondary)),
              );
            }
            return Column(
              children: [for (final p in shown) PostCard(post: p)],
            );
          },
        ),
      ],
    );
  }
}

/// Tek bir gönderi kartı
class PostCard extends ConsumerWidget {
  final Map<String, dynamic> post;
  const PostCard({super.key, required this.post});

  String _name(Map profile) => (profile['username'] ?? 'Kullanıcı').toString();

  String _date(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  /// Gönderi açıklamasını düzenler (yalnızca kendi gönderim)
  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final ctl = TextEditingController(text: (post['caption'] ?? '').toString());
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gönderiyi düzenle'),
        content: TextField(
          controller: ctl,
          maxLength: 2200,
          maxLines: 5,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Açıklama'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: const Text('Kaydet')),
        ],
      ),
    );
    if (text == null || text == (post['caption'] ?? '').toString()) return;
    try {
      await Supabase.instance.client.from('posts').update({
        'caption': text.isEmpty ? null : text,
        'edited_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', post['id']);
      ref.invalidate(postsFeedProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Düzenlenemedi: $e')));
      }
    }
  }

  /// Çift dokunuşla beğeni (zaten beğenilmişse bir şey yapmaz)
  Future<void> _doubleLike(WidgetRef ref) async {
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (me == null) return;
    final likes = ((post['post_likes'] as List?) ?? const []).cast<Map>();
    if (likes.any((l) => l['user_id'] == me)) return;
    try {
      await Supabase.instance.client
          .from('post_likes')
          .insert({'post_id': post['id'], 'user_id': me});
      ref.invalidate(postsFeedProvider);
    } catch (_) {}
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gönderi silinsin mi?'),
        content: const Text('Bu gönderi ve yorumları kalıcı olarak silinir.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Supabase.instance.client.from('posts').delete().eq('id', post['id']);
      ref.invalidate(postsFeedProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Silinemedi: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.appColors;
    final me = Supabase.instance.client.auth.currentUser?.id;
    final profile = (post['profiles'] is Map) ? Map<String, dynamic>.from(post['profiles'] as Map) : <String, dynamic>{};
    final avatar = profile['avatar_url'] as String?;
    final hasAvatar = avatar != null && avatar.isNotEmpty;
    final isMine = post['author_id'] == me;
    final media = ((post['post_media'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList()
      ..sort((a, b) => (a['position'] as num).compareTo(b['position'] as num));
    final caption = (post['caption'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.s14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: AppR.r16,
        border: Border.all(color: c.border.withOpacity(0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Üst: profil fotoğrafı, kullanıcı adı, tarih, seçenekler
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.s12, AppSpace.s10, AppSpace.s4, AppSpace.s8),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: c.surfaceVariant,
                  backgroundImage: hasAvatar ? NetworkImage(avatar) : null,
                  child: hasAvatar
                      ? null
                      : Text(
                          _name(profile).isEmpty ? '?' : _name(profile)[0].toUpperCase(),
                          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
                        ),
                ),
                const SizedBox(width: AppSpace.s10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_name(profile),
                          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700)),
                      Row(
                        children: [
                          Text(_date(post['created_at']?.toString()),
                              style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11)),
                          if (post['visibility'] == 'selected') ...[
                            const SizedBox(width: 6),
                            Icon(AppIcons.users, size: 12, color: c.textSecondary),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (isMine)
                  PopupMenuButton<String>(
                    icon: Icon(AppIcons.ellipsisVertical, color: c.textSecondary),
                    color: c.surface,
                    onSelected: (v) {
                      if (v == 'delete') _delete(context, ref);
                      if (v == 'edit') _edit(context, ref);
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(children: [
                          Icon(AppIcons.pencil, size: 18, color: c.textPrimary),
                          const SizedBox(width: AppSpace.s8),
                          Text('Düzenle', style: TextStyle(color: c.textPrimary)),
                        ]),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(children: [
                          Icon(AppIcons.trash2, size: 18, color: c.danger),
                          const SizedBox(width: AppSpace.s8),
                          Text('Sil', style: TextStyle(color: c.danger)),
                        ]),
                      ),
                    ],
                  ),
              ],
            ),
          ),

          // Medya (birden çok fotoğraf ya da video)
          if (media.isNotEmpty) _MediaCarousel(media: media, onDoubleTap: () => _doubleLike(ref)),

          // Açıklama
          if (caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.s12, AppSpace.s10, AppSpace.s12, AppSpace.s4),
              child: Text.rich(TextSpan(
                style: TextStyle(color: c.textPrimary, height: 1.4),
                children: [
                  TextSpan(text: caption),
                  if (post['edited_at'] != null)
                    TextSpan(
                      text: '  · düzenlendi',
                      style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11),
                    ),
                ],
              )),
            ),

          // Eylemler: beğeni, yorum, ses
          _ActionsRow(post: post, me: me),
          const SizedBox(height: AppSpace.s4),
        ],
      ),
    );
  }
}

/// Birden çok medyayı yatay kaydırılan tek kutuda gösterir (sayaçlı)
class _MediaCarousel extends StatefulWidget {
  final List<Map<String, dynamic>> media;
  final VoidCallback? onDoubleTap;
  const _MediaCarousel({required this.media, this.onDoubleTap});

  @override
  State<_MediaCarousel> createState() => _MediaCarouselState();
}

class _MediaCarouselState extends State<_MediaCarousel> {
  final _ctl = PageController();
  int _index = 0;
  bool _heart = false;
  Key _heartKey = UniqueKey();

  /// Çift dokunuş: kalp animasyonu ve beğeni (fotoğraf ve video için ortak)
  void _onDouble() {
    setState(() {
      _heart = true;
      _heartKey = UniqueKey();
    });
    widget.onDoubleTap?.call();
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _heart = false);
    });
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final count = widget.media.length;
    return Stack(
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onDoubleTap: _onDouble,
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  controller: _ctl,
                  itemCount: count,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (_, i) => _MediaItem(item: widget.media[i], onDoubleTap: _onDouble),
                ),
                if (_heart) HeartBurst(key: _heartKey),
              ],
            ),
          ),
        ),
        if (count > 1)
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
              child: Text('${_index + 1}/$count',
                  style: TextStyle(color: c.textPrimary, fontSize: AppFont.f12, fontWeight: FontWeight.w700)),
            ),
          ),
      ],
    );
  }
}

/// Tek medya: fotoğraf (imzalı bağlantıyla) ya da video (şimdilik yer tutucu)
class _MediaItem extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback? onDoubleTap;
  const _MediaItem({required this.item, this.onDoubleTap});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final path = item['path'] as String;
    final isVideo = item['kind'] == 'video';
    if (isVideo) return _VideoItem(path: path, onDoubleTap: onDoubleTap);
    return FutureBuilder<String>(
      future: Supabase.instance.client.storage.from('posts').createSignedUrl(path, 3600),
      builder: (context, snap) {
        if (!snap.hasData) {
          return Container(color: c.surfaceVariant);
        }
        return Image.network(
          snap.data!,
          fit: BoxFit.cover,
          width: double.infinity,
          errorBuilder: (_, __, ___) => Container(
            color: c.surfaceVariant,
            child: Center(child: Icon(AppIcons.image, color: c.textSecondary)),
          ),
        );
      },
    );
  }
}

/// Beğeni, yorum sayısı ve (varsa) ses oynatma düğmeleri
class _ActionsRow extends ConsumerWidget {
  final Map<String, dynamic> post;
  final String? me;
  const _ActionsRow({required this.post, required this.me});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.appColors;
    final likes = ((post['post_likes'] as List?) ?? const []).cast<Map>();
    final comments = ((post['post_comments'] as List?) ?? const []).length;
    final liked = likes.any((l) => l['user_id'] == me);
    final postId = post['id'].toString();
    final audioPath = post['audio_path'] as String?;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
      child: Row(
        children: [
          IconButton(
            tooltip: liked ? 'Beğenmekten vazgeç' : 'Beğen',
            onPressed: me == null ? null : () => _toggleLike(ref, postId, liked),
            icon: Icon(AppIcons.heart, color: liked ? c.danger : c.textSecondary),
          ),
          Text('${likes.length}', style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13)),
          const SizedBox(width: AppSpace.s6),
          IconButton(
            tooltip: 'Yorumlar',
            onPressed: () => _openComments(context, postId),
            icon: Icon(AppIcons.messageCircle, color: c.textSecondary),
          ),
          Text('$comments', style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13)),
          const Spacer(),
          Consumer(builder: (context, ref, _) {
            final saved = ref.watch(savedPostIdsProvider).valueOrNull?.contains(postId) ?? false;
            return IconButton(
              tooltip: saved ? 'Kaydı kaldır' : 'Kaydet',
              icon: Icon(saved ? AppIcons.bookmarkCheck : AppIcons.bookmark, color: c.textSecondary),
              onPressed: me == null ? null : () => _toggleSave(ref, postId, saved),
            );
          }),
          if (audioPath != null && audioPath.isNotEmpty)
            _AudioButton(audioPath: audioPath, title: (post['audio_title'] ?? 'Ses').toString()),
        ],
      ),
    );
  }

  Future<void> _toggleSave(WidgetRef ref, String postId, bool saved) async {
    final sb = Supabase.instance.client;
    try {
      if (saved) {
        await sb.from('post_saves').delete().eq('post_id', postId).eq('user_id', me!);
      } else {
        await sb.from('post_saves').insert({'post_id': postId, 'user_id': me});
      }
      ref.invalidate(savedPostIdsProvider);
      ref.invalidate(savedPostsProvider);
    } catch (_) {}
  }

  Future<void> _toggleLike(WidgetRef ref, String postId, bool liked) async {
    final sb = Supabase.instance.client;
    try {
      if (liked) {
        await sb.from('post_likes').delete().eq('post_id', postId).eq('user_id', me!);
      } else {
        await sb.from('post_likes').insert({'post_id': postId, 'user_id': me});
      }
      ref.invalidate(postsFeedProvider);
    } catch (_) {}
  }

  void _openComments(BuildContext context, String postId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surface,
      builder: (_) => _CommentsSheet(postId: postId),
    );
  }
}

/// Yorum paneli: listele, ekle, kendi yorumunu sil
class _CommentsSheet extends ConsumerStatefulWidget {
  final String postId;
  const _CommentsSheet({required this.postId});

  @override
  ConsumerState<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<_CommentsSheet> {
  final _input = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (body.isEmpty || me == null) return;
    setState(() => _sending = true);
    try {
      await Supabase.instance.client.from('post_comments').insert({
        'post_id': widget.postId,
        'author_id': me,
        'body': body,
      });
      _input.clear();
      ref.invalidate(postCommentsProvider(widget.postId));
      ref.invalidate(postsFeedProvider);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Yorum gönderilemedi: $e')));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _delete(String commentId) async {
    try {
      await Supabase.instance.client.from('post_comments').delete().eq('id', commentId);
      ref.invalidate(postCommentsProvider(widget.postId));
      ref.invalidate(postsFeedProvider);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final me = Supabase.instance.client.auth.currentUser?.id;
    final comments = ref.watch(postCommentsProvider(widget.postId));
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Column(
            children: [
              const SizedBox(height: AppSpace.s10),
              Text('Yorumlar', style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w800)),
              const Divider(),
              Expanded(
                child: comments.when(
                  loading: () => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  error: (e, _) => Center(child: Text('Yorumlar yüklenemedi', style: TextStyle(color: c.danger))),
                  data: (list) {
                    if (list.isEmpty) {
                      return Center(child: Text('Henüz yorum yok', style: TextStyle(color: c.textSecondary)));
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final cm = list[i];
                        final prof = (cm['profiles'] is Map) ? Map<String, dynamic>.from(cm['profiles'] as Map) : <String, dynamic>{};
                        final mine = cm['author_id'] == me;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text((prof['username'] ?? 'Kullanıcı').toString(),
                              style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700, fontSize: AppFont.f13)),
                          subtitle: Text((cm['body'] ?? '').toString(), style: TextStyle(color: c.textPrimary)),
                          trailing: mine
                              ? IconButton(
                                  icon: Icon(AppIcons.trash2, size: 18, color: c.textSecondary),
                                  onPressed: () => _delete(cm['id'].toString()),
                                )
                              : null,
                        );
                      },
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpace.s12),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      maxLength: 1000,
                      style: TextStyle(color: c.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Yorum yaz…',
                        hintStyle: TextStyle(color: c.textHint),
                        counterText: '',
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _sending ? null : _send,
                    icon: Icon(AppIcons.send, color: c.primary),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ses oynatma düğmesi. Katalog parçası (audius:<id>) ya da yüklenmiş dosya (posts deposu).
/// Masaüstünde ses oynatma desteklenmez (Windows/Linux).
class _AudioButton extends StatefulWidget {
  final String audioPath;
  final String title;
  const _AudioButton({required this.audioPath, required this.title});

  @override
  State<_AudioButton> createState() => _AudioButtonState();
}

class _AudioButtonState extends State<_AudioButton> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<String?> _url() async {
    final p = widget.audioPath;
    if (p.startsWith('audius:')) return musicStreamUrl(p.substring('audius:'.length));
    return Supabase.instance.client.storage.from('posts').createSignedUrl(p, 3600);
  }

  Future<void> _toggle() async {
    if (isDesktopShell) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bu cihazda ses oynatma desteklenmiyor')));
      return;
    }
    if (_playing) {
      await _player.pause();
      setState(() => _playing = false);
      return;
    }
    final url = await _url();
    if (url == null) return;
    await _player.play(UrlSource(url));
    if (mounted) setState(() => _playing = true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
      onTap: _toggle,
      borderRadius: AppR.r12,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: c.surfaceVariant, borderRadius: AppR.r12),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(_playing ? AppIcons.pause : AppIcons.play, size: 16, color: c.textPrimary),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(widget.title, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textPrimary, fontSize: AppFont.f12)),
          ),
        ]),
      ),
    ),
    );
  }
}

/// Video gönderisi: otomatik başlamaz, dokununca oynar/duraklar.
class _VideoItem extends ConsumerStatefulWidget {
  final String path;
  final VoidCallback? onDoubleTap;
  const _VideoItem({required this.path, this.onDoubleTap});

  @override
  ConsumerState<_VideoItem> createState() => _VideoItemState();
}

class _VideoItemState extends ConsumerState<_VideoItem> {
  VideoPlayerController? _ctl;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final url = await Supabase.instance.client.storage
          .from('posts')
          .createSignedUrl(widget.path, 3600);
      final ctl = VideoPlayerController.networkUrl(Uri.parse(url));
      _ctl = ctl;
      await ctl.initialize();
      ctl.setLooping(true);
      ctl.addListener(() {
        if (mounted) setState(() {});
      });
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _ctl?.dispose();
    super.dispose();
  }

  /// Gönderideki tüm videolar sırayla tam ekran akışta açılır
  void _open() {
    final feed = ref.read(postsFeedProvider).valueOrNull ?? const <Map<String, dynamic>>[];
    final items = <VideoItem>[];
    int start = 0;
    final me = Supabase.instance.client.auth.currentUser?.id;
    for (final post in feed) {
      final likes = ((post['post_likes'] as List?) ?? const []).cast<Map>();
      final liked = likes.any((l) => l['user_id'] == me);
      final profile = (post['profiles'] is Map) ? Map<String, dynamic>.from(post['profiles'] as Map) : <String, dynamic>{};
      final user = (profile['username'] ?? 'kullanici').toString();
      final caption = (post['caption'] ?? '').toString();
      final media = ((post['post_media'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList()
        ..sort((a, b) => (a['position'] as num).compareTo(b['position'] as num));
      for (final m in media) {
        if (m['kind'] != 'video') continue;
        if (m['path'] == widget.path) start = items.length;
        items.add(VideoItem(
          path: m['path'] as String,
          username: user,
          caption: caption,
          postId: post['id'].toString(),
          liked: liked,
        ));
      }
    }
    if (items.isEmpty) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => VideoFeedPage(items: items, initialIndex: start),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    if (_failed) {
      return Container(
        color: c.surfaceVariant,
        child: Center(child: Icon(AppIcons.video, color: c.textSecondary)),
      );
    }
    if (!_ready || _ctl == null) {
      return Container(
        color: c.surfaceVariant,
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final ctl = _ctl!;
    final playing = ctl.value.isPlaying;
    return GestureDetector(
      onTap: _open,
      onDoubleTap: widget.onDoubleTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: ctl.value.size.width,
                height: ctl.value.size.height,
                child: VideoPlayer(ctl),
              ),
            ),
          ),
          Center(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
              child: const Icon(AppIcons.play, color: Colors.white, size: 36),
            ),
          ),
        ],
      ),
    );
  }
}