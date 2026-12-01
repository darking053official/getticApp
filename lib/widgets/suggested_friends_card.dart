// ============================================================
// lib/widgets/suggested_friends_card.dart
// (.txt olarak verildi. Projeye eklerken adını suggested_friends_card.dart yapın.)
// Sohbet listesinin ortasında "Önerilen arkadaşlar" kartı.
// Ortak grubunuz olan ama henüz arkadaş olmadığınız kişileri gösterir.
// ============================================================

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../services/friend_service.dart';

class SuggestedFriendsCard extends StatefulWidget {
  const SuggestedFriendsCard({super.key});

  @override
  State<SuggestedFriendsCard> createState() => _SuggestedFriendsCardState();
}

class _SuggestedFriendsCardState extends State<SuggestedFriendsCard> {
  List<Map<String, dynamic>> _items = [];
  final Set<String> _sent = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await FriendService.instance.suggested();
      if (!mounted) return;
      setState(() {
        _items = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add(Map<String, dynamic> p) async {
    final shortId = (p['short_id'] as num?)?.toInt();
    if (shortId == null) return;
    final id = p['id'].toString();
    try {
      final r = await FriendService.instance.requestByShortId(shortId);
      if (!mounted) return;
      setState(() => _sent.add(id));
      final msg = r == 'accepted'
          ? 'Arkadaş oldunuz'
          : r == 'requested'
              ? 'Arkadaşlık isteği gönderildi'
              : 'İşlem tamamlanamadı';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Hata: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final visible = _items.where((p) => !_sent.contains(p['id'].toString())).toList();
    if (_loading || visible.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Önerilen arkadaşlar',
              style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 2),
          Text('Ortak grupta olduğunuz kişiler',
              style: TextStyle(color: c.textSecondary, fontSize: 12)),
          const SizedBox(height: 12),
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: visible.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final p = visible[i];
                final url = p['avatar_url'] as String?;
                final name = (p['username'] ?? '').toString();
                return Container(
                  width: 110,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: c.surfaceVariant,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: c.primary,
                        backgroundImage: url != null ? CachedNetworkImageProvider(url) : null,
                        child: url == null
                            ? Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))
                            : null,
                      ),
                      const SizedBox(height: 8),
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
                      const Spacer(),
                      SizedBox(
                        width: double.infinity,
                        height: 30,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            padding: EdgeInsets.zero,
                            textStyle: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () => _add(p),
                          child: const Text('Ekle'),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
