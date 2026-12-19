/// Public runtime configuration for the ZEV client application.
///
/// SECURITY CONTRACT:
/// Only non-secret, public identifiers live here (and may be overridden via
/// `--dart-define=...` at build time). Secret credentials (`SUPABASE_SERVICE_ROLE_KEY`,
/// R2 S3 keys, Telegram bot tokens, Google Vision/Gemini keys, Firebase Admin JSON)
/// reside strictly on the `zev-web` server (`/api/v1/*`).
class AppConfig {
  AppConfig._();

  static const String supabaseUrl = String.fromEnvironment(
    'NEXT_PUBLIC_SUPABASE_URL',
    defaultValue: 'https://zjwmioalrhkyfbzhdnnw.supabase.co',
  );

  static const String supabasePublishableKey = String.fromEnvironment(
    'NEXT_PUBLIC_SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_mhRdQoBdG-Ha0_nQ4dHIVw_MrXwmR5z',
  );

  static const String apiBaseUrl = String.fromEnvironment(
    'ZEV_API_BASE_URL',
    defaultValue: 'https://web.zevapp.com',
  );

  static const String payBaseUrl = String.fromEnvironment(
    'ZEV_PAY_BASE_URL',
    defaultValue: 'https://pay.zevapp.com',
  );

  /// Public Stripe Publishable Key (mobile-safe; secret key remains on server).
  static const String stripePublishableKey = String.fromEnvironment(
    'STRIPE_PUBLISHABLE_KEY',
    defaultValue:
        'pk_live_51SwmsDA1SKJAtDGJMh9B5Vcz0QHlKPGmcGbPNgM3B4OSbquemSDuQfoMbJo0uyhP4ijgFkXd94pedH4PLnKuRQJz00LvP0LXTa',
  );

  /// Apple Pay Merchant Identifier configured in Apple Developer & Stripe.
  static const String appleMerchantId = String.fromEnvironment(
    'APPLE_MERCHANT_ID',
    defaultValue: 'merchant.com.zevapp.app',
  );

  /// Official Merchant Country (SAFI INTERNATIONAL CAPITAL LTD - GB).
  static const String merchantCountryCode = 'GB';

  /// Official Google Pay Merchant ID from Google Pay & Wallet Console.
  static const String googlePayMerchantId = 'BCR2DN6D6LCIRFQ4';

  /// Keep Google Pay in TEST mode until Google approves Production access.
  /// Override with `--dart-define=GOOGLE_PAY_TEST_MODE=false` once approved.
  static const bool googlePayTestMode = bool.fromEnvironment(
    'GOOGLE_PAY_TEST_MODE',
    defaultValue: true,
  );

  static String get effectiveApiBaseUrl {
    const envUrl = String.fromEnvironment('ZEV_API_BASE_URL');
    if (envUrl.isNotEmpty) return envUrl;
    return 'https://web.zevapp.com';
  }

  static const String r2PublicDomain = String.fromEnvironment(
    'CLOUDFLARE_R2_PUBLIC_DOMAIN',
    defaultValue: 'https://media.zevapp.com',
  );

  static const String firebaseVapidKey = String.fromEnvironment(
    'FIREBASE_VAPID_KEY',
    defaultValue:
        'BIL055KsN3Q8f7GG3yk10awyV_xp6pVQtP54bgIH_zvwknIyYQcRu-hLrCJM18MVXW9ZH6Zo09uaFyFeQQ9fnyM',
  );

  static const String agoraAppId = String.fromEnvironment(
    'NEXT_PUBLIC_AGORA_APP_ID',
    defaultValue: 'e85b079d64d04f659792de8eb3770595',
  );

  static const String admobAndroidAppId = String.fromEnvironment(
    'ADMOB_ANDROID_APP_ID',
    defaultValue: 'ca-app-pub-6551903544426492~5253464669',
  );

  static const String admobIosAppId = String.fromEnvironment(
    'ADMOB_IOS_APP_ID',
    defaultValue: 'ca-app-pub-6551903544426492~4786844584',
  );

  static const String admobAndroidNativeUnitId = String.fromEnvironment(
    'ADMOB_FEED_AD_UNIT_ID',
    defaultValue: 'ca-app-pub-6551903544426492/4905894586',
  );

  static const String admobIosNativeUnitId = String.fromEnvironment(
    'ADMOB_IOS_NATIVE_AD_UNIT_ID',
    defaultValue: 'ca-app-pub-6551903544426492/3940495638',
  );

  /// Playgama HTML5 Partner CLID loaded strictly via environment configuration.
  static const String playgamaPartnerClid = String.fromEnvironment(
    'PLAYGAMA_PARTNER_CLID',
    defaultValue: 'p_c2ad1b52-0eec-4431-9e14-7ae7c9ed8ab8',
  );

  static String _overridePlaygamaClid = '';
  static void setPlaygamaClid(String clid) => _overridePlaygamaClid = clid;
  static String get effectivePlaygamaClid =>
      _overridePlaygamaClid.isNotEmpty ? _overridePlaygamaClid : playgamaPartnerClid;

  /// Derives Supabase's standard `persistSessionKey` (`sb-<ref>-auth-token`).
  static String get supabasePersistSessionKey {
    final host = Uri.tryParse(supabaseUrl)?.host ?? '';
    final projectRef = host.split('.').first;
    return 'sb-$projectRef-auth-token';
  }
}

