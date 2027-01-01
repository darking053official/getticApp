// ============================================================
// lib/pages/video_trim_page.dart
// (.txt olarak verildi. Projeye eklerken adını video_trim_page.dart yapın.)
// Hikaye videosu kırpma: başlangıç ve bitiş seçilir. Dosya değişmez, yalnızca
// oynatılacak aralık kaydedilir (sunucuda set_story_trim ile).
// Linux'ta video oynatıcı desteklenmediği için bu sayfa açılmaz.
// Paket: video_player
// ============================================================

import '../widgets/app_loader.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../core/theme.dart';
import '../core/design_tokens.dart';

const int kMinTrimMs = 1000;

class VideoTrimPage extends StatefulWidget {
  final File file;
  final int durationMs;
  final int initialStartMs;
  final int initialEndMs;

  const VideoTrimPage({
    super.key,
    required this.file,
    required this.durationMs,
    required this.initialStartMs,
    required this.initialEndMs,
  });

  @override
  State<VideoTrimPage> createState() => _VideoTrimPageState();
}

class _VideoTrimPageState extends State<VideoTrimPage> {
  VideoPlayerController? _v;
  late RangeValues _range; // saniye cinsinden
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _range = RangeValues(
      widget.initialStartMs / 1000,
      widget.initialEndMs / 1000,
    );
    _init();
  }

  Future<void> _init() async {
    try {
      final v = VideoPlayerController.file(widget.file);
      await v.initialize();
      v.addListener(_loopInRange);
      await v.setVolume(0);
      if (!mounted) {
        await v.dispose();
        return;
      }
      _v = v;
      await v.seekTo(Duration(milliseconds: (_range.start * 1000).round()));
      await v.play();
      setState(() => _ready = true);
    } catch (e) {
      if (mounted) setState(() => _error = 'Video açılamadı: $e');
    }
  }

  /// Seçilen aralığın sonuna gelince başa sarar
  void _loopInRange() {
    final v = _v;
    if (v == null || !v.value.isInitialized) return;
    final pos = v.value.position.inMilliseconds;
    if (pos >= (_range.end * 1000).round() - 50) {
      v.seekTo(Duration(milliseconds: (_range.start * 1000).round()));
    }
  }

  @override
  void dispose() {
    _v?.removeListener(_loopInRange);
    _v?.dispose();
    super.dispose();
  }

  Future<void> _onChanged(RangeValues r) async {
    // Minimum uzunluk: 1 saniye
    if (r.end - r.start < kMinTrimMs / 1000) return;
    final startChanged = r.start != _range.start;
    setState(() => _range = r);
    if (startChanged) {
      await _v?.seekTo(Duration(milliseconds: (r.start * 1000).round()));
    }
  }

  String _fmt(double sec) {
    final s = sec.round();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final totalSec = widget.durationMs / 1000;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Videoyu kırp'),
        actions: [
          TextButton(
            onPressed: !_ready
                ? null
                : () => Navigator.pop(context, [
                      (_range.start * 1000).round(),
                      (_range.end * 1000).round(),
                    ]),
            child: Text('Bitti', style: TextStyle(color: c.primary, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(AppSpace.s24), child: Text(_error!, style: TextStyle(color: c.danger))))
          : !_ready || _v == null
              ? const Center(child: AppLoader())
              : Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: _v!.value.aspectRatio == 0 ? 9 / 16 : _v!.value.aspectRatio,
                          child: VideoPlayer(_v!),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Seçilen: ${_fmt(_range.start)} – ${_fmt(_range.end)}  (${(_range.end - _range.start).round()} sn)',
                            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13),
                          ),
                          RangeSlider(
                            values: _range,
                            min: 0,
                            max: totalSec,
                            activeColor: c.primary,
                            onChanged: _onChanged,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}
