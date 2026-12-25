import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme.dart';
import 'chat_list_page.dart';
import 'notebook_page.dart';
import 'pass_vault_page.dart';
import 'settings_page.dart';
import '../core/design_tokens.dart';

/// Giriş yapıldıktan sonra açılan ana ekran.
/// Kullanıcı buradan Sohbet, Parola Kasası veya Notebook'a geçer.
class AppsPage extends StatelessWidget {
  const AppsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: const Text('Gettic'),
        actions: [
          IconButton(
            tooltip: 'Ayarlar',
            icon: const Icon(AppIcons.settings),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpace.s16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
              child: Text(
                'Bir uygulama seç',
                style: TextStyle(color: c.textSecondary, fontSize: AppFont.f14),
              ),
            ),
            _AppCard(
              icon: AppIcons.messageCircle,
              logoAsset: 'assets/logo.png',
              title: 'Sohbet',
              subtitle: 'Mesajlar ve gruplar',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ChatListPage()),
              ),
            ),
            const SizedBox(height: AppSpace.s12),
            _AppCard(
              icon: AppIcons.key,
              logoAsset: 'assets/getticpass_logo.png',
              title: 'Gettic Pass',
              subtitle: 'Şifreli parolalar, eklentiyle senkron',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PassVaultPage()),
              ),
            ),
            const SizedBox(height: AppSpace.s12),
            _AppCard(
              icon: AppIcons.bookOpen,
              logoAsset: 'assets/getticnotebook_logo.png',
              title: 'Gettic Notebook',
              subtitle: 'Kişisel notlar',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const NotebookPage()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppCard extends StatelessWidget {
  final IconData icon;
  final String? logoAsset;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _AppCard({
    required this.icon,
    this.logoAsset,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final enabled = onTap != null;

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(AppSpace.s18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  padding: const EdgeInsets.all(AppSpace.s8),
                  decoration: BoxDecoration(
                    color: c.surfaceVariant,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: logoAsset != null
                      ? Image.asset(
                          logoAsset!,
                          errorBuilder: (_, __, ___) =>
                              Icon(icon, color: c.primary),
                        )
                      : Icon(icon, color: c.primary),
                ),
                const SizedBox(width: AppSpace.s16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: AppFont.f16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s2),
                      Text(
                        subtitle,
                        style: TextStyle(color: c.textSecondary, fontSize: AppFont.f13),
                      ),
                    ],
                  ),
                ),
                if (enabled)
                  Icon(AppIcons.chevronRight, color: c.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}