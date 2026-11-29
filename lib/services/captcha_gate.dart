// ============================================================
// lib/services/captcha_gate.dart
// (.txt olarak verildi. Projeye eklerken adını captcha_gate.dart yapın.)
//
// Doğrulama yolları:
//  - Android / iOS: WebView penceresi (webview_flutter)
//  - Windows: uygulama içi WebView2 penceresi (webview_windows).
//             WebView2 yoksa sistem tarayıcısına düşer.
//  - Linux: sistem tarayıcısı + yerel sunucu (token 127.0.0.1 üzerinden gelir)
//
// Gerekli paketler: webview_flutter, webview_windows, url_launcher
// Turnstile hostname listesinde: gettic.dpdns.org ve ayucfychcemsvzlgsdqq.supabase.co
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_windows/webview_windows.dart';

import '../core/theme.dart';

const String kTurnstileSiteKey = '0x4AAAAAAFS3vgW1pXHXHKOn';
const String kCaptchaPageUrl =
    'https://ayucfychcemsvzlgsdqq.supabase.co/functions/v1/captcha-page';

const String _mobileHtml = '''
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <script src="https://challenges.cloudflare.com/turnstile/v0/api.js" async defer></script>
  <style>
    html, body { margin:0; height:100%; background:#12121a; }
    body { display:flex; align-items:center; justify-content:center; }
  </style>
</head>
<body>
  <div class="cf-turnstile"
       data-sitekey="$kTurnstileSiteKey"
       data-theme="dark"
       data-callback="onSuccess"
       data-error-callback="onError"
       data-expired-callback="onError"></div>
  <script>
    function onSuccess(token) { TurnstileChannel.postMessage('ok:' + token); }
    function onError() { TurnstileChannel.postMessage('err'); }
  </script>
</body>
</html>
''';

class CaptchaGate {
  CaptchaGate._();

  static bool get _isMobile => Platform.isAndroid || Platform.isIOS; 

  static bool get supported => _isMobile || Platform.isWindows || Platform.isLinux;
    
  /// Doğrulamayı başlatır. Başarılıysa token, iptal/zaman aşımında null döner.
  static Future<String?> solve(BuildContext context) async {
    if (_isMobile) {
      return showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        isDismissible: true,
        backgroundColor: AppTheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => const _CaptchaSheet(),
      );
    }
    if (Platform.isWindows) {
      final token = await _solveWindowsWebView(context);
      if (token != null || !context.mounted) return token;
      return _solveInBrowser(context);
    }
    // Linux: uygulama penceresi gibi açılan Chromium (--app), yoksa sistem tarayıcısı
    return _solveLinuxAppWindow(context);
  }

  static Future<String?> _solveWindowsWebView(BuildContext context) async {
    final controller = WebviewController();
    try {
      await controller.initialize();
      await controller.loadUrl('$kCaptchaPageUrl?embed=1');
    } catch (_) {
      await controller.dispose();
      return null;
    }
    if (!context.mounted) {
      await controller.dispose();
      return null;
    }
    final token = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _WindowsCaptchaDialog(controller: controller),
    );
    await controller.dispose();
    return token;
  }

  // ---------- Yerel token sunucusu (Linux ve Windows yedeği) ----------
  static Future<({int port, Completer<String?> done, HttpServer server})> _startTokenServer() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final done = Completer<String?>();
    server.listen((req) async {
      req.response.headers
        ..set('Access-Control-Allow-Origin', '*')
        ..set('Access-Control-Allow-Methods', 'POST, OPTIONS')
        ..set('Access-Control-Allow-Headers', '*');
      if (req.method == 'OPTIONS') {
        req.response.statusCode = 204;
        await req.response.close();
        return;
      }
      if (req.uri.path == '/token' && req.method == 'POST') {
        final body = await utf8.decoder.bind(req).join();
        req.response
          ..statusCode = 200
          ..write('ok');
        await req.response.close();
        if (!done.isCompleted) {
          done.complete(body.startsWith('ok:') ? body.substring(3) : null);
        }
        return;
      }
      req.response.statusCode = 404;
      await req.response.close();
    });
    return (port: server.port, done: done, server: server);
  }

  /// Linux: Chromium --app modu (adres çubuğu ve sekme yok) + bekleme penceresi.
  static Future<String?> _solveLinuxAppWindow(BuildContext context) async {
    final browser = await _findChromium();
    if (browser == null) return _solveInBrowser(context);

    final s = await _startTokenServer();
    final url = '$kCaptchaPageUrl?port=${s.port}';
    Process proc;
    try {
      proc = await Process.start(browser, [
        '--app=$url',
        '--window-size=440,600',
        '--user-data-dir=${Directory.systemTemp.path}/gettic-captcha-profile',
        '--no-first-run',
        '--no-default-browser-check',
      ]);
      proc.stdout.drain<void>();
      proc.stderr.drain<void>();
    } catch (_) {
      await s.server.close(force: true);
      return _solveInBrowser(context);
    }

    if (!context.mounted) {
      proc.kill();
      await s.server.close(force: true);
      return null;
    }

    final token = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _LinuxWaitDialog(done: s.done),
    );

    proc.kill();
    await s.server.close(force: true);
    return token;
  }

  static Future<String?> _findChromium() async {
    const names = [
      'google-chrome',
      'google-chrome-stable',
      'chromium',
      'chromium-browser',
      'microsoft-edge',
      'brave-browser',
    ];
    for (final n in names) {
      try {
        final r = await Process.run('which', [n]);
        if (r.exitCode == 0) {
          final path = (r.stdout as String).trim();
          if (path.isNotEmpty) return path;
        }
      } catch (_) {}
    }
    return null;
  }

  /// Sistem tarayıcısı akışı (yedek).
  static Future<String?> _solveInBrowser(BuildContext context) async {
    final s = await _startTokenServer();
    final url = Uri.parse('$kCaptchaPageUrl?port=${s.port}');
    final opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!opened) {
      await s.server.close(force: true);
      return null;
    }
    final token = await s.done.future
        .timeout(const Duration(minutes: 3), onTimeout: () => null);
    await s.server.close(force: true);
    return token;
  }
}

/// Linux: doğrulama tarayıcı penceresinde. Bu pencere durum ve iptal sunar.
class _LinuxWaitDialog extends StatefulWidget {
  final Completer<String?> done;
  const _LinuxWaitDialog({required this.done});

  @override
  State<_LinuxWaitDialog> createState() => _LinuxWaitDialogState();
}

class _LinuxWaitDialogState extends State<_LinuxWaitDialog> {
  Timer? _timeout;

  @override
  void initState() {
    super.initState();
    widget.done.future.then((token) {
      if (mounted) Navigator.pop(context, token);
    });
    _timeout = Timer(const Duration(minutes: 3), () {
      if (mounted && !widget.done.isCompleted) {
        widget.done.complete(null);
        Navigator.pop(context, null);
      }
    });
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return AlertDialog(
      backgroundColor: c.surface,
      title: Text('Güvenlik doğrulaması', style: TextStyle(color: c.textPrimary)),
      content: Text(
        'Açılan doğrulama penceresinde kutuyu işaretleyin. Tamamlanınca bu pencere otomatik kapanır.',
        style: TextStyle(color: c.textSecondary, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () {
            if (!widget.done.isCompleted) widget.done.complete(null);
            Navigator.pop(context, null);
          },
          child: Text('İptal', style: TextStyle(color: c.textSecondary)),
        ),
      ],
    );
  }
}

/// Windows WebView2 penceresi. Token, sayfadan postMessage ile gelir.
class _WindowsCaptchaDialog extends StatefulWidget {
  final WebviewController controller;
  const _WindowsCaptchaDialog({required this.controller});

  @override
  State<_WindowsCaptchaDialog> createState() => _WindowsCaptchaDialogState();
}

class _WindowsCaptchaDialogState extends State<_WindowsCaptchaDialog> {
  StreamSubscription<dynamic>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.controller.webMessage.listen((msg) {
      final s = msg.toString();
      if (s.startsWith('ok:') && mounted) {
        Navigator.pop(context, s.substring(3));
      }
      // 'err' durumunda Turnstile kendi içinde yeniden dener
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: SizedBox(
        width: 440,
        height: 560,
        child: Column(
          children: [
            const SizedBox(height: 16),
            Text(
              'Güvenlik doğrulaması',
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
                child: Webview(widget.controller),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CaptchaSheet extends StatefulWidget {
  const _CaptchaSheet();

  @override
  State<_CaptchaSheet> createState() => _CaptchaSheetState();
}

class _CaptchaSheetState extends State<_CaptchaSheet> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppTheme.surface)
      ..addJavaScriptChannel(
        'TurnstileChannel',
        onMessageReceived: (msg) {
          if (!mounted) return;
          final m = msg.message;
          Navigator.pop(context, m.startsWith('ok:') ? m.substring(3) : null);
        },
      )
      ..loadHtmlString(_mobileHtml, baseUrl: 'https://gettic.dpdns.org');
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: 360,
        child: Column(
          children: [
            const SizedBox(height: 12),
            Text(
              'Güvenlik doğrulaması',
              style: TextStyle(
                color: context.appColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: WebViewWidget(controller: _controller)),
          ],
        ),
      ),
    );
  }
}
