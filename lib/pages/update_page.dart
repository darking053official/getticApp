// ============================================================
// lib/pages/update_page.dart
// (.txt olarak verildi. Projeye eklerken adını update_page.dart yapın.)
// Tam ekran güncelleme: yeni sürüm bilgisi, ilerleme çubuğu, iptal, kurulum.
// ============================================================

import 'package:flutter/material.dart';

import '../core/design_tokens.dart';
import '../core/theme.dart';
import '../services/update_service.dart';
import '../widgets/app_toast.dart';

class UpdatePage extends StatefulWidget {
  final UpdateInfo info;
  const UpdatePage({super.key, required this.info});

  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

enum _Phase { ready, downloading, installing, failed }

class _UpdatePageState extends State<UpdatePage> {
  _Phase _phase = _Phase.ready;
  double _progress = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Güncellemeden hemen önce, bu sürüm için bir kez değişiklik listesini göster
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowChangelog());
  }

  Future<void> _maybeShowChangelog() async {
    if (widget.info.changelog.isEmpty) return;
    final seen = await UpdateService.instance.changelogSeen(widget.info.version);
    if (seen || !mounted) return;
    await UpdateService.instance.markChangelogSeen(widget.info.version);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _ChangelogDialog(info: widget.info),
    );
  }

  Future<void> _start() async {
    setState(() {
      _phase = _Phase.downloading;
      _progress = 0;
      _error = null;
    });
    try {
      final file = await UpdateService.instance.download(widget.info, (p) {
        if (mounted) setState(() => _progress = p);
      });
      if (!mounted) return;
      if (file == null) {
        // İptal edildi
        setState(() => _phase = _Phase.ready);
        return;
      }
      setState(() => _phase = _Phase.installing);
      await UpdateService.instance.install(file);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _cancel() {
    UpdateService.instance.cancel();
    if (mounted) {
      setState(() => _phase = _Phase.ready);
      AppToast.show(context, 'Güncelleme iptal edildi');
    }
  }

  bool get _busy => _phase == _Phase.downloading || _phase == _Phase.installing;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final percent = (_progress * 100).round();

    return PopScope(
      canPop: !_busy && (!widget.info.mandatory || _phase == _Phase.failed),
      child: Scaffold(
        backgroundColor: c.background,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(AppIcons.download, size: 72, color: c.primary),
                    const SizedBox(height: AppSpace.s20),
                    Text(
                      'Yeni sürüm hazır',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: AppFont.f24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpace.s6),
                    Text(
                      'Sürüm ${widget.info.version}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.textSecondary, fontSize: AppFont.f15),
                    ),
                    if (widget.info.notes.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.s16),
                      Container(
                        padding: const EdgeInsets.all(AppSpace.s16),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: AppR.r16,
                          border: Border.all(color: c.border),
                        ),
                        child: Text(
                          widget.info.notes,
                          style: TextStyle(color: c.textPrimary, height: 1.5),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpace.s32),

                    if (_phase == _Phase.downloading) ...[
                      Row(
                        children: [
                          Text('İndiriliyor', style: TextStyle(color: c.textSecondary)),
                          const Spacer(),
                          Text('%$percent',
                              style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: AppSpace.s8),
                      ClipRRect(
                        borderRadius: AppR.r6,
                        child: LinearProgressIndicator(
                          value: _progress > 0 ? _progress : null,
                          minHeight: 10,
                          backgroundColor: c.surfaceVariant,
                          color: c.primary,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s20),
                      OutlinedButton(
                        onPressed: _cancel,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          side: BorderSide(color: c.border),
                        ),
                        child: Text('İptal', style: TextStyle(color: c.textPrimary)),
                      ),
                    ] else if (_phase == _Phase.installing) ...[
                      const LinearProgressIndicator(minHeight: 10),
                      const SizedBox(height: AppSpace.s12),
                      Text('Kurulum başlatılıyor...',
                          textAlign: TextAlign.center, style: TextStyle(color: c.textSecondary)),
                    ] else ...[
                      if (_phase == _Phase.failed && _error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(AppSpace.s12),
                          decoration: BoxDecoration(
                            color: c.danger.withOpacity(0.12),
                            borderRadius: AppR.r12,
                          ),
                          child: Text(_error!, style: TextStyle(color: c.danger, height: 1.4)),
                        ),
                        const SizedBox(height: AppSpace.s16),
                      ],
                      SizedBox(
                        height: 52,
                        child: ElevatedButton(
                          onPressed: _start,
                          child: Text(
                            _phase == _Phase.failed ? 'Tekrar dene' : 'Şimdi güncelle',
                            style: const TextStyle(fontSize: AppFont.f16, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      if (!widget.info.mandatory) ...[
                        const SizedBox(height: AppSpace.s8),
                        TextButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          child: Text('Daha sonra', style: TextStyle(color: c.textSecondary)),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sürüm değişiklik listesi: kaydırılabilir; yeni, değişen ve silinen maddeler
class _ChangelogDialog extends StatelessWidget {
  final UpdateInfo info;
  const _ChangelogDialog({required this.info});

  static const _sections = [
    ('yeni', 'Yeni', AppIcons.circlePlus),
    ('değişen', 'Değişen', AppIcons.refreshCw),
    ('silinen', 'Silinen', AppIcons.minus),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final blocks = <Widget>[];
    for (final (key, title, icon) in _sections) {
      final items = info.changelog[key] ?? const <String>[];
      if (items.isEmpty) continue;
      blocks.add(Padding(
        padding: const EdgeInsets.only(top: AppSpace.s12, bottom: AppSpace.s6),
        child: Row(
          children: [
            Icon(icon, size: 16, color: c.textSecondary),
            const SizedBox(width: AppSpace.s8),
            Text(title.toUpperCase(),
                style: TextStyle(color: c.textSecondary, fontSize: AppFont.f11,
                    fontWeight: FontWeight.w700, letterSpacing: 1.1)),
          ],
        ),
      ));
      for (final item in items) {
        blocks.add(Padding(
          padding: const EdgeInsets.only(left: AppSpace.s24, bottom: AppSpace.s6),
          child: Text('• $item',
              style: TextStyle(color: c.textPrimary, fontSize: AppFont.f14, height: 1.4)),
        ));
      }
    }
    if (blocks.isEmpty && info.notes.isNotEmpty) {
      blocks.add(Text(info.notes, style: TextStyle(color: c.textPrimary, height: 1.5)));
    }

    return AlertDialog(
      backgroundColor: c.surface,
      title: Text('Sürüm ${info.version} neler değişti?',
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w800)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 380, maxWidth: 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: blocks,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Tamam', style: TextStyle(color: c.primary, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}