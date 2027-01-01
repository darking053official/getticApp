// ============================================================
// lib/pages/conversation_gallery_page.dart
// (.txt olarak verildi. Projeye eklerken adını conversation_gallery_page.dart yapın.)
// Sohbet medya galerisi: sohbetteki fotoğraf ve videolar ızgarada.
// Şifreli medya sohbet ekranındaki gibi çözülür. Dokununca tam ekran açılır.
// ============================================================

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/design_tokens.dart';
import '../core/theme.dart';
import '../models/message.dart';
import '../services/e2ee_media.dart';
import '../services/supabase_service.dart';

const String _kGalleryBucket = 'chat-media';

/// Bir medya mesajının görüntülenecek yerel ya da imzalı adresi
Future<String?> _galleryUrl(Message m) async {
  final path = m.mediaUrl;
  if (path == null) return null;
  final secret = m.mediaSecret;
  try {
    if (secret != null) {
      return await E2eeMedia.instance.localPath(
        convId: m.conversationId,
        storagePath: path,
        secret: secret,
        fileName: (secret['name'] ?? '').toString(),
      );
    }
    if (path.startsWith('http')) return path;
    return await Supabase.instance.client.storage
        .from(_kGalleryBucket)
        .createSignedUrl(path, 3600);
  } catch (_) {
    return null;
  }
}

class ConversationGalleryPage extends StatefulWidget {
  final String conversationId;
  /// Sohbet ekranında zaten yüklü mesajlar (açılışta hemen gösterilir)
  final List<Message> items;
  const ConversationGalleryPage({super.key, required this.conversationId, required this.items});

  @override
  State<ConversationGalleryPage> createState() => _ConversationGalleryPageState();
}

class _ConversationGalleryPageState extends State<ConversationGalleryPage> {
  static const int _pageSize = 100;
  static const int _maxPages = 30; // en fazla 3000 mesaj taranır

  late final Map<String, Message> _byId = {for (final m in widget.items) m.id: m};
  bool _loadingMore = true;
  int _pages = 0;

  @override
  void initState() {
    super.initState();
    _loadOlder();
  }

  /// Geriye doğru sayfa sayfa eski mesajları çeker, medya olanları ekler
  Future<void> _loadOlder() async {
    final svc = SupabaseService();
    while (mounted && _pages < _maxPages) {
      final oldest = _byId.values.isEmpty
          ? DateTime.now()
          : _byId.values.map((m) => m.createdAt).reduce((x, y) => x.isBefore(y) ? x : y);
      final page = await svc.getOlderMessagesDecrypted(widget.conversationId, oldest, limit: _pageSize);
      _pages++;
      if (!mounted) return;
      setState(() {
        for (final m in page) {
          _byId[m.id] = m;
        }
      });
      if (page.length < _pageSize) break; // daha eski mesaj yok
    }
    if (mounted) setState(() => _loadingMore = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final media = _byId.values
        .where((m) => !m.isDeleted && m.mediaUrl != null && (m.type == 'image' || m.type == 'video'))
        .toList()
      ..sort((x, y) => y.createdAt.compareTo(x.createdAt)); // en yeni en üstte

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        title: Text(_loadingMore ? 'Medya (${media.length}) · yükleniyor' : 'Medya (${media.length})'),
      ),
      body: media.isEmpty
          ? Center(
              child: _loadingMore
                  ? const CircularProgressIndicator(strokeWidth: 2)
                  : Text('Bu sohbette henüz medya yok', style: TextStyle(color: c.textSecondary)),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(AppSpace.s8),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 120,
                crossAxisSpacing: 4,
                mainAxisSpacing: 4,
              ),
              itemCount: media.length,
              itemBuilder: (_, i) => _GalleryTile(message: media[i], all: media, index: i),
            ),
    );
  }
}

class _GalleryTile extends StatelessWidget {
  final Message message;
  final List<Message> all;
  final int index;
  const _GalleryTile({required this.message, required this.all, required this.index});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isVideo = message.type == 'video';
    return FutureBuilder<String?>(
      future: _galleryUrl(message),
      builder: (context, snap) {
        final url = snap.data;
        return InkWell(
          onTap: url == null
              ? null
              : () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => _GalleryViewer(all: all, index: index),
                  )),
          child: Container(
            color: c.surfaceVariant,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (url == null)
                  const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
                else if (!isVideo && url.startsWith('http'))
                  Image.network(url, fit: BoxFit.cover)
                else if (!isVideo)
                  Image.file(File(url), fit: BoxFit.cover)
                else
                  Center(child: Icon(AppIcons.play, color: c.textPrimary)),
                if (isVideo && url != null)
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Icon(AppIcons.video, size: 14, color: Colors.white),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Tam ekran: fotoğraflar için kaydırarak gezinme. Videolar sohbette açılır.
class _GalleryViewer extends StatefulWidget {
  final List<Message> all;
  final int index;
  const _GalleryViewer({required this.all, required this.index});

  @override
  State<_GalleryViewer> createState() => _GalleryViewerState();
}

class _GalleryViewerState extends State<_GalleryViewer> {
  late final PageController _ctl = PageController(initialPage: widget.index);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, elevation: 0, foregroundColor: c.textPrimary),
      body: PageView.builder(
        controller: _ctl,
        itemCount: widget.all.length,
        itemBuilder: (_, i) {
          final m = widget.all[i];
          if (m.type == 'video') {
            return Center(
              child: Text('Videoyu sohbette açabilirsiniz',
                  style: TextStyle(color: c.textSecondary)),
            );
          }
          return FutureBuilder<String?>(
            future: _galleryUrl(m),
            builder: (_, snap) {
              final url = snap.data;
              if (url == null) {
                return const Center(child: CircularProgressIndicator(strokeWidth: 2));
              }
              return InteractiveViewer(
                child: Center(
                  child: url.startsWith('http')
                      ? Image.network(url, fit: BoxFit.contain)
                      : Image.file(File(url), fit: BoxFit.contain),
                ),
              );
            },
          );
        },
      ),
    );
  }
}