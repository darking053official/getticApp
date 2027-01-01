// ------------------------------------------------------------
// GELİŞTİRİCİ İBARESİ: Bu dosya anbu141 <anbu141@disroot.org> tarafından
// Gettic projesi için geliştirilmiştir (Ocak 2027).
// LİSANS BİLDİRİSİ: Bu dosya, Gettic uygulamasının parçası olarak GNU Genel
// Kamu Lisansı v3.0 kapsamında dağıtılır; ayrıntılar için kök dizindeki
// LICENSE dosyasına bakın.
// ------------------------------------------------------------

// ============================================================
// lib/core/links.dart
// Dış bağlantı, e-posta ve pano yardımcıları.
// Açılamayan bir uygulama için panoya kopyalayıp kullanıcıya bildirir.
// ============================================================

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/app_toast.dart';

/// Harici bağlantıyı tarayıcıda açar. Açılamazsa [copyFallback]
/// verildiyse adresi panoya kopyalar, verilmediyse hata bildirir.
Future<bool> openExternalUrl(
  BuildContext context,
  String url, {
  String? copyFallback,
  String? copiedMessage,
}) async {
  var ok = false;
  try {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  } catch (_) {
    ok = false;
  }
  if (ok || !context.mounted) return ok;

  if (copyFallback != null && copyFallback.isNotEmpty) {
    await copyToClipboard(
      context,
      copyFallback,
      copiedMessage ?? 'Bağlantı kopyalandı',
    );
  } else {
    AppToast.show(context, 'Bağlantı açılamadı', isError: true);
  }
  return false;
}

/// Varsayılan mail uygulamasında [email] için yeni mesaj açar.
/// Açılamazsa adresi panoya kopyalar.
Future<bool> openMailTo(BuildContext context, String email,
    {String? subject, String? body}) async {
  final uri = Uri(
    scheme: 'mailto',
    path: email,
    queryParameters: {
      if (subject != null && subject.isNotEmpty) 'subject': subject,
      if (body != null && body.isNotEmpty) 'body': body,
    },
  );
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (ok || !context.mounted) return ok;

  await copyToClipboard(context, email, 'Mail uygulaması açılamadı. Adres kopyalandı: $email');
  return false;
}

/// Metni panoya kopyalar ve kullanıcıya bildirir.
Future<void> copyToClipboard(BuildContext context, String text, String message) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) AppToast.show(context, message);
}
