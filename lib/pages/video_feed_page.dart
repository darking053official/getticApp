// ============================================================
// lib/pages/video_feed_page.dart
// (.txt olarak verildi. Projeye eklerken adını video_feed_page.dart yapın.)
// Tam ekran dikey video akışı (Instagram tarzı): yukarı/aşağı kaydır, dokun
// ile oynat/duraklat, ses aç/kapat, kapat. PC'de ortalanmış dar panel,
// mobilde tam ekran.
// ============================================================

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../core/data_providers.dart';
import '../core/design_tokens.dart';
import '../core/theme.dart';
import '../widgets/desktop_title_bar.dart';

/// Video sesi (oturum boyunca): true = sessiz
final videoMutedProvider = StateProvider<bool>((ref) => false);

/// Arka plan (oturum boyunca): true = videonun bulanık hali, false = siyah
final videoBlurProvider = StateProvider<bool>((ref) => true);

/// Akıştaki bir video
class VideoItem {
  final String path;
  final String username;
  final String caption;
  final String postId;
  final bool liked;
  const VideoItem({
    required this.path,
    required this.username,
    required this.caption,
    required this.postId,
    required this.liked,
  });
}

/// Çift dokunuşta çıkan kalp (kısa animasyon). Her dokunuşta yeni anahtarla yeniden oynar.
class HeartBurst extends StatefulWidget {
  const HeartBurst({super.key});

  @override
  State<HeartBurst> createState() => _HeartBurstState();
}

class _HeartBurstState extends State<HeartBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..forward();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: AnimatedBuilder(
          animation: _ctl,
          builder: (_, __) {
            final t = _ctl.value;
            final scale = t < 0.3 ? 0.4 + (t / 0.3) * 0.9 : 1.3 - ((t - 0.3) / 0.7) * 0.3;
            final opacity = t < 0.6 ? 1.0 : (1 - (t - 0.6) / 0.4).clamp(0.0, 1.0);
            return Opacity(
              opacity: opacity,
              child: Transform.scale(
                scale: scale,
                child: const Icon(AppIcons.heart, color: Colors.white, size: 96),
              ),
            );
          },
        ),
      ),
    );
  }
}

class VideoFeedPage extends ConsumerStatefulWidget {
  final List<VideoItem> items;
  final int initialIndex;
  const VideoFeedPage({super.key, required this.items, this.initialIndex = 0});

  @override
  ConsumerState<VideoFeedPage> createState() => _VideoFeedPageState();
}

class _VideoFeedPageState extends ConsumerState<VideoFeedPage> {
  late final PageController _pages = PageController(initialPage: widget.initialIndex);
  late int _current = widget.initialIndex;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// Bu oturumda beğenilen gönderiler (kalp hemen görünsün diye)
  final Set<String> _likedNow = {};

  /// Çift dokunuşla beğeni (geri alınmaz, Instagram gibi)
  Future<void> _likeAt(int i) async {
    final item = widget.items[i];
    if (item.liked || _likedNow.contains(item.postId)) return;
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (me == null) return;
    setState(() => _likedNow.add(item.postId));
    try {
      await Supabase.instance.client
          .from('post_likes')
          .insert({'post_id': item.postId, 'user_id': me});
      ref.invalidate(postsFeedProvider);
    } catch (_) {
      if (mounted) setState(() => _likedNow.remove(item.postId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final muted = ref.watch(videoMutedProvider);
    final blur = ref.watch(videoBlurProvider);
    final page = PageView.builder(
      controller: _pages,
      scrollDirection: Axis.vertical,
      itemCount: widget.items.length,
      onPageChanged: (i) => setState(() => _current = i),
      itemBuilder: (_, i) => _ReelPage(
        item: widget.items[i],
        isActive: i == _current,
        muted: muted,
        blur: blur,
        liked: widget.items[i].liked || _likedNow.contains(widget.items[i].postId),
        onDoubleLike: () => _likeAt(i),
      ),
    );

    // PC'de ortalanmış dar panel, mobilde tam ekran
    final wide = isDesktopShell;
    final screenH = MediaQuery.of(context).size.height;
    final panelH = screenH * 0.92;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: Center(
              child: wide
                  ? SizedBox(
                      // Tam 9:16 çerçeve (PC)
                      height: panelH,
                      width: panelH * 9 / 16,
                      child: ClipRRect(borderRadius: AppR.r16, child: page),
                    )
                  : page,
            ),
          ),
          // Üst kontroller: kapat ve ses
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            right: 12,
            child: Row(
              children: [
                _circleBtn(AppIcons.x, () => Navigator.of(context).pop()),
                const Spacer(),
                _circleBtn(
                  blur ? AppIcons.layers : AppIcons.square,
                  () => ref.read(videoBlurProvider.notifier).state = !blur,
                ),
                const SizedBox(width: 8),
                _circleBtn(
                  muted ? AppIcons.volumeX : AppIcons.volume2,
                  () => ref.read(videoMutedProvider.notifier).state = !muted,
                ),
              ],
            ),
          ),
          // Sayaç
          Positioned(
            top: MediaQuery.of(context).padding.top + 20,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: Text('${_current + 1}/${widget.items.length}',
                    style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _circleBtn(IconData icon, VoidCallback onTap) => Material(
        color: Colors.black54,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      );
}

/// Tek video sayfası: aktifken oynar, kaydırılınca durur, dokununca oynat/duraklat
class _ReelPage extends StatefulWidget {
  final VideoItem item;
  final bool isActive;
  final bool muted;
  final bool blur;
  final bool liked;
  final VoidCallback onDoubleLike;
  const _ReelPage({
    required this.item,
    required this.isActive,
    required this.muted,
    required this.blur,
    required this.liked,
    required this.onDoubleLike,
  });

  @override
  State<_ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends State<_ReelPage> {
  VideoPlayerController? _ctl;
  bool _ready = false;
  bool _failed = false;
  bool _showIcon = false;
  Key _heartKey = UniqueKey();
  bool _heart = false;
  double _speed = 1.0;
  static const List<double> _speeds = [0.5, 1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final url = await Supabase.instance.client.storage
          .from('posts')
          .createSignedUrl(widget.item.path, 3600);
      final ctl = VideoPlayerController.networkUrl(Uri.parse(url));
      _ctl = ctl;
      await ctl.initialize();
      await ctl.setLooping(true);
      await ctl.setVolume(widget.muted ? 0 : 1);
      if (!mounted) return;
      setState(() => _ready = true);
      if (widget.isActive) ctl.play();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void didUpdateWidget(covariant _ReelPage old) {
    super.didUpdateWidget(old);
    final ctl = _ctl;
    if (ctl == null || !_ready) return;
    if (widget.isActive != old.isActive) {
      widget.isActive ? ctl.play() : ctl.pause();
    }
    if (widget.muted != old.muted) {
      ctl.setVolume(widget.muted ? 0 : 1);
    }
  }

  @override
  void dispose() {
    _ctl?.dispose();
    super.dispose();
  }

  void _seekBy(int seconds) {
    final ctl = _ctl;
    if (ctl == null || !_ready) return;
    final dur = ctl.value.duration;
    var target = ctl.value.position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (target > dur) target = dur;
    ctl.seekTo(target);
  }

  void _cycleSpeed() {
    final ctl = _ctl;
    if (ctl == null || !_ready) return;
    final i = _speeds.indexOf(_speed);
    _speed = _speeds[(i + 1) % _speeds.length];
    ctl.setPlaybackSpeed(_speed);
    setState(() {});
  }

  String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inMinutes)}:${two(d.inSeconds % 60)}';
  }

  Widget _controls(AppColors c, VideoPlayerController ctl) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: ctl,
      builder: (_, v, __) {
        final durMs = v.duration.inMilliseconds;
        final posMs = v.position.inMilliseconds.clamp(0, durMs == 0 ? 0 : durMs);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                activeTrackColor: Colors.white,
                inactiveTrackColor: Colors.white30,
                thumbColor: Colors.white,
              ),
              child: Slider(
                value: durMs == 0 ? 0 : posMs / durMs,
                onChanged: durMs == 0
                    ? null
                    : (x) => ctl.seekTo(Duration(milliseconds: (x * durMs).round())),
              ),
            ),
            Row(
              children: [
                Text('${_fmt(v.position)} / ${_fmt(v.duration)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
                const Spacer(),
                _pill(AppIcons.rewind, () => _seekBy(-10)),
                const SizedBox(width: 6),
                _pill(AppIcons.fastForward, () => _seekBy(10)),
                const SizedBox(width: 6),
                _pillText('${_speed}x', _cycleSpeed),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _pill(IconData icon, VoidCallback onTap) => Material(
        color: Colors.black54,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(8), child: Icon(icon, color: Colors.white, size: 18)),
        ),
      );

  Widget _pillText(String text, VoidCallback onTap) => Material(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
          ),
        ),
      );

  /// Çift dokunuş: kalp animasyonu + beğeni
  void _doubleTap() {
    setState(() {
      _heart = true;
      _heartKey = UniqueKey();
    });
    widget.onDoubleLike();
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _heart = false);
    });
  }

  void _togglePlay() {
    final ctl = _ctl;
    if (ctl == null || !_ready) return;
    ctl.value.isPlaying ? ctl.pause() : ctl.play();
    setState(() => _showIcon = true);
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => _showIcon = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    if (_failed) {
      return Container(
        color: Colors.black,
        child: Center(child: Icon(AppIcons.video, color: c.textSecondary, size: 40)),
      );
    }
    if (!_ready || _ctl == null) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final ctl = _ctl!;
    final playing = ctl.value.isPlaying;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _togglePlay,
      onDoubleTap: _doubleTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Arka plan: aynı videonun bulanık hali; ön plan: videonun tamamı
          ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (widget.blur) ...[
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: ctl.value.size.width,
                        height: ctl.value.size.height,
                        child: VideoPlayer(ctl),
                      ),
                    ),
                  ),
                  Container(color: Colors.black38),
                ] else
                  const ColoredBox(color: Colors.black),
                FittedBox(
                  fit: BoxFit.contain,
                  child: SizedBox(
                    width: ctl.value.size.width,
                    height: ctl.value.size.height,
                    child: VideoPlayer(ctl),
                  ),
                ),
              ],
            ),
          ),
          // Oynat/duraklat simgesi (kısa süre)
          Center(
            child: AnimatedOpacity(
              opacity: _showIcon || !playing ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                child: Icon(playing ? AppIcons.play : AppIcons.pause, color: Colors.white, size: 34),
              ),
            ),
          ),
          if (_heart) HeartBurst(key: _heartKey),
          // Alt kontroller: zaman çubuğu, ileri/geri sarma, hız
          Positioned(
            left: 12,
            right: 12,
            bottom: 12 + MediaQuery.of(context).padding.bottom,
            child: _controls(c, ctl),
          ),
          // Alt: kullanıcı adı ve açıklama (kontrollerin üstünde)
          Positioned(
            left: 16,
            right: 16,
            bottom: 96 + MediaQuery.of(context).padding.bottom,
            child: IgnorePointer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('@${widget.item.username}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  if (widget.item.caption.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(widget.item.caption,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, height: 1.35)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}