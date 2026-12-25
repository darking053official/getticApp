// ============================================================
// lib/services/captcha_gate.dart
// (.txt olarak verildi. Projeye eklerken adını captcha_gate.dart yapın.)
//
// Doğrulama yalnızca Android ve iOS'ta WebView penceresiyle yapılır.
// PC (Windows, Linux) için doğrulama kapalıdır: solve() null döner,
// supported false olur. Çağıran taraf supported kontrolüyle ilerler.
//
// Gerekli paket: webview_flutter
// Turnstile hostname listesinde: gettic.com.tr
// ============================================================

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/theme.dart';
import '../core/design_tokens.dart';

const String kTurnstileSiteKey = '0x4AAAAAAFS3vgW1pXHXHKOn';

const String _mobileHtml = '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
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

  /// Doğrulama yalnızca mobilde desteklenir
  static bool get supported => Platform.isAndroid || Platform.isIOS;

  /// Mobilde doğrulamayı açar. Başarılıysa token, iptal edilirse null döner.
  /// PC'de her zaman null döner (doğrulama yok).
  static Future<String?> solve(BuildContext context) async {
    if (!supported) return null;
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
      ..loadHtmlString(_mobileHtml, baseUrl: 'https://gettic.com.tr');
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: 360,
        child: Column(
          children: [
            const SizedBox(height: AppSpace.s12),
            Text(
              'Güvenlik doğrulaması',
              style: TextStyle(
                color: context.appColors.textPrimary,
                fontSize: AppFont.f16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpace.s8),
            Expanded(child: WebViewWidget(controller: _controller)),
          ],
        ),
      ),
    );
  }
}