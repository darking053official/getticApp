// ============================================================
// lib/pages/setup_page.dart
// (.txt olarak verildi. Projeye eklerken adını setup_page.dart yapın.)
// İlk açılış kurulum ekranı: hoş geldin, bildirim izni, gizlilik onayı.
// Tamamlanınca BoardStore'a 'setup_done_v1' yazılır ve bir daha gösterilmez.
// ============================================================

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/design_tokens.dart';
import '../core/theme.dart';
import '../services/board_store.dart';
import '../services/notification_service.dart';

const String kSetupDoneKey = 'setup_done_v1';

bool get setupDone => BoardStore.instance.get(kSetupDoneKey) == true;

class SetupPage extends StatefulWidget {
  /// Kurulum bitince açılacak ekran (giriş akışı)
  final Widget next;
  const SetupPage({super.key, required this.next});

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final _pages = PageController();
  int _index = 0;
  bool _notifAsked = false;
  bool _notifOk = true;
  bool _accepted = false;

  static const int _count = 3;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_index < _count - 1) {
      _pages.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
    }
  }

  Future<void> _askNotifications() async {
    var ok = true;
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        await OneSignal.Notifications.requestPermission(true);
        ok = await NotificationService().requestPermission();
      }
    } catch (_) {
      ok = false;
    }
    if (mounted) {
      setState(() {
        _notifAsked = true;
        _notifOk = ok;
      });
    }
  }

  Future<void> _open(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  void _finish() {
    BoardStore.instance.set(kSetupDoneKey, true);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => widget.next),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s24),
              child: Column(
                children: [
                  Expanded(
                    child: PageView(
                      controller: _pages,
                      physics: const NeverScrollableScrollPhysics(),
                      onPageChanged: (i) => setState(() => _index = i),
                      children: [
                        _welcome(c),
                        _permissions(c),
                        _privacy(c),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpace.s16),
                  _dots(c),
                  const SizedBox(height: AppSpace.s20),
                  _bottomButton(c),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _welcome(AppColors c) => _page(
        c,
        icon: Icons.waving_hand_rounded,
        title: 'Gettic\'e hoş geldiniz',
        body: 'Mesajlarınız cihazınızda şifrelenir. Birkaç adımda uygulamayı hazırlayalım.',
      );

  Widget _permissions(AppColors c) => _page(
        c,
        icon: AppIcons.bell,
        title: 'Bildirimler',
        body: 'Yeni mesajlardan haberdar olmak için bildirim izni verin. İstediğiniz zaman Ayarlar\'dan değiştirebilirsiniz.',
        extra: Column(
          children: [
            if (!_notifAsked)
              OutlinedButton(
                onPressed: _askNotifications,
                child: const Text('Bildirim izni ver'),
              )
            else
              Text(
                _notifOk
                    ? 'Tamam'
                    : 'İzin verilmedi. Telefon ayarlarından Gettic için bildirimleri açabilirsiniz.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _notifOk ? c.online : c.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      );

  Widget _privacy(AppColors c) => _page(
        c,
        icon: AppIcons.shieldCheck,
        title: 'Gizlilik',
        body: 'Gizlilik politikası ve kullanım şartlarını okuyup kabul etmeniz gerekiyor.',
        extra: Column(
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpace.s12,
              children: [
                TextButton(
                  onPressed: () => _open('https://gettic.com.tr/privacy.html'),
                  child: Text('Gizlilik Politikası', style: TextStyle(color: c.primary)),
                ),
                TextButton(
                  onPressed: () => _open('https://gettic.com.tr/terms.html'),
                  child: Text('Kullanım Şartları', style: TextStyle(color: c.primary)),
                ),
              ],
            ),
            CheckboxListTile(
              value: _accepted,
              onChanged: (v) => setState(() => _accepted = v == true),
              activeColor: c.primary,
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Okudum ve kabul ediyorum',
                style: TextStyle(color: c.textPrimary, fontSize: AppFont.f15),
              ),
            ),
          ],
        ),
      );

  Widget _page(AppColors c,
      {required IconData icon, required String title, required String body, Widget? extra}) {
    return SingleChildScrollView(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: AppSpace.s32),
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              color: c.primary.withOpacity(0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 52, color: c.primary),
          ),
          const SizedBox(height: AppSpace.s24),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textPrimary, fontSize: AppFont.f24, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpace.s12),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textSecondary, fontSize: AppFont.f15, height: 1.5),
          ),
          if (extra != null) ...[
            const SizedBox(height: AppSpace.s24),
            extra,
          ],
        ],
      ),
    );
  }

  Widget _dots(AppColors c) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(_count, (i) {
        final on = i == _index;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: on ? 22 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: on ? c.primary : c.border,
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }

  Widget _bottomButton(AppColors c) {
    final last = _index == _count - 1;
    final enabled = !last || _accepted;
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: !enabled ? null : (last ? _finish : _next),
        child: Text(
          last ? 'Başla' : 'İleri',
          style: const TextStyle(fontSize: AppFont.f16, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}