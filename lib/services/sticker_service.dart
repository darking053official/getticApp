// ============================================================
// lib/services/sticker_service.dart
// (.txt olarak verildi. Projeye eklerken adını sticker_service.dart yapın.)
// Kullanıcının kendi çıkartmaları: listele, yükle, sil.
// Dosyalar 'stickers' deposunda, en fazla 1 MB, PNG veya WebP.
// ============================================================

import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

class UserSticker {
  final String id;
  final String path;
  const UserSticker(this.id, this.path);
}

class StickerService {
  StickerService._();
  static final StickerService instance = StickerService._();

  static const int maxBytes = 1024 * 1024; // 1 MB

  SupabaseClient get _sb => Supabase.instance.client;

  Future<List<UserSticker>> mine() async {
    final rows = await _sb
        .from('user_stickers')
        .select('id, storage_path')
        .order('created_at', ascending: false) as List;
    return rows
        .map((r) => UserSticker((r as Map)['id'].toString(), r['storage_path'] as String))
        .toList();
  }

  Future<UserSticker> addFromFile(File file) async {
    final size = await file.length();
    if (size > maxBytes) {
      throw Exception('Çıkartma en fazla 1 MB olabilir');
    }
    final lower = file.path.toLowerCase();
    final ext = lower.endsWith('.webp')
        ? 'webp'
        : lower.endsWith('.png')
            ? 'png'
            : null;
    if (ext == null) {
      throw Exception('Yalnızca PNG veya WebP yükleyebilirsiniz');
    }
    final uid = _sb.auth.currentUser!.id;
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _sb.storage.from('stickers').upload(
          path,
          file,
          fileOptions: FileOptions(contentType: ext == 'webp' ? 'image/webp' : 'image/png'),
        );
    final row = await _sb
        .from('user_stickers')
        .insert({'owner_id': uid, 'storage_path': path})
        .select('id')
        .single();
    return UserSticker(row['id'].toString(), path);
  }

  /// Karşıdan gelen çıkartmayı kendi koleksiyonuna kopyalar (kendi klasörüne yeni dosya olarak).
  Future<UserSticker> copyFromPath(String sourcePath) async {
    final uid = _sb.auth.currentUser!.id;
    final existing = await mine();
    if (existing.any((s) => s.path == sourcePath)) {
      throw Exception('Bu çıkartma zaten sizde');
    }
    final bytes = await _sb.storage.from('stickers').download(sourcePath);
    if (bytes.length > maxBytes) {
      throw Exception('Çıkartma en fazla 1 MB olabilir');
    }
    final ext = sourcePath.toLowerCase().endsWith('.webp') ? 'webp' : 'png';
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _sb.storage.from('stickers').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: ext == 'webp' ? 'image/webp' : 'image/png'),
        );
    final row = await _sb
        .from('user_stickers')
        .insert({'owner_id': uid, 'storage_path': path})
        .select('id')
        .single();
    return UserSticker(row['id'].toString(), path);
  }

  Future<void> remove(UserSticker s) async {
    await _sb.from('user_stickers').delete().eq('id', s.id);
    await _sb.storage.from('stickers').remove([s.path]);
  }

  String publicUrl(String path) => _sb.storage.from('stickers').getPublicUrl(path);
}