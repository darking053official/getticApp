// ============================================================
// lib/services/board_store.dart
// (.txt olarak verildi. Projeye eklerken adını board_store.dart yapın.)
// Pano verileri (hatırlatıcılar, hızlı not, yapılacaklar, widget seçimi) için kalıcı depo.
// SharedPreferences yerine tek bir JSON dosyası kullanılır ve her değişiklik anında,
// senkron ve atomik olarak diske yazılır. Böylece uygulama hemen kapansa bile kayıt kaybolmaz.
// ============================================================

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class BoardStore {
  BoardStore._();
  static final BoardStore instance = BoardStore._();

  Map<String, dynamic> _data = {};
  File? _file;

  /// Uygulama başlangıcında bir kez çağrılır
  static Future<void> init() async {
    final dir = await getApplicationSupportDirectory();
    await Directory(dir.path).create(recursive: true);
    final f = File('${dir.path}/board.json');
    instance._file = f;
    if (await f.exists()) {
      try {
        instance._data = Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map);
      } catch (_) {
        instance._data = {};
      }
    }
  }

  dynamic get(String key) => _data[key];

  /// Değeri kaydeder ve hemen diske yazar
  void set(String key, dynamic value) {
    _data[key] = value;
    _flush();
  }

  void _flush() {
    final f = _file;
    if (f == null) return;
    try {
      final tmp = File('${f.path}.tmp');
      tmp.writeAsStringSync(jsonEncode(_data), flush: true);
      tmp.renameSync(f.path);
    } catch (_) {
      // Yazılamazsa bir sonraki değişiklikte tekrar denenir
    }
  }
}