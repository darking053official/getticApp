// ============================================================
// lib/pages/qr_login_pc_page.dart
// (.txt olarak verildi. Projeye eklerken adını qr_login_pc_page.dart yapın.)
// PC ekranı: QR kodu gösterir, telefondan onay gelince oturum açar.
// Paket: qr_flutter
// ============================================================

import '../widgets/app_loader.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/theme.dart';
import '../services/qr_login_service.dart';
import '../core/design_tokens.dart';

class QrLoginPcPage extends StatefulWidget {
  const QrLoginPcPage({super.key});

  @override
  State<QrLoginPcPage> createState() => _QrLoginPcPageState();
}

class _QrLoginPcPageState extends State<QrLoginPcPage> {
  QrLoginTicket? _ticket;
  String _message = 'QR kodu hazırlanıyor...';
  Timer? _poll;
  Timer? _tick;
  Duration _left = Duration.zero;
  bool _done = false;
  bool _pairing = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    _poll?.cancel();
    _tick?.cancel();
    setState(() {
      _done = false;
      _ticket = null;
      _message = 'QR kodu hazırlanıyor...';
    });
    try {
      final t = await QrLoginService.instance.createTicket();
      if (!mounted) return;
      setState(() {
        _ticket = t;
        _message = 'Telefonunuzdaki Gettic ile bu kodu tarayın.';
      });
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _left = t.expiresAt.difference(DateTime.now()));
        if (_left.isNegative) _expire();
      });
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _check(t));
    } catch (e) {
      if (!mounted) return;
      setState(() => _message = 'Hata: $e');
    }
  }

  Future<void> _check(QrLoginTicket t) async {
    if (_done) return;
    try {
      final r = await QrLoginService.instance.poll(t.id, t.nonce);
      if (!mounted || _done) return;
      switch (r.status) {
        case 'approved':
          _done = true;
          _poll?.cancel();
          _tick?.cancel();
          setState(() {
            _pairing = true;
            _message = 'Eşleştiriliyor...';
          });
          try {
            await QrLoginService.instance.completeLogin(r.tokenHash!);
            if (mounted) Navigator.of(context).maybePop(true);
          } catch (_) {
            if (!mounted) return;
            setState(() => _pairing = false);
            _start(); // eşleştirme başarısızsa yeni kod
          }
          break;
        case 'expired':
        case 'used':
          _expire();
          break;
        default:
          break; // pending: beklemeye devam
      }
    } catch (_) {
      // Geçici ağ hatalarında denemeye devam et
    }
  }

  void _expire() {
    if (_done) return;
    _poll?.cancel();
    _tick?.cancel();
    if (!mounted) return;
    setState(() {
      _done = true;
      _message = 'Kodun süresi doldu.';
    });
  }

  /// Eşleştirme sırasında altta dolan ilerleme çubuğu
  Widget _pairingBar(AppColors c) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Eşleştiriliyor...',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13)),
            const SizedBox(height: AppSpace.s8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(seconds: 3),
                curve: Curves.easeInOut,
                builder: (_, v, __) => LinearProgressIndicator(
                  value: v,
                  minHeight: 6,
                  backgroundColor: c.surfaceVariant,
                  color: c.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(Duration d) {
    final s = d.inSeconds.clamp(0, 999);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final t = _ticket;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: const Text('Telefondan giriş'),
        backgroundColor: c.background,
        elevation: 0,
      ),
      bottomNavigationBar: _pairing ? _pairingBar(c) : null,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpace.s16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: t == null || _done
                    ? const SizedBox(
                        width: 240,
                        height: 240,
                        child: Center(child: AppLoader()),
                      )
                    : QrImageView(data: t.uri, size: 240, backgroundColor: Colors.white),
              ),
              const SizedBox(height: AppSpace.s20),
              Text(_message,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textPrimary, fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: AppSpace.s8),
              if (t != null && !_done)
                Text('Kalan süre: ${_fmt(_left)}',
                    style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13)),
              if (_done && _message.startsWith('Kodun'))
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s12),
                  child: ElevatedButton(onPressed: _start, child: const Text('Yeni kod')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
