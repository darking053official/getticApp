// ============================================================
// lib/main.dart
// (.txt olarak verildi. Projeye eklerken adını main.dart yapın.)
//
// Açılış sırası:
//  1) Yalnızca oturum ve ayar için gereken adımlar beklenir (zaman aşımlı, hata yakalamalı)
//  2) runApp: uygulama hemen açılır
//  3) Bildirim, masaüstü bildirimi ve OneSignal arka planda başlar (açılışı beklemez)
//
// Ayar bağlantıları:
//  - Tema / yazı boyutu: AppSettings -> MaterialApp
//  - Otomatik kilit: uygulama arka plana gidince AppSettings.autoLockMinutes kontrol edilir
//  - Uygulama içi bildirim: AppSettings.inAppNotifications
// ============================================================

import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;
import 'package:path_provider/path_provider.dart';

import 'package:cryptography_flutter/cryptography_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:window_manager/window_manager.dart';

import 'widgets/desktop_title_bar.dart';

import 'core/app_settings.dart';
import 'core/data_providers.dart';
import 'core/app_state.dart';
import 'core/constants.dart';
import 'core/security.dart';
import 'core/theme.dart';
import 'pages/chat_list_page.dart';
import 'pages/auth_page.dart';
import 'services/presence_service.dart';
import 'services/cloud_vaults.dart';
import 'services/meet_service.dart';
import 'services/chat_lock_service.dart';
import 'services/app_lock.dart';
import 'services/desktop_notifier.dart';
import 'services/notification_privacy.dart';
import 'services/meet_push_handler.dart';
import 'services/ban_watcher.dart';
import 'services/notification_service.dart';
import 'core/design_tokens.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'services/reminder_service.dart';
import 'services/board_store.dart';
import 'pages/setup_page.dart';

/// Oturum durumu: mevcut oturum hemen yayınlanır, sonra olaylar dinlenir.
/// Böylece olay gecikse ya da gelmese bile splash ekranı takılı kalmaz.
final authStateProvider = StreamProvider<AuthState>((ref) async* {
  final auth = Supabase.instance.client.auth;
  yield AuthState(AuthChangeEvent.initialSession, auth.currentSession);
  yield* auth.onAuthStateChange;
});

// ==========================================
// ONESIGNAL APP ID
// ==========================================
const String oneSignalAppId = "87e2dd8a-b811-49f7-b637-589f3a74d6fe";

Future<T?> _safe<T>(String label, Future<T> Function() action,
    {Duration timeout = const Duration(seconds: 5)}) async {
  try {
    return await action().timeout(timeout);
  } catch (e) {
    debugPrint('$label hatası: $e');
    return null;
  }
}

// Hata günlüğü: hatalar gettic_crash.log dosyasına yazılır, ekranda da görünür.
Future<void> _logCrash(String where, Object error, StackTrace? stack) async {
  final line = '[${DateTime.now().toIso8601String()}] $where: $error\n${stack ?? ''}\n\n';
  debugPrint(line);
  try {
    final dir = await getApplicationSupportDirectory();
    final f = File('${dir.path}/gettic_crash.log');
    await f.writeAsString(line, mode: FileMode.append, flush: true);
  } catch (_) {}
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Yakalanmamış hatalar: günlüğe yaz
  FlutterError.onError = (details) {
    _logCrash('FlutterError', details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    _logCrash('Platform', error, stack);
    return true;
  };
  // Hata olan widget'ı boş bırakmak yerine hatayı göster
  ErrorWidget.builder = (details) => Material(
        color: const Color(0xFF000000),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Hata: ${details.exceptionAsString()}',
            style: const TextStyle(color: Color(0xFFF4F4F5), fontSize: 13),
          ),
        ),
      );

  // Pano verileri (hatırlatıcı, not, yapılacaklar) önce yüklenir
  await BoardStore.init();

  // Windows ve Linux: sistem başlığı gizlenir, uygulamanın kendi başlık çubuğu kullanılır
  if (isDesktopShell) {
    await windowManager.ensureInitialized();
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(
        size: Size(1200, 760),
        minimumSize: Size(900, 600),
        center: true,
        titleBarStyle: TitleBarStyle.hidden,
      ),
      () async {
        // Sistem çerçevesi ve düğmeleri (Windows ve Linux) tamamen kaldırılır;
        // yalnızca uygulamanın başlık çubuğu kalır. Linux'ta GTK başlığını da kaldırır.
        await windowManager.setAsFrameless();
        await windowManager.show();
        await windowManager.focus();
      },
    );
  }

  // Açılışı kilitleyebilecek adımlar: zaman aşımı ve hata yakalama
  await _safe('AppLock', () => AppLock.instance.load());

  // Parola türetme işlemini yerel kripto kütüphanesine bağla (daha hızlı)
  try {
    FlutterCryptography.enable();
  } catch (e) {
    debugPrint('Kripto hatası: $e');
  }

  await _safe('Tarih biçimi', () => initializeDateFormatting('tr_TR', null));

  await _safe(
    'Supabase',
    () => Supabase.initialize(
      url: AppConstants.supabaseUrl,
      anonKey: AppConstants.supabaseAnonKey,
    ),
    timeout: const Duration(seconds: 10),
  );

  await _safe('Ayarlar', () => AppSettings.instance.ensureLoaded());

  // Google Auth callback (web)
  final code = Uri.base.queryParameters['code'];
  if (code != null && code.isNotEmpty) {
    await _safe('Auth callback',
        () => Supabase.instance.client.auth.exchangeCodeForSession(code));
  }

  WidgetsBinding.instance.addObserver(_AppLifecycleObserver());

  runApp(const ProviderScope(child: GetticApp()));

  // Açılıştan sonra arka plan servisleri (uygulamayı beklemez)
  unawaited(_initBackground());
}

/// Bildirim, masaüstü bildirimi ve OneSignal: uygulama açıldıktan sonra çalışır.
Future<void> _initBackground() async {
    // Hatırlatıcılar: uygulama açıkken vakti gelince gösterilir
    unawaited(ReminderService.instance.start());
  await _safe(
    'Bildirim',
    () => NotificationService().initialize(
      onResponse: MeetService.instance.onNotificationResponse,
    ),
    timeout: const Duration(seconds: 15),
  );

  await _safe('Masaüstü bildirimi', () => DesktopNotifier.init());

  try {
    OneSignal.initialize(oneSignalAppId);
    registerMeetPushHandlers();
    unawaited(OneSignal.Notifications.requestPermission(true));

    final currentUser = Supabase.instance.client.auth.currentUser;
    if (currentUser != null) {
      OneSignal.login(currentUser.id);
      AppState().setCurrentUserId(currentUser.id);
      unawaited(NotificationPrivacy.load());
    }

    // Uygulama açıkken bildirim gösterilmez (mesaj ve arama uygulama içinde görünür)
    OneSignal.Notifications.addForegroundWillDisplayListener((event) {
      event.preventDefault();
    });
  } catch (e) {
    debugPrint('OneSignal hatası: $e');
  }
}

// ==========================================
// UYGULAMA KÖKÜ
// ==========================================
class GetticApp extends ConsumerWidget {
  const GetticApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Ayarlar veri sağlayıcıdan izlenir (data_providers.dart)
    final s = ref.watch(appSettingsProvider);

    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        return MaterialApp(
          title: AppConstants.appName,
          navigatorKey: appNavigatorKey,
          debugShowCheckedModeBanner: false,
          // Tek tema: AMOLED koyu (saf siyah zemin). Açık tema ve paletler kaldırıldı.
          theme: AppTheme.build(
            brightness: Brightness.dark,
            accent: s.accentKey,
            font: s.fontKey,
          ),
          darkTheme: AppTheme.build(
            brightness: Brightness.dark,
            accent: s.accentKey,
            font: s.fontKey,
          ),
          themeMode: ThemeMode.dark,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            final scaled = MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(s.fontScale),
                boldText: s.boldText,
                highContrast: s.highContrast,
                disableAnimations: s.reduceMotion,
              ),
              child: child ?? const SizedBox.shrink(),
            );
            // Windows ve Linux: uygulamanın kendi başlık çubuğu en üstte
            if (!isDesktopShell) return scaled;
            return WindowResizeFrame(
              child: Column(
                children: [
                  const DesktopTitleBar(),
                  Expanded(child: scaled),
                ],
              ),
            );
          },
          // Türkçe arayüz: tarih/saat seçicileri ve sistem metinleri
          locale: const Locale('tr'),
          supportedLocales: const [Locale('tr'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          // İlk açılışta kurulum ekranı, sonra giriş akışı
          home: setupDone ? const AuthWrapper() : const SetupPage(next: AuthWrapper()),
        );
      },
    );
  }
}

// ==========================================
// UYGULAMA HAYAT DÖNGÜSÜ + OTOMATİK KİLİT
// ==========================================
class _AppLifecycleObserver extends WidgetsBindingObserver {
  DateTime? _pausedAt;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (state == AppLifecycleState.resumed) {
      PresenceService.instance.start();
      AppState().setAppInForeground(true);
      _applyAutoLock();
      MeetService.instance.onAppResumed();
      final navCtx = appNavigatorKey.currentContext;
      if (navCtx != null) AppLock.instance.onResume(navCtx);
    } else if (state == AppLifecycleState.paused) {
      PresenceService.instance.stop();
      AppState().setAppInForeground(false);
      _pausedAt = DateTime.now();
      ChatLock.instance.lockSession();
      AppLock.instance.markPaused();
    }
  }

  /// Arka planda ayarlanan süreden uzun kalındıysa kasayı kilitler.
  void _applyAutoLock() {
    final minutes = AppSettings.instance.autoLockMinutes;
    final pausedAt = _pausedAt;
    _pausedAt = null;

    if (minutes <= 0 || pausedAt == null) return;
    if (DateTime.now().difference(pausedAt) >= Duration(minutes: minutes)) {
      CloudVaults.lockAll();
    }
  }
}

// ==========================================
// AUTH WRAPPER
// ==========================================
class AuthWrapper extends ConsumerStatefulWidget {
  const AuthWrapper({super.key});

  @override
  ConsumerState<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends ConsumerState<AuthWrapper> {
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();

    // Uygulama zaten oturumluysa gelen çağrı dinlemesini hemen başlat
    if (Supabase.instance.client.auth.currentUser != null) {
      BanWatcher.start(Supabase.instance.client.auth.currentUser!.id);
      AppSettings.instance.pullFromServer();
      MeetService.instance.startListening();
    }

    _authSubscription =
        Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final event = data.event;
      final userId = data.session?.user.id;

      if (event == AuthChangeEvent.signedIn && userId != null) {
        unawaited(NotificationPrivacy.load());
        OneSignal.login(userId);
        AppState().setCurrentUserId(userId);
        BanWatcher.start(userId);
        AppSettings.instance.pullFromServer();
        MeetService.instance.startListening();
      } else if (event == AuthChangeEvent.signedOut) {
        BanWatcher.stop();
        OneSignal.logout();
        AppState().reset();
        MeetService.instance.stopListening();
        CloudVaults.lockAll();
      }
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authStateAsync = ref.watch(authStateProvider);

    return authStateAsync.when(
      loading: () => const SplashScreen(),
      error: (_, __) => Scaffold(
        body: Center(
          child: Text(
            'Bağlantı hatası',
            style: TextStyle(color: context.appColors.textPrimary),
          ),
        ),
      ),
      data: (authState) => authState.session == null
          ? const AuthPage()
          : const ChatListPage(),
    );
  }
}

// ==========================================
// SPLASH SCREEN
// ==========================================
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;

    return Scaffold(
      backgroundColor: c.background,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              'assets/logo.png',
              width: 100,
              height: 100,
              errorBuilder: (_, __, ___) =>
                  Icon(AppIcons.messageCircle, size: 100, color: c.primary),
            ),
            const SizedBox(height: AppSpace.s24),
            Text(
              'Gettic',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: c.textPrimary,
                letterSpacing: -1,
              ),
            ),
            const SizedBox(height: 48),
            CircularProgressIndicator(color: c.primary),
          ],
        ),
      ),
    );
  }
}