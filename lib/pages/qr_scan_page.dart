// ============================================================
// lib/pages/qr_scan_page.dart
// (.txt olarak verildi. Projeye eklerken adını qr_scan_page.dart yapın.)
// Telefon ekranı: PC'deki QR'ı tarar, onay ister, onaylar.
// Yalnızca Android ve iOS. Paket: mobile_scanner
// ============================================================

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/theme.dart';
import '../services/qr_login_service.dart';

class QrScanPage extends StatefulWidget {
  const QrScanPage({super.key});

  @override
  State<QrScanPage> createState() => _QrScanPageState();
}

class _QrScanPageState extends State<QrScanPage> {
  bool _busy = false;

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_busy) return;
    final raw = capture.barcodes.firstOrNull?.rawValue;
    if (raw == null) return;
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.scheme != 'gettic' || uri.host != 'qr-login') return;
    final id = uri.queryParameters['id'];
    final nonce = uri.queryParameters['nonce'];
    if (id == null || nonce == null) return;

    _busy = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bilgisayarda oturum açılsın mı?'),
        content: const Text('Bu bilgisayar hesabınıza giriş yapacak. Sizin istemediğiniz bir girişse onaylamayın.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Onayla')),
        ],
      ),
    );
    if (!mounted) return;
    if (ok != true) {
      _busy = false;
      return;
    }

    try {
      await QrLoginService.instance.approve(id, nonce);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bilgisayarda giriş onaylandı')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Onaylanamadı: ${e.toString().replaceFirst('Exception: ', '')}')),
      );
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: const Text('QR ile giriş onayla'),
        backgroundColor: c.background,
        elevation: 0,
      ),
      body: Stack(
        children: [
          MobileScanner(onDetect: _onDetect),
          Positioned(
            left: 0,
            right: 0,
            bottom: 40,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  'Bilgisayarın ekranındaki QR kodu kameraya tutun',
                  style: TextStyle(color: Colors.white),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}