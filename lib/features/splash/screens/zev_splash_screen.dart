import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/services/admob_service.dart';
import '../../../core/services/age_gate_service.dart';
import '../../../core/services/auth_helper.dart';
import '../../../core/services/auth_session_manager.dart';
import '../../../core/services/deep_link_service.dart';
import '../../../core/navigation/zev_web_router.dart';
import '../../../core/utils/web_url_helper.dart';
import '../../../core/theme/zev_theme.dart';
import '../../../main.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../auth/screens/account_standing_screen.dart';
import '../../auth/screens/email_verification_screen.dart';
import '../../auth/screens/google_profile_completion_screen.dart';
import '../../auth/screens/welcome_screen.dart';
import '../../main_navigation/screens/zev_main_layout.dart';

/// Next-Generation Cinematic Splash Screen for ZEV Social Network.
/// Features:
/// - Official ZEV Deep Navy canvas with electric cyan and royal blue ambient radial blooms
/// - 3D ZEV emblem scale-in & floating hover physics
/// - Custom luxury metallic/cyan gradient wordmark with elegant tracking
/// - Fading brand tagline and glowing progress indicator
/// - Automatic authentication check & buttery-smooth transition to Home or Welcome
class ZevSplashScreen extends StatefulWidget {
  const ZevSplashScreen({super.key});

  @override
  State<ZevSplashScreen> createState() => _ZevSplashScreenState();
}

class _ZevSplashScreenState extends State<ZevSplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _pulseController;
  late final AnimationController _shimmerController;

  late final Animation<double> _scaleAnimation;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _textFadeAnimation;
  late final Animation<Offset> _textSlideAnimation;
  late final Animation<double> _taglineFadeAnimation;

  @override
  void initState() {
    super.initState();

    if (kIsWeb) {
      dismissWebSplash();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        dismissWebSplash();
      });
    }

    // 1. Entrance Controller (Logo scale, fade, and slide - snappy 100ms launch)
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );

    // 2. Pulse Controller (Ambient glow expansion)
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    // 3. Shimmer Controller (Metallic highlight sweep)
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();

    _scaleAnimation = Tween<double>(begin: 0.65, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.7, curve: Curves.easeOutBack),
      ),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeIn),
      ),
    );

    _textFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.35, 0.85, curve: Curves.easeOut),
      ),
    );

    _textSlideAnimation = Tween<Offset>(
      begin: const Offset(0.0, 0.35),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.35, 0.85, curve: Curves.easeOutCubic),
      ),
    );

    _taglineFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.65, 1.0, curve: Curves.easeIn),
      ),
    );

    _entranceController.forward();
    _startSessionCheckAndNavigate();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _pulseController.dispose();
    _shimmerController.dispose();
    super.dispose();
  }

  Future<void> _startSessionCheckAndNavigate() async {
    // Ultra-fast launch (~100ms) like Telegram, TikTok, Facebook
    final minDelayFuture = Future.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;

    Widget targetScreen = const WelcomeScreen();
    String? standingNotice;

    try {
      final session = await AuthSessionManager.instance.ensureValidSession();
      await minDelayFuture;
      if (!mounted) return;
      if (session != null) {
        final standing = await AuthSessionManager.instance.checkAccountStanding(
          session.user.id,
        );
        if (standing.status == AccountStandingStatus.banned) {
          targetScreen = AccountStandingScreen(standing: standing);
        } else if (standing.status == AccountStandingStatus.deactivated) {
          standingNotice = standing.reason ??
              'This account is suspended or deactivated.';
          await AuthSessionManager.instance.signOutCurrentDevice();
        } else {
          // 1. Verify email confirmation for email-based accounts
          final provider = (session.user.appMetadata['provider'] ?? 'email')
              .toString()
              .toLowerCase();
          if (provider == 'email' && session.user.emailConfirmedAt == null) {
            targetScreen = EmailVerificationScreen(
              email: session.user.email ?? '',
            );
          } else {
            // 2. Check profile completeness (DOB, username, account_status)
            final prof = await Supabase.instance.client
                .from('profiles')
                .select('id, username, date_of_birth, account_status')
                .eq('id', session.user.id)
                .maybeSingle();

            final username = (prof?['username'] ?? '').toString().trim();
            final dob = (prof?['date_of_birth'] ?? '').toString().trim();
            final status = (prof?['account_status'] ?? '').toString().trim().toLowerCase();

            if (dob.isNotEmpty && !AgeGateService.isDobStringEligible(dob)) {
              standingNotice = AgeGateService.minimumAgeErrorMessage;
              await AuthSessionManager.instance.signOutCurrentDevice();
            } else {

            // Self-healing: if the user has already specified a valid username and DOB,
            // their profile is complete! Heal 'account_status' to 'active' so they never loop.
            final bool hasCompletedProfileData = username.isNotEmpty &&
                !username.startsWith('user_') &&
                dob.isNotEmpty;

            if (hasCompletedProfileData && status == 'pending_profile') {
              unawaited(
                Supabase.instance.client
                    .from('profiles')
                    .update({'account_status': 'active'})
                    .eq('id', session.user.id),
              );
            }

            final bool isProfileIncomplete = prof == null ||
                username.isEmpty ||
                dob.isEmpty ||
                username.startsWith('user_') ||
                (status == 'pending_profile' && !hasCompletedProfileData);

            if (isProfileIncomplete) {
              targetScreen = GoogleProfileCompletionScreen(
                user: session.user,
                existingProfile: prof,
              );
            } else {
              ZevRouteInfo? routeInfo;
              if (kIsWeb) {
                routeInfo = ZevWebRouter.parseUrl(Uri.base.toString());
              }
              final tabIndex = routeInfo?.tabIndex ?? 0;
              targetScreen = ZevMainLayout(
                initialIndex: tabIndex,
                initialSubScreenBuilder: routeInfo?.subScreenBuilder,
                initialSubRoute: routeInfo?.path,
                initialConversationId: routeInfo?.conversationId,
                initialTargetUsername: routeInfo?.targetUsername,
                initialReelId: routeInfo?.reelId,
              );
              unawaited(AuthHelper.syncZevFcmToken(session.user.id));
            }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Auth check error in splash: $e');
    }

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 650),
        pageBuilder: (context, anim, secAnim) => targetScreen,
        transitionsBuilder: (context, animation, secAnim, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeInOutCubic,
            ),
            child: child,
          );
        },
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      DeepLinkService.instance.markAppReady();
      unawaited(AdmobService.instance.init());
      if (standingNotice != null && standingNotice.isNotEmpty) {
        final messengerCtx = appNavigatorKey.currentContext;
        if (messengerCtx != null && messengerCtx.mounted) {
          ScaffoldMessenger.of(messengerCtx).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFFDC2626),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              content: Text(
                standingNotice,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          );
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: ZevColors.deepNavy,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 1. Ambient Electric Cyan Radial Glow (Center-Top)
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                final pulse = _pulseController.value;
                return Positioned(
                  top: size.height * 0.22 - (pulse * 20),
                  child: Container(
                    width: size.width * 0.85 + (pulse * 40),
                    height: size.width * 0.85 + (pulse * 40),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          ZevColors.primaryBlue.withValues(alpha: 0.26 + (pulse * 0.12)),
                          ZevColors.secondaryBlue.withValues(alpha: 0.10 + (pulse * 0.06)),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.55, 1.0],
                      ),
                    ),
                  ),
                );
              },
            ),

            // 2. Ambient Deep Indigo Glow (Bottom)
            Positioned(
              bottom: -size.width * 0.3,
              child: Container(
                width: size.width * 1.2,
                height: size.width * 1.2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      ZevColors.secondaryBlue.withValues(alpha: 0.16),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.75],
                  ),
                ),
              ),
            ),

            // 3. Central Brand Identity: 3D Emblem + Wordmark + Tagline
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 3D Emblem with Neon Halo
                  AnimatedBuilder(
                    animation: _entranceController,
                    builder: (context, child) {
                      return FadeTransition(
                        opacity: _fadeAnimation,
                        child: ScaleTransition(
                          scale: _scaleAnimation,
                          child: Container(
                            width: 108,
                            height: 108,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [
                                BoxShadow(
                                  color: ZevColors.primaryBlue.withValues(alpha: 0.45),
                                  blurRadius: 36,
                                  spreadRadius: 4,
                                  offset: const Offset(0, 10),
                                ),
                                BoxShadow(
                                  color: ZevColors.secondaryBlue.withValues(alpha: 0.35),
                                  blurRadius: 28,
                                  offset: const Offset(0, 16),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(28),
                              child: Image.asset(
                                'assets/icon/icon-512x512.png',
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stack) => Container(
                                  decoration: const BoxDecoration(
                                    gradient: ZevColors.brandGradient,
                                  ),
                                  child: const Center(
                                    child: Text(
                                      'Z',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 54,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  // Official ZEV Wordmark with Shimmering Gradient
                  SlideTransition(
                    position: _textSlideAnimation,
                    child: FadeTransition(
                      opacity: _textFadeAnimation,
                      child: AnimatedBuilder(
                        animation: _shimmerController,
                        builder: (context, child) {
                          final shimmer = _shimmerController.value;
                          return ShaderMask(
                            shaderCallback: (bounds) {
                              return LinearGradient(
                                colors: const [
                                  Colors.white,
                                  ZevColors.primaryBlue,
                                  Color(0xFFE0F2FE),
                                  Colors.white,
                                ],
                                stops: [
                                  0.0,
                                  (shimmer - 0.2).clamp(0.0, 1.0),
                                  shimmer.clamp(0.0, 1.0),
                                  1.0,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ).createShader(bounds);
                            },
                            child: const Text(
                              'ZEV',
                              style: TextStyle(
                                fontSize: 40,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 8.0,
                                color: Colors.white,
                                shadows: [
                                  Shadow(
                                    color: Color(0x6600D4FF),
                                    blurRadius: 18,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Tagline with elegant letter-spacing
                  FadeTransition(
                    opacity: _taglineFadeAnimation,
                    child: const Text(
                      'THE NEXT GENERATION SOCIAL NETWORK',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 3.2,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 4. Bottom Signature & Glowing Dots
            Positioned(
              bottom: 44,
              child: FadeTransition(
                opacity: _taglineFadeAnimation,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Sleek glowing progress pulse
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, child) {
                        return Container(
                          width: 32,
                          height: 3,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [ZevColors.primaryBlue, ZevColors.secondaryBlue],
                            ),
                            borderRadius: BorderRadius.circular(2),
                            boxShadow: [
                              BoxShadow(
                                color: ZevColors.primaryBlue.withValues(
                                  alpha: 0.5 + (_pulseController.value * 0.4),
                                ),
                                blurRadius: 10,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'CONNECTED • SECURE • INSTANT',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2.2,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

