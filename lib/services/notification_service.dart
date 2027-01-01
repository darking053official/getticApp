// ============================================================
// lib/services/notification_service.dart
// (.txt olarak verildi. Projeye eklerken adını notification_service.dart yapın.)
//
// Ayarlara bağlı bildirimler:
//  - Mesaj sesi / titreşimi / önizleme (notifMessageSound / notifMessageVibrate / notifMessagePreview)
//  - Arama zil sesi / titreşimi (notifCallSound / notifCallVibrate)
//
// Android kanal ses ve titreşimi sonradan değiştirilemez. Bu yüzden her ayar
// kombinasyonu için ayrı kanal oluşturulur ve açılışta hepsi hazırlanır:
//   gettic_messages_s{0|1}v{0|1}   gettic_calls_s{0|1}v{0|1}
// Sunucu (message-push, meet-push) aynı kimlikleri android_channel_id olarak gönderir.
//
// Simgeler (android/app/src/main/res/drawable):
//   ic_stat_gettic        mesaj ve genel bildirimler
//   ic_stat_gettic_meet   arama bildirimleri
// Zil sesi: res/raw/ringtone.ogg, bildirim sesi: res/raw/notification.ogg
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../core/app_settings.dart';
import 'meet_log.dart';
import '../core/design_tokens.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  static const String actionAccept = 'accept';
  static const String actionDecline = 'decline';
  // Mesaj bildirimi düğmeleri (payload = conversationId)
  static const String actionRead = 'read';
  static const String actionReply = 'reply';

  static const String _iconMessage = 'ic_stat_gettic';
  static const String _iconCall = 'ic_stat_gettic_meet';
  static const Color _brand = AppBrand.c52525B;

  // Kanal kimlikleri (sunucuyla aynı kalıp)
  static String messageChannelId({required bool sound, required bool vibrate}) =>
      'gettic_messages_s${sound ? 1 : 0}v${vibrate ? 1 : 0}';
  static String callChannelId({required bool sound, required bool vibrate}) =>
      'gettic_calls_s${sound ? 1 : 0}v${vibrate ? 1 : 0}';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  void Function(NotificationResponse)? _onResponse;
  bool _ready = false;

  Future<void> initialize({void Function(NotificationResponse)? onResponse}) async {
    if (onResponse != null) _onResponse = onResponse;
    if (_ready) return;

    tz.initializeTimeZones();

    const android = AndroidInitializationSettings(_iconMessage);
    const linux = LinuxInitializationSettings(defaultActionName: 'Gettic\'te aç');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _plugin.initialize(
      const InitializationSettings(
        android: android,
        iOS: ios,
        linux: linux,
      ),
      onDidReceiveNotificationResponse: (r) {
        final cb = _onResponse;
        if (cb != null) cb(r);
      },
    );

    _ready = true;
    await _requestPermissions();
    await _createAllChannels();
  }

  /// Bildirim izni var mı? Yoksa gösterim denenmez (hata ve gereksiz çağrı olmasın).
  Future<bool> _allowed() async {
    // Servis henüz başlatılmadıysa önce başlat (kanallar olmadan gösterim çalışmaz)
    if (!_ready) {
      try {
        await initialize();
      } catch (_) {
        return true; // başlatılamadıysa gösterimi dene, hata yakalanır
      }
    }
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        final enabled = await android.areNotificationsEnabled();
        return enabled ?? false;
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        final opts = await ios.checkPermissions();
        return opts?.isEnabled ?? false;
      }
    } catch (_) {
      // Kontrol edilemiyorsa gösterimi dene, hata yakalanır
      return true;
    }
    return true;
  }

  /// Kullanıcıdan bildirim izni ister. İzin verildiyse true döner.
  Future<bool> requestPermission() async {
    try {
      await _requestPermissions();
    } catch (_) {}
    return _allowed();
  }

  Future<void> _requestPermissions() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();

    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    await ios?.requestPermissions(alert: true, badge: true, sound: true);
  }

  /// Bütün ayar kombinasyonlarının kanallarını önceden oluşturur.
  /// Böylece sunucudan gelen push, ayara uygun kanalla gösterilir.
  Future<void> _createAllChannels() async {
    for (final sound in [true, false]) {
      for (final vibrate in [true, false]) {
        await _channel(
          base: 'gettic_messages',
          name: 'Mesaj bildirimleri',
          importance: Importance.high,
          sound: sound,
          vibrate: vibrate,
          description: 'Yeni mesaj bildirimleri',
        );
        await _channel(
          base: 'gettic_calls',
          name: 'Gelen aramalar',
          importance: Importance.max,
          sound: sound,
          vibrate: vibrate,
          description: 'Gelen sesli ve görüntülü aramalar',
        );
      }
    }
  }

  int idFor(String key) => key.hashCode & 0x7fffffff;

  /// Ayar kombinasyonuna göre kanal oluşturur (varsa dokunmaz).
  Future<String> _channel({
    required String base,
    required String name,
    required Importance importance,
    required bool sound,
    required bool vibrate,
    String? description,
  }) async {
    final id = '${base}_s${sound ? 1 : 0}v${vibrate ? 1 : 0}';
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(AndroidNotificationChannel(
      id,
      name,
      description: description,
      importance: importance,
      playSound: sound,
      sound: sound
          ? (base == 'gettic_calls'
              ? const RawResourceAndroidNotificationSound('ringtone')
              : base == 'gettic_messages'
                  ? const RawResourceAndroidNotificationSound('notification')
                  : null)
          : null,
      enableVibration: vibrate,
    ));
    return id;
  }

  // ----------------------------------------------------------
  // Mesaj (uygulama açık değilken yerel bildirim)
  // Tek bildirim: aynı sohbet için kimlik sabit, yeni mesaj eskisinin yerine geçer.
  // ----------------------------------------------------------
  Future<void> showMessage({
    required String key,
    required String title,
    required String body,
    String? payload,
  }) async {
    final s = AppSettings.instance;
    // Geliştirici: anbu141 <anbu141@disroot.org> — Sessiz saatler (GPL v3)
    // Sessiz saatler: bu aralıkta mesaj bildirimi gösterilmez (aramalar etkilenmez)
    if (s.quietHours.isActiveAt(DateTime.now())) return;
    final channelId = await _channel(
      base: 'gettic_messages',
      name: 'Mesaj bildirimleri',
      importance: Importance.high,
      sound: s.notifMessageSound,
      vibrate: s.notifMessageVibrate,
      description: 'Yeni mesaj bildirimleri',
    );

    if (!await _allowed()) return;
    await _plugin.show(
      idFor(key),
      title,
      s.notifMessagePreview ? body : 'Yeni mesaj',
      NotificationDetails(
        linux: const LinuxNotificationDetails(),
        android: AndroidNotificationDetails(
          channelId,
          'Mesaj bildirimleri',
          channelDescription: 'Yeni mesaj bildirimleri',
          importance: Importance.high,
          priority: Priority.high,
          playSound: s.notifMessageSound,
          enableVibration: s.notifMessageVibrate,
          icon: _iconMessage,
          color: _brand,
          category: AndroidNotificationCategory.message,
          onlyAlertOnce: false,
          actions: const <AndroidNotificationAction>[
            AndroidNotificationAction(actionRead, 'Okundu olarak işaretle',
                showsUserInterface: false, cancelNotification: true),
            AndroidNotificationAction(actionReply, 'Yanıtla',
                showsUserInterface: true),
          ],
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: s.notifMessageSound,
        ),
      ),
      payload: payload,
    );
  }

  // ----------------------------------------------------------
  // Gelen arama (Cevapla / Reddet, 40 sn)
  // ----------------------------------------------------------
  Future<void> showIncomingCall({
    required String callId,
    required String fromName,
    required bool video,
  }) async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final enabled = await android?.areNotificationsEnabled();
      MeetLog.add('N', 'gelen arama bildirimi: izin=$enabled from=$fromName');
      await _showIncomingCallInner(callId: callId, fromName: fromName, video: video);
      MeetLog.add('N', 'gelen arama bildirimi gönderildi');
    } catch (e) {
      MeetLog.add('N', 'gelen arama bildirimi HATA: $e');
    }
  }

  Future<void> _showIncomingCallInner({
    required String callId,
    required String fromName,
    required bool video,
  }) async {
    final s = AppSettings.instance;
    final channelId = await _channel(
      base: 'gettic_calls',
      name: 'Gelen aramalar',
      importance: Importance.max,
      sound: s.notifCallSound,
      vibrate: s.notifCallVibrate,
      description: 'Gelen sesli ve görüntülü aramalar',
    );

    if (!await _allowed()) return;
    await _plugin.show(
      idFor(callId),
      video ? 'Görüntülü arama' : 'Sesli arama',
      '$fromName arıyor',
      NotificationDetails(
        linux: const LinuxNotificationDetails(),
        android: AndroidNotificationDetails(
          channelId,
          'Gelen aramalar',
          channelDescription: 'Gelen sesli ve görüntülü aramalar',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.call,
          playSound: s.notifCallSound,
          enableVibration: s.notifCallVibrate,
          icon: _iconCall,
          color: _brand,
          ongoing: true,
          autoCancel: false,
          timeoutAfter: 40000,
          actions: const <AndroidNotificationAction>[
            AndroidNotificationAction(actionAccept, 'Cevapla', showsUserInterface: true),
            AndroidNotificationAction(actionDecline, 'Reddet',
                showsUserInterface: true, cancelNotification: true),
          ],
        ),
        iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true),
      ),
      payload: callId,
    );
  }

  Future<void> showMissedCall({
    required String callId,
    required String fromName,
    required bool video,
  }) async {
    final channelId = await _channel(
      base: 'gettic_missed',
      name: 'Cevapsız aramalar',
      importance: Importance.defaultImportance,
      sound: true,
      vibrate: true,
    );
    if (!await _allowed()) return;
    await _plugin.show(
      idFor('missed-$callId'),
      'Cevapsız arama',
      '$fromName ${video ? 'görüntülü' : 'sesli'} aradı',
      NotificationDetails(
        linux: const LinuxNotificationDetails(),
        android: AndroidNotificationDetails(
          channelId,
          'Cevapsız aramalar',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          icon: _iconCall,
          color: _brand,
          autoCancel: true,
        ),
        iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true),
      ),
      payload: callId,
    );
  }

  Future<void> cancelCall(String callId) => _plugin.cancel(idFor(callId));

  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    String? payload,
  }) async {
    if (!await _allowed()) return;
    return _plugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(scheduledTime, tz.local),
      NotificationDetails(
        linux: const LinuxNotificationDetails(),
        android: AndroidNotificationDetails(
          messageChannelId(sound: true, vibrate: true),
          'Mesaj bildirimleri',
          importance: Importance.high,
          priority: Priority.high,
          icon: _iconMessage,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: payload,
    );
  }

  Future<void> cancelAll() => _plugin.cancelAll();

  Future<void> cancel(int id) => _plugin.cancel(id);
}