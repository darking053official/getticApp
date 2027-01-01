// ============================================================
// lib/core/app_settings.dart
// (.txt olarak verildi. Projeye eklerken adını app_settings.dart yapın.)
//
// Cihazda saklanan uygulama ayarları. Her alan gerçekten kullanılıyor:
//  - Görünüm: main.dart (tema, yazı boyutu)
//  - Gizlilik: chat_room_page (okundu bilgisi, yazıyor göstergesi)
//  - Bildirim: main.dart (ön plan bildirimleri)
//  - Medya: chat_room_page (otomatik yükleme) -> autoLoad(type)
//  - Güvenlik: main.dart (otomatik kilit süresi)
// ============================================================

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'quiet_hours.dart';

class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  static const String _p = 'settings_';

  SharedPreferences? _prefs;
  Future<void>? _loading;

  // ---- Görünüm ----
  bool useSystemTheme = true;
  String themeMode = 'Karanlık'; // 'Karanlık' | 'Aydınlık'
  double fontScale = 1.0; // 0.8 - 1.5
  String accentKey = 'violet'; // violet | blue | teal | pink | orange | green
  String fontKey = 'default'; // default | inter | poppins | nunito | lora | montserrat
  String darkPalette = 'classic'; // koyu tema paleti (AppColors.darkPalettes anahtarı)
  // ---- Erişilebilirlik ----
  bool boldText = false; // kalın yazı
  bool highContrast = false; // yüksek kontrast
  bool reduceMotion = false; // hareketi azalt

  // ---- Gizlilik ----
  bool showReadReceipts = true; // kapalıysa mesajlar okundu işaretlenmez
  bool showTypingIndicator = true;

  // ---- Bildirim ----
  bool inAppNotifications = true; // kapalıysa uygulama açıkken bildirim gösterilmez
  bool notifCallSound = true;
  bool notifCallVibrate = true;
  bool notifMessageSound = true;
  bool notifMessageVibrate = true;
  bool notifMessagePreview = true;
  bool detailedLog = false; // Ayrıntılı log: açıkken görüşme/bildirim logu kaydedilir ve gösterilir
  // Geliştirici: anbu141 <anbu141@disroot.org> — Sessiz saatler ayarları (GPL v3)
  // ---- Sessiz saatler: bu aralıkta mesaj bildirimleri gösterilmez (aramalar hariç) ----
  bool quietHoursEnabled = false;
  int quietHoursStart = QuietHours.defaultStart; // gece yarısından dakika (22:00)
  int quietHoursEnd = QuietHours.defaultEnd; // gece yarısından dakika (08:00)

  /// Sessiz saatler ayarı.
  QuietHours get quietHours => QuietHours(
        enabled: quietHoursEnabled,
        startMinute: quietHoursStart,
        endMinute: quietHoursEnd,
      );

  set quietHours(QuietHours q) {
    quietHoursEnabled = q.enabled;
    quietHoursStart = q.startMinute;
    quietHoursEnd = q.endMinute;
  }

  /// Şu an sessiz saatlerde miyiz?
  bool get isQuietNow => quietHours.isActiveAt(DateTime.now());

  // ---- Medya otomatik yükleme ----
  bool autoLoadPhotos = true;
  bool autoLoadVideos = false;
  bool autoLoadAudio = true;
  bool autoLoadFiles = false;
  // ---- Görüşme sesi ----
  bool callNoiseSuppression = true; // Grup/1:1 görüşmede gürültü engelleme varsayılanı
  bool notifSocialLikes = true;
  bool notifSocialComments = true;
  bool notifSocialShared = true;

  // ---- Güvenlik ----
  int autoLockMinutes = 2; // 0 = kapalı

  bool get isLoaded => _prefs != null;

  /// Birden çok kez çağrılabilir; yükleme yalnızca bir kez yapılır.
  Future<void> ensureLoaded() => _loading ??= _load();

  /// Bu medya türü otomatik yüklensin mi?
  bool autoLoad(String type) {
    switch (type) {
      case 'image':
      case 'gif':
        return autoLoadPhotos;
      case 'video':
        return autoLoadVideos;
      case 'audio':
        return autoLoadAudio;
      case 'file':
        return autoLoadFiles;
      default:
        return true;
    }
  }

  /// Bir ayarı değiştirir, kaydeder ve dinleyenleri uyarır.
  Future<void> update(VoidCallback change) async {
    change();
    notifyListeners();
    await _save();
    unawaited(pushToServer());
  }

  /// Ayarları hesaba bağlı olarak sunucuda saklar (uygulama silinse de kalır).
  Future<void> pushToServer() async {
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid == null) return;
      await Supabase.instance.client
          .from('profiles')
          .update({'app_prefs': toJson()}).eq('id', uid);
    } catch (_) {}
  }

  /// Oturum açılınca sunucudaki ayarları yerel ayarlara uygular.
  Future<void> pullFromServer() async {
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid == null) return;
      final row = await Supabase.instance.client
          .from('profiles')
          .select('app_prefs')
          .eq('id', uid)
          .maybeSingle();
      final j = row?['app_prefs'];
      if (j is Map && j.isNotEmpty) {
        await importJson(Map<String, dynamic>.from(j));
        notifyListeners();
      } else {
        await pushToServer();
      }
    } catch (_) {}
  }

  /// Tüm ayarları varsayılana döndürür.
  Future<void> reset() async {
    useSystemTheme = true;
    themeMode = 'Karanlık';
    fontScale = 1.0;
    showReadReceipts = true;
    showTypingIndicator = true;
    inAppNotifications = true;
    notifCallSound = true;
    notifCallVibrate = true;
    notifMessageSound = true;
    notifMessageVibrate = true;
    notifMessagePreview = true;
    detailedLog = false;
    quietHoursEnabled = false;
    quietHoursStart = QuietHours.defaultStart;
    quietHoursEnd = QuietHours.defaultEnd;
    autoLoadPhotos = true;
    autoLoadVideos = false;
    autoLoadAudio = true;
    autoLoadFiles = false;
    callNoiseSuppression = true;
    notifSocialLikes = true;
    notifSocialComments = true;
    notifSocialShared = true;
    autoLockMinutes = 2;
    boldText = false;
    highContrast = false;
    reduceMotion = false;
    notifyListeners();
    await _save();
  }

  /// Dışa aktarma için ayarların JSON karşılığı (şifre içermez).
  Map<String, dynamic> toJson() => {
        'useSystemTheme': useSystemTheme,
        'themeMode': themeMode,
        'accentKey': accentKey,
        'fontKey': fontKey,
        'darkPalette': darkPalette,
        'fontScale': fontScale,
        'showReadReceipts': showReadReceipts,
        'showTypingIndicator': showTypingIndicator,
        'inAppNotifications': inAppNotifications,
        'notifCallSound': notifCallSound,
        'notifCallVibrate': notifCallVibrate,
        'notifMessageSound': notifMessageSound,
        'notifMessageVibrate': notifMessageVibrate,
        'notifMessagePreview': notifMessagePreview,
        'detailedLog': detailedLog,
        'quietHoursEnabled': quietHoursEnabled,
        'quietHoursStart': quietHoursStart,
        'quietHoursEnd': quietHoursEnd,
        'autoLoadPhotos': autoLoadPhotos,
        'autoLoadVideos': autoLoadVideos,
        'autoLoadAudio': autoLoadAudio,
        'autoLoadFiles': autoLoadFiles,
        'callNoiseSuppression': callNoiseSuppression,
        'notifSocialLikes': notifSocialLikes,
        'notifSocialComments': notifSocialComments,
        'notifSocialShared': notifSocialShared,
        'autoLockMinutes': autoLockMinutes,
        'boldText': boldText,
        'highContrast': highContrast,
        'reduceMotion': reduceMotion,
      };

  /// İçe aktarma: geçerli alanları uygular, bilinmeyenleri yok sayar.
  Future<void> importJson(Map<String, dynamic> j) async {
    bool b(String k, bool d) => j[k] is bool ? j[k] as bool : d;
    String s(String k, String d) => j[k] is String ? j[k] as String : d;

    final theme = s('themeMode', themeMode);
    accentKey = s('accentKey', accentKey);
    fontKey = s('fontKey', fontKey);
    darkPalette = s('darkPalette', darkPalette);
    final scale = j['fontScale'] is num ? (j['fontScale'] as num).toDouble() : fontScale;
    final lock = j['autoLockMinutes'] is num ? (j['autoLockMinutes'] as num).toInt() : autoLockMinutes;

    useSystemTheme = b('useSystemTheme', useSystemTheme);
    themeMode = (theme == 'Karanlık' || theme == 'Aydınlık') ? theme : themeMode;
    fontScale = scale.clamp(0.8, 1.5).toDouble();
    showReadReceipts = b('showReadReceipts', showReadReceipts);
    showTypingIndicator = b('showTypingIndicator', showTypingIndicator);
    inAppNotifications = b('inAppNotifications', inAppNotifications);
    notifCallSound = b('notifCallSound', notifCallSound);
    notifCallVibrate = b('notifCallVibrate', notifCallVibrate);
    notifMessageSound = b('notifMessageSound', notifMessageSound);
    notifMessageVibrate = b('notifMessageVibrate', notifMessageVibrate);
    notifMessagePreview = b('notifMessagePreview', notifMessagePreview);
    detailedLog = b('detailedLog', detailedLog);
    final qh = QuietHours.fromJson({
      'enabled': b('quietHoursEnabled', quietHoursEnabled),
      'start': j['quietHoursStart'],
      'end': j['quietHoursEnd'],
    }, fallback: quietHours);
    quietHours = qh;
    autoLoadPhotos = b('autoLoadPhotos', autoLoadPhotos);
    autoLoadVideos = b('autoLoadVideos', autoLoadVideos);
    autoLoadAudio = b('autoLoadAudio', autoLoadAudio);
    autoLoadFiles = b('autoLoadFiles', autoLoadFiles);
    callNoiseSuppression = b('callNoiseSuppression', callNoiseSuppression);
    notifSocialLikes = b('notifSocialLikes', notifSocialLikes);
    notifSocialComments = b('notifSocialComments', notifSocialComments);
    notifSocialShared = b('notifSocialShared', notifSocialShared);
    autoLockMinutes = const [0, 1, 2, 5, 15].contains(lock) ? lock : autoLockMinutes;
    boldText = b('boldText', boldText);
    highContrast = b('highContrast', highContrast);
    reduceMotion = b('reduceMotion', reduceMotion);

    notifyListeners();
    await _save();
  }

  // ----------------------------------------------------------
  // Depolama
  // ----------------------------------------------------------
  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      _prefs = p;

      bool b(String k, bool d) => p.getBool('$_p$k') ?? d;
      String s(String k, String d) => p.getString('$_p$k') ?? d;

      useSystemTheme = b('useSystemTheme', useSystemTheme);
      themeMode = s('themeMode', themeMode);
      accentKey = s('accentKey', accentKey);
      fontKey = s('fontKey', fontKey);
      darkPalette = s('darkPalette', darkPalette);
      fontScale = (p.getDouble('${_p}fontScale') ?? fontScale).clamp(0.8, 1.5).toDouble();
      showReadReceipts = b('showReadReceipts', showReadReceipts);
      showTypingIndicator = b('showTypingIndicator', showTypingIndicator);
      inAppNotifications = b('inAppNotifications', inAppNotifications);
      notifCallSound = b('notifCallSound', notifCallSound);
      notifCallVibrate = b('notifCallVibrate', notifCallVibrate);
      notifMessageSound = b('notifMessageSound', notifMessageSound);
      notifMessageVibrate = b('notifMessageVibrate', notifMessageVibrate);
      notifMessagePreview = b('notifMessagePreview', notifMessagePreview);
      detailedLog = b('detailedLog', detailedLog);
      final qh = QuietHours.fromJson({
        'enabled': b('quietHoursEnabled', quietHoursEnabled),
        'start': p.getInt('${_p}quietHoursStart'),
        'end': p.getInt('${_p}quietHoursEnd'),
      }, fallback: quietHours);
      quietHours = qh;
      autoLoadPhotos = b('autoLoadPhotos', autoLoadPhotos);
      autoLoadVideos = b('autoLoadVideos', autoLoadVideos);
      autoLoadAudio = b('autoLoadAudio', autoLoadAudio);
      autoLoadFiles = b('autoLoadFiles', autoLoadFiles);
      callNoiseSuppression = b('callNoiseSuppression', callNoiseSuppression);
      notifSocialLikes = b('notifSocialLikes', notifSocialLikes);
      notifSocialComments = b('notifSocialComments', notifSocialComments);
      notifSocialShared = b('notifSocialShared', notifSocialShared);
      autoLockMinutes = p.getInt('${_p}autoLockMinutes') ?? autoLockMinutes;
      boldText = b('boldText', boldText);
      highContrast = b('highContrast', highContrast);
      reduceMotion = b('reduceMotion', reduceMotion);

      notifyListeners();
    } catch (_) {
      // Okunamazsa varsayılanlarla devam et
    }
  }

  Future<void> _save() async {
    try {
      final p = _prefs ?? await SharedPreferences.getInstance();
      _prefs = p;

      await p.setBool('${_p}useSystemTheme', useSystemTheme);
      await p.setString('${_p}themeMode', themeMode);
      await p.setString('${_p}accentKey', accentKey);
      await p.setString('${_p}fontKey', fontKey);
      await p.setString('${_p}darkPalette', darkPalette);
      await p.setDouble('${_p}fontScale', fontScale);
      await p.setBool('${_p}showReadReceipts', showReadReceipts);
      await p.setBool('${_p}showTypingIndicator', showTypingIndicator);
      await p.setBool('${_p}inAppNotifications', inAppNotifications);
      await p.setBool('${_p}notifCallSound', notifCallSound);
      await p.setBool('${_p}notifCallVibrate', notifCallVibrate);
      await p.setBool('${_p}notifMessageSound', notifMessageSound);
      await p.setBool('${_p}notifMessageVibrate', notifMessageVibrate);
      await p.setBool('${_p}notifMessagePreview', notifMessagePreview);
      await p.setBool('${_p}detailedLog', detailedLog);
      await p.setBool('${_p}quietHoursEnabled', quietHoursEnabled);
      await p.setInt('${_p}quietHoursStart', quietHoursStart);
      await p.setInt('${_p}quietHoursEnd', quietHoursEnd);
      await p.setBool('${_p}autoLoadPhotos', autoLoadPhotos);
      await p.setBool('${_p}autoLoadVideos', autoLoadVideos);
      await p.setBool('${_p}autoLoadAudio', autoLoadAudio);
      await p.setBool('${_p}autoLoadFiles', autoLoadFiles);
      await p.setBool('${_p}callNoiseSuppression', callNoiseSuppression);
      await p.setBool('${_p}notifSocialLikes', notifSocialLikes);
      await p.setBool('${_p}notifSocialComments', notifSocialComments);
      await p.setBool('${_p}notifSocialShared', notifSocialShared);
      await p.setInt('${_p}autoLockMinutes', autoLockMinutes);
      await p.setBool('${_p}boldText', boldText);
      await p.setBool('${_p}highContrast', highContrast);
      await p.setBool('${_p}reduceMotion', reduceMotion);
    } catch (_) {
      // Yazılamazsa bir sonraki değişiklikte tekrar denenir
    }
  }
}