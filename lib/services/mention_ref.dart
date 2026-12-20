// ============================================================
// lib/services/mention_ref.dart
// (.txt olarak verildi. Projeye eklerken adını mention_ref.dart yapın.)
// Kısa kullanıcı numarası: <@12> biçimi. Mesajda kullanıcı adına çevrilir, dokunulunca profil açılır.
// Sunucu: profile_by_short_id(p_id) RPC'si.
// ============================================================

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/design_tokens.dart';

/// Kısa numara başvurusu: <@12>
String mentionRefFor(int shortId) => '<@$shortId>';

class ShortIdResolver {
  ShortIdResolver._();
  static final ShortIdResolver instance = ShortIdResolver._();

  final Map<int, Map<String, dynamic>> _cache = {};
  final Map<int, Future<Map<String, dynamic>?>> _inflight = {};

  Map<String, dynamic>? cached(int id) => _cache[id];

  Future<Map<String, dynamic>?> resolve(int id) {
    if (_cache.containsKey(id)) return Future.value(_cache[id]);
    return _inflight[id] ??= _fetch(id);
  }

  Future<Map<String, dynamic>?> _fetch(int id) async {
    try {
      final rows = await Supabase.instance.client
          .rpc('profile_by_short_id', params: {'p_id': id});
      final list = rows as List;
      if (list.isEmpty) return null;
      final m = Map<String, dynamic>.from(list.first as Map);
      _cache[id] = m;
      return m;
    } catch (_) {
      return null;
    } finally {
      _inflight.remove(id);
    }
  }
}

/// Metni yazı parçalarına böler: <@12> ve @isim vurgulanır.
/// <@12> dokunulabilir; onTapProfile(id) çağrılır. Çözülemeyen numaralar için onResolved tetiklenir.
List<InlineSpan> buildMentionSpans(
  String text,
  TextStyle base, {
  required void Function(int id) onTapProfile,
  required void Function() onResolved,
}) {
  final re = RegExp(r'<@(\d+)>|@[^\s@]+');
  final spans = <InlineSpan>[];
  var last = 0;
  // Etiket: metnin kendi rengini (tema) korur, kalın yazılır
  final accent = base.copyWith(fontWeight: FontWeight.bold);

  for (final m in re.allMatches(text)) {
    if (m.start > last) {
      spans.add(TextSpan(text: text.substring(last, m.start), style: base));
    }
    final idStr = m.group(1);
    if (idStr != null) {
      final id = int.parse(idStr);
      final known = ShortIdResolver.instance.cached(id);
      if (known == null) {
        ShortIdResolver.instance.resolve(id).then((r) {
          if (r != null) onResolved();
        });
      }
      final label = known != null ? '@${known['username']}' : '@$id';
      spans.add(TextSpan(
        text: label,
        style: base.merge(accent),
        recognizer: TapGestureRecognizer()..onTap = () => onTapProfile(id),
      ));
    } else {
      spans.add(TextSpan(text: m.group(0), style: base.merge(accent)));
    }
    last = m.end;
  }
  if (last < text.length) {
    spans.add(TextSpan(text: text.substring(last), style: base));
  }
  return spans;
}