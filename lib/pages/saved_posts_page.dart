// ============================================================
// lib/pages/saved_posts_page.dart
// (.txt olarak verildi. Projeye eklerken adını saved_posts_page.dart yapın.)
// Kaydettiğim gönderiler listesi. Gönderi kartları sosyal akıştakiyle aynıdır.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/data_providers.dart';
import '../core/design_tokens.dart';
import '../core/theme.dart';
import '../widgets/social_feed.dart';

class SavedPostsPage extends ConsumerWidget {
  const SavedPostsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.appColors;
    final saved = ref.watch(savedPostsProvider);
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        title: const Text('Kaydedilenler'),
      ),
      body: saved.when(
        loading: () => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: Text('Kaydedilenler yüklenemedi: $e',
                textAlign: TextAlign.center, style: TextStyle(color: c.danger)),
          ),
        ),
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Text('Henüz kaydettiğiniz bir gönderi yok.',
                  style: TextStyle(color: c.textSecondary)),
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.all(AppSpace.s16),
                children: [for (final p in list) PostCard(post: p)],
              ),
            ),
          );
        },
      ),
    );
  }
}