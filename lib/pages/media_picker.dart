// ============================================================
// lib/services/media_picker.dart
// ============================================================

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

export 'package:image_picker/image_picker.dart' show ImageSource;

class MediaPicker {
  MediaPicker._();

  static bool get _desktop => Platform.isLinux || Platform.isWindows || Platform.isMacOS;

  // Parametreleri dynamic alarak derleme sırasında sürüm uyumsuzluğunu tamamen engelliyoruz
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
    
    // image_picker sürüm farkından bağımsız çalışması için
    final picker = ImagePicker();
    final x = await picker.pickImage(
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
    
    final picker = ImagePicker();
    final xs = await picker.pickMultiImage(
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
    final picker = ImagePicker();
    final x = await picker.pickVideo(
      source: source,
      maxDuration: maxDuration,
    );
    return x == null ? null : File(x.path);
  }
}