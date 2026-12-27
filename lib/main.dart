import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/app_config.dart';
import 'core/navigation/navigation_observer.dart';
import 'core/services/app_session_tracker_service.dart';
import 'core/services/auth_helper.dart';
import 'core/services/auth_session_manager.dart';
import 'core/services/deep_link_service.dart';
import 'core/services/notification_service.dart';
import 'core/services/secure_local_storage.dart';
import 'core/services/theme_service.dart';
import 'core/services/zev_text_scale_service.dart';
import 'features/wallet/services/zev_wallet_service.dart';
import 'core/services/user_presence_service.dart';
import 'core/services/zev_country_lock_service.dart';
import 'core/services/zev_pip_service.dart';
import 'core/services/zev_realtime_sync_service.dart';
import 'core/services/zev_rtc_service.dart';
import 'core/services/zev_security_lock_service.dart';
import 'core/theme/zev_theme.dart';
import 'core/utils/responsive_layout_helper.dart';
import 'core/utils/system_ui_helper.dart';
import 'core/widgets/zev_app_lock_overlay.dart';
import 'features/calls/widgets/zev_floating_call_banner.dart';
import 'features/games/services/game_service.dart';
import 'features/profile/widgets/profile_anthem_capsule.dart';
import 'features/splash/screens/zev_splash_screen.dart';
import 'features/wallet/services/zev_currency_service.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // High-performance image cache tuning for silky smooth 120 FPS scrolling
  PaintingBinding.instance.imageCache.maximumSizeBytes = 250 << 20; // 250 MB
  PaintingBinding.instance.imageCache.maximumSize = 500;

  // 1. Initialize High-Performance Theme Service & Text Scaling (Auto-detects sensor and scales)
  await ThemeService.instance.init();
  await ZevTextScaleService.instance.init();

  // 2. Enable Full-Screen Immersive Mode & Hide System Navigation Bar
  await SystemUiHelper.enableFullScreen(
    isDark: ThemeService.instance.isDarkMode,
  );

  // 3. Initialize OS-encrypted Supabase session storage (Keystore / Keychain)
  final secureStorage = SecureLocalStorage(
    persistSessionKey: AppConfig.supabasePersistSessionKey,
  );
  await secureStorage.initialize();

  // 3. Initialize Supabase with public build-time config & encrypted session storage
  for (int attempt = 1; attempt <= 3; attempt++) {
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabasePublishableKey,
        authOptions: FlutterAuthClientOptions(
          localStorage: secureStorage,
          detectSessionInUri: true,
        ),
      );
      break;
    } catch (e) {
      debugPrint('Supabase initialization attempt $attempt failed: $e');
      if (attempt < 3) {
        await Future.delayed(const Duration(milliseconds: 200));
      }
    }
  }

  // 4. Initialize Auth Session Lifecycle Manager (singleflight token refresh)
  AuthSessionManager.instance.init();

  // 5. Initialize Push Notifications & IP-based EUR Currency Detection
  unawaited(NotificationService().initPushNotifications());
  unawaited(ZevCurrencyService.instance.initialize());

  // 6. Initial home is the flagship cinematic animated ZEV splash screen
  runApp(const ZevApp(home: ZevSplashScreen()));
}

class ZevApp extends StatefulWidget {
  final Widget home;
  const ZevApp({super.key, required this.home});

  @override
  State<ZevApp> createState() => _ZevAppState();
}

class _ZevAppState extends State<ZevApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemUiHelper.enableFullScreen(isDark: ThemeService.instance.isDarkMode);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      UserPresenceService.instance.startPresenceHeartbeat();
      ZevPipService.instance.init();
      ZevRealtimeSyncService.instance.init();
      unawaited(ZevSecurityLockService.instance.init());
      unawaited(ZevCountryLockService.instance.init());
      unawaited(AppSessionTrackerService.instance.init());
      unawaited(GameService.instance.loadCatalog());
      if (Supabase.instance.client.auth.currentUser != null) {
        unawaited(ZevWalletService.instance.initialize());
      }
      DeepLinkService.instance.init();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppSessionTrackerService.instance.dispose();
    UserPresenceService.instance.stopPresenceHeartbeat();
    DeepLinkService.instance.dispose();
    AuthSessionManager.instance.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      NotificationService.isAppInForeground = true;
      SystemUiHelper.enableFullScreen(isDark: ThemeService.instance.isDarkMode);
      ZevSecurityLockService.instance.onAppResumed();
      unawaited(AuthSessionManager.instance.ensureValidSession());
      unawaited(AuthHelper.syncCurrentUserFcmTokenIfLoggedIn());
      NotificationService().startRealtimeNotifications();
      ZevRtcService.instance.startIncomingCallListener();
      final currentUid = Supabase.instance.client.auth.currentUser?.id;
      if (currentUid != null && currentUid.isNotEmpty) {
        ZevRealtimeSyncService.instance.startSync(currentUid);
      }
      UserPresenceService.instance.updatePresence(isOnline: true);
      unawaited(ZevCountryLockService.instance.syncPresence());
      AppSessionTrackerService.instance.onAppResumed();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      // Screen turned off, phone locked, or app minimized -> immediately silence profile anthem
      ProfileAnthemCapsule.stopActiveAnthem();
      NotificationService.isAppInForeground = false;
      if (state == AppLifecycleState.paused) {
        ZevSecurityLockService.instance.onAppPaused();
      }
      final isCallActive = ZevRtcService.instance.activeCallId != null ||
          ZevRtcService.instance.isCallMinimized;
      if (!isCallActive) {
        UserPresenceService.instance.updatePresence(isOnline: false);
      }
      if (state != AppLifecycleState.inactive) {
        AppSessionTrackerService.instance.onAppPaused();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeService.instance,
      builder: (context, _) {
        return MaterialApp(
          navigatorKey: appNavigatorKey,
          navigatorObservers: [appRouteObserver],
          title: 'ZEV',
          debugShowCheckedModeBanner: false,
          theme: ZevColors.lightTheme,
          darkTheme: ZevColors.darkTheme,
          themeMode: ThemeService.instance.themeMode,
          locale: const Locale('en', 'US'),
          supportedLocales: const [Locale('en', 'US')],
          onGenerateRoute: (settings) {
            return MaterialPageRoute(builder: (_) => const ZevSplashScreen());
          },
          builder: (context, child) {
            final mediaQuery = MediaQuery.of(context);
            return MediaQuery(
              data: mediaQuery.copyWith(
                textScaler: ZevResponsive.clampedTextScaler(context),
              ),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Stack(
                  children: [
                    child ?? const SizedBox.shrink(),
                    const Positioned.fill(
                      child: ZevFloatingCallBanner(),
                    ),
                    const Positioned.fill(
                      child: ZevAppLockOverlay(),
                    ),
                  ],
                ),
              ),
            );
          },
          home: widget.home,
        );
      },
    );
  }
}
