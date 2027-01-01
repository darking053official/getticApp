// ============================================================
// lib/widgets/group_avatar.dart
// (.txt olarak verildi. Projeye eklerken adını group_avatar.dart yapın.)
// Grup avatarı: depodaki yoldan imzalı adres üretir, yuvarlak gösterir.
// Yol yoksa grup ikonu gösterilir.
// ============================================================

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme.dart';

class GroupAvatar extends StatelessWidget {
  final String? path;
  final double radius;

  const GroupAvatar({super.key, required this.path, this.radius = 20});

  // Aynı yol için imzalı adresi bir kez üretir
  static final Map<String, Future<String?>> _cache = {};

  static Future<String?> _urlFor(String p) {
    return _cache.putIfAbsent(
      p,
      () => Supabase.instance.client.storage
          .from('chat-media')
          .createSignedUrl(p, 3600)
          .then<String?>((u) => u)
          .catchError((_) => null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final p = path;

    Widget icon() => Icon(Icons.groups, color: Colors.white, size: radius);

    if (p == null || p.isEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: c.primary,
        child: icon(),
      );
    }

    return FutureBuilder<String?>(
      future: _urlFor(p),
      builder: (context, snap) {
        final url = snap.data;
        return CircleAvatar(
          radius: radius,
          backgroundColor: c.primary,
          // Önbellek anahtarı depo yolu: imzalı adres değişse de görüntü önbellekten gelir
          backgroundImage: url != null
              ? CachedNetworkImageProvider(url, cacheKey: 'group_avatar_$p')
              : null,
          child: url == null ? icon() : null,
        );
      },
    );
  }
}