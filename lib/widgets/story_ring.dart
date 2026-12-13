// ============================================================
// lib/widgets/story_ring.dart
// (.txt olarak verildi. Projeye eklerken adını story_ring.dart yapın.)
// Hikayesi olan kullanıcının avatarını renkli halka ile sarar.
//  - İzlenmemiş hikaye varsa: renkli (gradyan) halka
//  - Hepsi izlenmişse: gri halka
//  - Dokununca o kişinin hikayeleri açılır
// ============================================================

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme.dart';
import '../pages/stories_tab.dart';

class StoryRingInfo {
  final List<Map<String, dynamic>> items;
  final bool hasUnseen;
  const StoryRingInfo(this.items, this.hasUnseen);
}

class StoryRings {
  StoryRings._();

  /// Kullanıcı kimliği -> hikaye bilgisi
  static final ValueNotifier<Map<String, StoryRingInfo>> notifier =
      ValueNotifier<Map<String, StoryRingInfo>>({});

  /// Hikaye akışını çeker ve halkaları günceller
  static Future<void> refresh() async {
    try {
      final res = await Supabase.instance.client.rpc('feed_stories') as List? ?? [];
      final grouped = <String, List<Map<String, dynamic>>>{};
      for (final e in res) {
        final s = Map<String, dynamic>.from(e as Map);
        grouped.putIfAbsent(s['owner_id'].toString(), () => []).add(s);
      }
      notifier.value = {
        for (final entry in grouped.entries)
          entry.key: StoryRingInfo(
            entry.value,
            entry.value.any((s) => s['viewed'] != true),
          ),
      };
    } catch (_) {
      // Ağ yoksa mevcut halkalar kalır
    }
  }
}

/// Avatarın etrafındaki hikaye halkası. Hikaye yoksa avatar olduğu gibi gösterilir.
class StoryRingAvatar extends StatelessWidget {
  final String userId;
  final Widget child;
  const StoryRingAvatar({super.key, required this.userId, required this.child});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return ValueListenableBuilder<Map<String, StoryRingInfo>>(
      valueListenable: StoryRings.notifier,
      builder: (context, map, _) {
        final info = map[userId];
        if (info == null || info.items.isEmpty) return child;

        final ring = info.hasUnseen
            ? const LinearGradient(
                colors: [Color(0xFF8B5CF6), Color(0xFFEC4899), Color(0xFFF59E0B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null;

        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => StoryViewerPage(items: info.items, isMine: false),
              ),
            ).then((_) => StoryRings.refresh());
          },
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: ring,
              color: info.hasUnseen ? null : c.textHint,
            ),
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(shape: BoxShape.circle, color: c.background),
              child: child,
            ),
          ),
        );
      },
    );
  }
}