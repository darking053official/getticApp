// ============================================================
// lib/widgets/app_loader.dart
// (.txt olarak verildi. Projeye eklerken adını app_loader.dart yapın.)
// Yükleme animasyonu: assets/loading.webm sürekli döngüde oynar.
// Video oynatılamazsa (desteklenmeyen platform/dosya yok) dönen daire gösterilir.
// Gerekli: pubspec.yaml içinde video_player ve assets/loading.webm tanımı.
// ============================================================

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../core/theme.dart';

class AppLoader extends StatefulWidget {
  final double size;
  const AppLoader({super.key, this.size = 120});

  @override
  State<AppLoader> createState() => _AppLoaderState();
}

class _AppLoaderState extends State<AppLoader> {
  VideoPlayerController? _c;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    try {
      final c = VideoPlayerController.asset('assets/loading.webm');
      _c = c;
      c.setLooping(true);
      c.setVolume(0);
      c.initialize().then((_) {
        if (!mounted) return;
        c.play();
        setState(() => _ready = true);
      }).catchError((_) {
        if (mounted) setState(() => _failed = true);
      });
    } catch (_) {
      _failed = true;
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final ctl = _c;
    if (_failed || ctl == null || !_ready) {
      // Video hazır olana ya da hata olana kadar dönen daire
      return SizedBox(
        width: widget.size * 0.3,
        height: widget.size * 0.3,
        child: CircularProgressIndicator(color: c.primary, strokeWidth: 3),
      );
    }
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: ctl.value.size.width,
          height: ctl.value.size.height,
          child: VideoPlayer(ctl),
        ),
      ),
    );
  }
}
