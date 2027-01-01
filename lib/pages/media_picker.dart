// ============================================================
// lib/services/media_picker.dart
// (.txt olarak verildi. Projeye eklerken adını media_picker.dart yapın.)
//
// Foto ve video seçimi platforma göre:
//  - Android, iOS, web: image_picker (galeri, kamera, süre ve boyut ayarları)
//  - Linux, Windows, macOS: file_picker (image_picker bu platformlarda desteklenmez)
//
// Gerekli paket: file_picker, image_picker (pubspec.yaml)
// ============================================================

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

export 'package:image_picker/image_picker.dart' show ImageSource;

class MediaPicker {
  MediaPicker._();

  /// Masaüstünde (Linux, Windows, macOS) dosya seçici kullanılır
  static bool get _desktop => Platform.isLinux || Platform.isWindows || Platform.isMacOS;

  static Future<File?> pickImage({
    ImageSource source = ImageSource.gallery,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
  }) async {
    if (_desktop) {
      final r = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: false);
      final p = r?.files.single.path;
      return p == null ? null : File(p);
    }
    final x = await ImagePicker().pickImage(
      source: source,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      imageQuality: imageQuality,
    );
    return x == null ? null : File(x.path);
  }

  static Future<List<File>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
  }) async {
    if (_desktop) {
      final r = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: true);
      return (r?.files ?? [])
          .where((f) => f.path != null)
          .map((f) => File(f.path!))
          .toList();
    }
    final xs = await ImagePicker().pickMultiImage(
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      imageQuality: imageQuality,
    );
    return xs.map((x) => File(x.path)).toList();
  }

  static Future<File?> pickVideo({
    ImageSource source = ImageSource.gallery,
    Duration? maxDuration,
  }) async {
    if (_desktop) {
      final r = await FilePicker.platform.pickFiles(type: FileType.video, allowMultiple: false);
      final p = r?.files.single.path;
      return p == null ? null : File(p);
    }
    final x = await ImagePicker().pickVideo(
      source: source,
      maxDuration: maxDuration,
    );
    return x == null ? null : File(x.path);
  }
}