// ============================================================
// lib/pages/post_composer_page.dart
// (.txt olarak verildi. Projeye eklerken adını post_composer_page.dart yapın.)
// Yeni gönderi: açıklama, en fazla 5 fotoğraf/video, isteğe bağlı ses
// (cihazdan dosya ya da Audius kataloğu).
// ============================================================

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../core/data_providers.dart';
import '../core/design_tokens.dart';
import '../core/theme.dart';
import '../services/media_picker.dart';
import 'stories_tab.dart' show MusicSelection, pickMusicTrack;

const int kMaxPostMedia = 5;
const int kMaxImageBytes = 15 * 1024 * 1024;
const int kMaxVideoBytes = 50 * 1024 * 1024;
const Duration kMaxVideoDuration = Duration(minutes: 3);

class PostComposerPage extends ConsumerStatefulWidget {
  const PostComposerPage({super.key});

  @override
  ConsumerState<PostComposerPage> createState() => _PostComposerPageState();
}

class _PostComposerPageState extends ConsumerState<PostComposerPage> {
  final _caption = TextEditingController();
  final List<File> _media = [];
  File? _deviceAudio;
  String? _deviceAudioTitle;
  MusicSelection? _catalogTrack;
  bool _busy = false;
  // Kimler görsün: 'friends' (arkadaşlarım) ya da 'selected' (seçtiğim kişiler)
  String _visibility = 'friends';
  final Set<String> _audience = {};

  SupabaseClient get _sb => Supabase.instance.client;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? Theme.of(context).colorScheme.error : null,
    ));
  }

  bool get _hasAudio => _deviceAudio != null || _catalogTrack != null;

  Future<void> _addPhotos() async {
    final left = kMaxPostMedia - _media.length;
    if (left <= 0) return _snack('En fazla $kMaxPostMedia medya ekleyebilirsiniz');
    // pickMultiImage kalan kotayla sınırlanır
    final files = (await MediaPicker.pickMultiImage()).take(left);
    for (final f in files) {
      if (await f.length() > kMaxImageBytes) {
        _snack('Fotoğraf 15 MB sınırını aşıyor', error: true);
        continue;
      }
      if (_media.length < kMaxPostMedia) _media.add(f);
    }
    if (mounted) setState(() {});
  }

  Future<void> _addVideo() async {
    if (_media.length >= kMaxPostMedia) {
      return _snack('En fazla $kMaxPostMedia medya ekleyebilirsiniz');
    }
    final f = await MediaPicker.pickVideo();
    if (f == null) return;
    if (await f.length() > kMaxVideoBytes) {
      return _snack('Video 50 MB sınırını aşıyor', error: true);
    }
    // Süre kontrolü: en fazla 3 dakika
    final probe = VideoPlayerController.file(f);
    try {
      await probe.initialize();
      final d = probe.value.duration;
      if (d > kMaxVideoDuration) {
        return _snack('Video en fazla 3 dakika olabilir', error: true);
      }
    } catch (_) {
      return _snack('Video okunamadı', error: true);
    } finally {
      await probe.dispose();
    }
    if (mounted) setState(() => _media.add(f));
  }

  Future<void> _pickDeviceAudio() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.audio);
    final path = res?.files.single.path;
    if (path == null) return;
    final name = res!.files.single.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    setState(() {
      _deviceAudio = File(path);
      _deviceAudioTitle = name.isEmpty ? 'Ses' : name;
      _catalogTrack = null;
    });
  }

  Future<void> _pickCatalogAudio() async {
    final sel = await pickMusicTrack(context);
    if (sel == null || !mounted) return;
    setState(() {
      _catalogTrack = sel;
      _deviceAudio = null;
      _deviceAudioTitle = null;
    });
  }

  void _clearAudio() => setState(() {
        _deviceAudio = null;
        _deviceAudioTitle = null;
        _catalogTrack = null;
      });

  String _mime(String path) {
    final p = path.toLowerCase();
    if (p.endsWith('.png')) return 'image/png';
    if (p.endsWith('.webp')) return 'image/webp';
    if (p.endsWith('.gif')) return 'image/gif';
    if (p.endsWith('.jpg') || p.endsWith('.jpeg')) return 'image/jpeg';
    if (p.endsWith('.mov')) return 'video/quicktime';
    if (p.endsWith('.mp4')) return 'video/mp4';
    if (p.endsWith('.mp3')) return 'audio/mpeg';
    if (p.endsWith('.wav')) return 'audio/wav';
    if (p.endsWith('.aac')) return 'audio/aac';
    return 'application/octet-stream';
  }

  String _ext(String path) {
    final dot = path.lastIndexOf('.');
    return dot >= 0 ? path.substring(dot + 1).toLowerCase() : 'bin';
  }

  bool _isVideo(File f) => _mime(f.path).startsWith('video/');

  Future<void> _publish() async {
    final caption = _caption.text.trim();
    if (caption.isEmpty && _media.isEmpty && !_hasAudio) {
      return _snack('Açıklama, medya ya da ses ekleyin', error: true);
    }
    if (_visibility == 'selected' && _audience.isEmpty) {
      return _snack('En az bir kişi seçin', error: true);
    }
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return _snack('Oturum bulunamadı', error: true);

    setState(() => _busy = true);
    String? postId;
    try {
      // 1) Gönderi kaydı (katalog sesi doğrudan yazılır)
      final catalogPath = _catalogTrack != null ? 'audius:${_catalogTrack!.id}' : null;
      final row = await _sb
          .from('posts')
          .insert({
            'author_id': uid,
            'caption': caption.isEmpty ? null : caption,
            'audio_title': _catalogTrack?.title ?? _deviceAudioTitle,
            'audio_path': catalogPath,
            'visibility': _visibility,
          })
          .select('id')
          .single();
      postId = row['id'].toString();

      // 2) Medya yükleme
      for (var i = 0; i < _media.length; i++) {
        final f = _media[i];
        final path = '$uid/$postId/$i.${_ext(f.path)}';
        await _sb.storage.from('posts').upload(path, f,
            fileOptions: FileOptions(contentType: _mime(f.path)));
        await _sb.from('post_media').insert({
          'post_id': postId,
          'path': path,
          'kind': _isVideo(f) ? 'video' : 'image',
          'position': i,
        });
      }

      // 2b) Seçili kişiler (yalnızca "seçtiğim kişiler" modunda)
      if (_visibility == 'selected' && _audience.isNotEmpty) {
        await _sb.from('post_audience').insert([
          for (final id in _audience) {'post_id': postId, 'user_id': id},
        ]);
      }

      // 3) Cihazdan seçilen ses dosyası
      if (_deviceAudio != null) {
        final path = '$uid/$postId/audio.${_ext(_deviceAudio!.path)}';
        await _sb.storage.from('posts').upload(path, _deviceAudio!,
            fileOptions: FileOptions(contentType: _mime(_deviceAudio!.path)));
        await _sb.from('posts').update({'audio_path': path}).eq('id', postId);
      }

      ref.invalidate(postsFeedProvider);
      if (mounted) {
        Navigator.of(context).pop();
        _snack('Gönderi paylaşıldı');
      }
    } catch (e) {
      // Yarım kalan gönderiyi temizle
      if (postId != null) {
        try {
          await _sb.from('posts').delete().eq('id', postId);
        } catch (_) {}
      }
      _snack('Paylaşılamadı: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        title: const Text('Yeni gönderi'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _publish,
            child: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text('Paylaş', style: TextStyle(color: c.primary, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(AppSpace.s16),
            children: [
              TextField(
                controller: _caption,
                maxLength: 2200,
                maxLines: 6,
                minLines: 3,
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Bir şeyler yaz…',
                  hintStyle: TextStyle(color: c.textHint),
                  filled: true,
                  fillColor: c.surface,
                  border: OutlineInputBorder(borderRadius: AppR.r16, borderSide: BorderSide(color: c.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: AppR.r16, borderSide: BorderSide(color: c.border)),
                ),
              ),
              const SizedBox(height: AppSpace.s12),

              // Medya
              Text('MEDYA (EN FAZLA $kMaxPostMedia)',
                  style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700)),
              const SizedBox(height: AppSpace.s8),
              Wrap(spacing: AppSpace.s8, runSpacing: AppSpace.s8, children: [
                for (var i = 0; i < _media.length; i++) _thumb(c, i),
                if (_media.length < kMaxPostMedia) ...[
                  _addBtn(c, AppIcons.image, 'Fotoğraf', _addPhotos),
                  _addBtn(c, AppIcons.video, 'Video', _addVideo),
                ],
              ]),
              const SizedBox(height: AppSpace.s18),

              // Kimler görsün
              Text('KİMLER GÖRSÜN',
                  style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700)),
              const SizedBox(height: AppSpace.s8),
              RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                value: 'friends',
                groupValue: _visibility,
                onChanged: _busy ? null : (v) => setState(() => _visibility = v!),
                title: Text('Arkadaşlarım', style: TextStyle(color: c.textPrimary)),
                subtitle: Text('Tüm arkadaşlarınız görür', style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                activeColor: c.primary,
              ),
              RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                value: 'selected',
                groupValue: _visibility,
                onChanged: _busy ? null : (v) => setState(() => _visibility = v!),
                title: Text('Seçtiğim kişiler', style: TextStyle(color: c.textPrimary)),
                subtitle: Text('Yalnızca seçtiğiniz kişiler görür', style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
                activeColor: c.primary,
              ),
              if (_visibility == 'selected') _audiencePicker(c),
              const SizedBox(height: AppSpace.s18),

              // Ses
              Text('SES',
                  style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11, fontWeight: FontWeight.w700)),
              const SizedBox(height: AppSpace.s8),
              if (_hasAudio)
                Container(
                  padding: const EdgeInsets.all(AppSpace.s12),
                  decoration: BoxDecoration(color: c.surface, borderRadius: AppR.r16,
                      border: Border.all(color: c.border)),
                  child: Row(children: [
                    Icon(AppIcons.music, color: c.textPrimary, size: 18),
                    const SizedBox(width: AppSpace.s8),
                    Expanded(
                      child: Text(
                        _catalogTrack?.title ?? _deviceAudioTitle ?? 'Ses',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textPrimary),
                      ),
                    ),
                    IconButton(onPressed: _clearAudio, icon: Icon(AppIcons.x, color: c.textSecondary)),
                  ]),
                )
              else
                Row(children: [
                  Expanded(child: _audioBtn(c, AppIcons.folder, 'Cihazdan ses', _pickDeviceAudio)),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(child: _audioBtn(c, AppIcons.music, 'Kataloktan müzik', _pickCatalogAudio)),
                ]),
              const SizedBox(height: AppSpace.s12),
              Text(
                'Cihazdan seçilen dosyaların telif hakkı size aittir. Kataloğun lisanslı parçalarını kullanın.',
                style: TextStyle(color: c.textHint, fontSize: AppFont.f11, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Arkadaş listesinden onay kutularıyla kişi seçimi
  Widget _audiencePicker(AppColors c) {
    return Consumer(builder: (context, ref, _) {
      final friends = ref.watch(myFriendsProvider);
      return friends.when(
        loading: () => const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
        error: (e, _) => Text('Arkadaşlar yüklenemedi', style: TextStyle(color: c.danger)),
        data: (list) {
          if (list.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Önce arkadaş eklemeniz gerekiyor.', style: TextStyle(color: c.textSecondary)),
            );
          }
          return Column(
            children: [
              for (final f in list)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: c.primary,
                  value: _audience.contains(f['id']?.toString()),
                  onChanged: _busy
                      ? null
                      : (v) => setState(() {
                            final id = f['id']?.toString();
                            if (id == null) return;
                            v == true ? _audience.add(id) : _audience.remove(id);
                          }),
                  title: Text((f['username'] ?? '').toString(), style: TextStyle(color: c.textPrimary)),
                ),
            ],
          );
        },
      );
    });
  }

  Widget _thumb(AppColors c, int i) {
    final f = _media[i];
    final video = _isVideo(f);
    return Stack(children: [
      ClipRRect(
        borderRadius: AppR.r12,
        child: Container(
          width: 96, height: 96, color: c.surfaceVariant,
          child: video
              ? Center(child: Icon(AppIcons.play, color: c.textPrimary))
              : Image.file(f, fit: BoxFit.cover),
        ),
      ),
      Positioned(
        right: 2, top: 2,
        child: GestureDetector(
          onTap: () => setState(() => _media.removeAt(i)),
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
            child: const Icon(Icons.close, size: 14, color: Colors.white),
          ),
        ),
      ),
    ]);
  }

  Widget _addBtn(AppColors c, IconData icon, String label, VoidCallback onTap) => InkWell(
        onTap: _busy ? null : onTap,
        borderRadius: AppR.r12,
        child: Container(
          width: 96, height: 96,
          decoration: BoxDecoration(color: c.surface, borderRadius: AppR.r12,
              border: Border.all(color: c.border)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: c.textPrimary),
            const SizedBox(height: 6),
            Text(label, style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
          ]),
        ),
      );

  Widget _audioBtn(AppColors c, IconData icon, String label, VoidCallback onTap) => OutlinedButton.icon(
        onPressed: _busy ? null : onTap,
        icon: Icon(icon, size: 18, color: c.textPrimary),
        label: Text(label, style: TextStyle(color: c.textPrimary)),
      );
}