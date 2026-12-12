// ============================================================
// lib/services/update_service.dart
// (.txt olarak verildi. Projeye eklerken adını update_service.dart yapın.)
// Otomatik güncelleme: sürüm bilgisini https://gettic.com.tr/version.json'dan okur,
// yeni sürüm varsa indirir (ilerleme ve iptal ile), SHA-256 ile doğrular, kurar.
// Paketler: package_info_plus, crypto, open_filex, path_provider
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

const String kUpdateManifestUrl = 'https://gettic.com.tr/version.json';

class UpdateInfo {
  final String version;
  final int build;
  final String notes;
  final String url;
  final String sha256;
  final bool mandatory;
  const UpdateInfo({
    required this.version,
    required this.build,
    required this.notes,
    required this.url,
    required this.sha256,
    required this.mandatory,
  });
}

class UpdateService {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

  HttpClient? _client;
  bool _cancelled = false;

  String get _platformKey {
    if (Platform.isAndroid) return 'android';
    if (Platform.isWindows) return 'windows';
    return 'linux';
  }

  /// Yeni sürüm varsa bilgisini, yoksa null döner.
  Future<UpdateInfo?> checkForUpdate() async {
    final pkg = await PackageInfo.fromPlatform();
    final current = int.tryParse(pkg.buildNumber) ?? 0;

    final json = await _getJson(kUpdateManifestUrl);
    final build = (json['build'] as num?)?.toInt() ?? 0;
    if (build <= current) return null;

    final entry = json[_platformKey];
    if (entry is! Map) return null;
    final url = entry['url']?.toString() ?? '';
    final hash = entry['sha256']?.toString() ?? '';
    if (url.isEmpty || hash.isEmpty || hash.startsWith('BURAYA')) return null;

    return UpdateInfo(
      version: json['version']?.toString() ?? '',
      build: build,
      notes: json['notes']?.toString() ?? '',
      url: url,
      sha256: hash.toLowerCase(),
      mandatory: json['mandatory'] == true,
    );
  }

  /// Mevcut sürüm metni (ör. 1.0.5+6)
  Future<String> currentVersionLabel() async {
    final pkg = await PackageInfo.fromPlatform();
    return '${pkg.version}+${pkg.buildNumber}';
  }

  Future<Map<String, dynamic>> _getJson(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close();
      if (res.statusCode != 200) throw Exception('Sürüm bilgisi alınamadı (${res.statusCode})');
      final body = await res.transform(utf8.decoder).join();
      return jsonDecode(body) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }

  /// Güncellemeyi indirir. onProgress: 0.0 - 1.0.
  /// İptal edilirse null döner. Doğrulama başarısızsa hata fırlatır.
  Future<File?> download(UpdateInfo info, void Function(double progress) onProgress) async {
    _cancelled = false;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    _client = client;
    final dir = await getTemporaryDirectory();
    final name = Uri.parse(info.url).pathSegments.last;
    final file = File('${dir.path}/$name');
    IOSink? sink;
    try {
      final req = await client.getUrl(Uri.parse(info.url));
      final res = await req.close();
      if (res.statusCode != 200) throw Exception('İndirme hatası (${res.statusCode})');

      final total = res.contentLength;
      var received = 0;
      sink = file.openWrite();
      await for (final chunk in res) {
        if (_cancelled) break;
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress((received / total).clamp(0.0, 1.0));
      }
      await sink.close();
      sink = null;

      if (_cancelled) {
        await _safeDelete(file);
        return null;
      }

      final digest = await sha256.bind(file.openRead()).first;
      if (digest.toString() != info.sha256) {
        await _safeDelete(file);
        throw Exception('Dosya doğrulanamadı. İndirme bozuk olabilir.');
      }
      onProgress(1);
      return file;
    } catch (e) {
      await sink?.close();
      await _safeDelete(file);
      if (_cancelled) return null;
      rethrow;
    } finally {
      client.close(force: true);
      if (identical(_client, client)) _client = null;
    }
  }

  /// Devam eden indirmeyi iptal eder
  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  /// İndirilen dosyayı kurar ve uygulamayı kapatır (Windows/Linux)
  Future<void> install(File file) async {
    if (Platform.isAndroid) {
      final r = await OpenFilex.open(file.path, type: 'application/vnd.android.package-archive');
      if (r.type != ResultType.done) {
        throw Exception('Kurulum başlatılamadı: ${r.message}');
      }
      return;
    }
    if (Platform.isWindows) {
      // Inno Setup: sessiz kurulum, açık uygulamaları kapatır ve yeniden başlatır
      await Process.start(
        file.path,
        ['/SILENT', '/CLOSEAPPLICATIONS', '/RESTARTAPPLICATIONS'],
        mode: ProcessStartMode.detached,
      );
      exit(0);
    }
    // Linux: AppImage. Çalışan dosyanın yolu APPIMAGE ortam değişkeninde olur.
    final target = Platform.environment['APPIMAGE'];
    if (target == null) {
      throw Exception('Bu Linux kurulumu otomatik güncellenemez. Yeni sürümü indirip kurun.');
    }
    await file.copy(target);
    await Process.run('chmod', ['+x', target]);
    await Process.start(target, const [], mode: ProcessStartMode.detached);
    exit(0);
  }

  Future<void> _safeDelete(File f) async {
    try {
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}