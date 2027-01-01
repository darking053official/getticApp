// ============================================================
// lib/widgets/developer_card.dart
// Hakkında ekranında bir geliştiriciyi gösteren satır.
//  - Dokununca: e-posta uygulamasında yeni mesaj açar (açılmazsa adresi kopyalar)
//  - Uzun basınca: e-posta adresini panoya kopyalar
// Geliştiren: anbu141 <anbu141@disroot.org> — Ocak 2027
// Lisans: GNU GPL v3, bkz. LICENSE
// ============================================================

import 'package:flutter/material.dart';

import '../core/developers.dart';
import '../core/links.dart';
import '../core/theme.dart';
import '../core/design_tokens.dart';

class DeveloperCard extends StatelessWidget {
  final Developer developer;

  const DeveloperCard({super.key, required this.developer});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s16,
        vertical: AppSpace.s6,
      ),
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: c.primary.withOpacity(0.15),
        child: Text(
          developer.initials,
          style: TextStyle(
            color: c.primary,
            fontWeight: FontWeight.w800,
            fontSize: AppFont.f15,
          ),
        ),
      ),
      title: Text(
        developer.name,
        style: TextStyle(
          color: c.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        developer.email,
        style: TextStyle(color: c.textSecondary, fontSize: AppFont.f12),
      ),
      trailing: Icon(AppIcons.mail, color: c.primary, size: 22),
      onTap: () => openMailTo(context, developer.email),
      onLongPress: () => copyToClipboard(
        context,
        developer.email,
        'E-posta kopyalandı: ${developer.email}',
      ),
    );
  }
}
