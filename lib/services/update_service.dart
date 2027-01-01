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

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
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
  // Değişiklik listesi: {"yeni": [...], "değişen": [...], "silinen": [...]}
  final Map<String, List<String>> changelog;
  const UpdateInfo({
    required this.version,
    required this.build,
    required this.notes,
    required this.url,
    required this.sha256,
    required this.mandatory,
    this.changelog = const {},
  });
}

/// version.json içindeki changelog alanını okur (eksik ya da bozuksa boş döner)
Map<String, List<String>> parseChangelog(Object? raw) {
  final out = <String, List<String>>{};
  if (raw is! Map) return out;
  raw.forEach((key, value) {
    if (value is List) {
      out[key.toString()] = value.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList();
    }
  });
  return out;
}

class UpdateService {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

  HttpClient? _client;
  bool _cancelled = false;

  /// Manifest anahtarı. Android'de cihazın işlemcisine göre arm64 ya da armv7 seçilir.
  Future<String> get _platformKey async {
    if (Platform.isAndroid) {
      final abis = (await DeviceInfoPlugin().androidInfo).supportedAbis;
      return abis.contains('arm64-v8a') ? 'android_arm64' : 'android_armv7';
    }
    if (Platform.isWindows) return 'windows';
    return 'linux';
  }

  /// Yeni sürüm varsa bilgisini, yoksa null döner.
  Future<UpdateInfo?> checkForUpdate() async {
    final pkg = await PackageInfo.fromPlatform();
    final current = int.tryParse(pkg.buildNumber) ?? 0;

    final json = await _getJson(kUpdateManifestUrl);
    final build = (json['build'] as num?)?.toInt() ?? 0;
    final remoteVersion = json['version']?.toString() ?? '';
    final localVersion = pkg.version;
    // 1. kontrol: sürüm numarası yeni olmalı
    if (build <= current) return null;
    if (!_isNewerVersion(remoteVersion, localVersion)) return null;

    final entry = json[await _platformKey];
    if (entry is! Map) return null;
    final url = entry['url']?.toString() ?? '';
    final hash = entry['sha256']?.toString() ?? '';
    if (url.isEmpty) return null;
    // 2. kontrol: SHA-256 geçerli 64 karakterlik onaltılık değer olmalı
    if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hash)) return null;

    return UpdateInfo(
      version: json['version']?.toString() ?? '',
      build: build,
      notes: json['notes']?.toString() ?? '',
      url: url,
      sha256: hash.toLowerCase(),
      mandatory: json['mandatory'] == true,
      changelog: parseChangelog(json['changelog']),
    );
  }

  /// x.y.z biçimli iki sürümü karşılaştırır: remote yeniyse true
  bool _isNewerVersion(String remote, String local) {
    List<int> parts(String v) => v
        .split('+')
        .first
        .split('.')
        .map((p) => int.tryParse(p.trim()) ?? 0)
        .toList();
    final r = parts(remote);
    final l = parts(local);
    for (var i = 0; i < 3; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv != lv) return rv > lv;
    }
    return false;
  }

  /// Mevcut sürüm metni (ör. 1.0.5+6)
  // Değişiklik listesi bu sürüm için bir kez gösterilsin diye hatırlanır
  Future<File> _seenFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/changelog_seen.txt');
  }

  Future<bool> changelogSeen(String version) async {
    try {
      final f = await _seenFile();
      if (!await f.exists()) return false;
      return (await f.readAsString()).trim() == version;
    } catch (_) {
      return false;
    }
  }

  Future<void> markChangelogSeen(String version) async {
    try {
      final f = await _seenFile();
      await f.writeAsString(version);
    } catch (_) {}
  }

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
      // SHA-256 uymuyorsa dosya silinir ve kurulum yapılmaz
      if (digest.toString() != info.sha256) {
        await _safeDelete(file);
        throw Exception('Dosya doğrulanamadı. İndirme bozuk olabilir.');
      }
      onProgress(1);
      // Bağlantı zip ise içindeki kurulum dosyasını (APK / EXE / AppImage) çıkar
      if (info.url.toLowerCase().endsWith('.zip')) {
        final installer = await _extractInstaller(file);
        await _safeDelete(file);
        return installer;
      }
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

  /// Zip içinde ilk kurulum dosyasını bulup aynı klasöre yazar
  Future<File> _extractInstaller(File zip) async {
    final archive = ZipDecoder().decodeBytes(await zip.readAsBytes());
    for (final entry in archive.files) {
      if (!entry.isFile) continue;
      final n = entry.name.toLowerCase();
      if (n.endsWith('.apk') || n.endsWith('.exe') || n.endsWith('.appimage')) {
        final out = File('${zip.parent.path}/${entry.name.split('/').last}');
        await out.writeAsBytes(entry.content as List<int>, flush: true);
        return out;
      }
    }
    throw Exception('Zip içinde kurulum dosyası bulunamadı');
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