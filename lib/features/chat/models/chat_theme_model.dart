import 'package:flutter/material.dart';

/// Data model representing one of the 21 handcrafted luxury chat themes.
/// Includes tailored color palettes, outgoing/incoming bubble gradients,
/// text colors, accent tones, and pairs with a matching wallpaper from `assets/wallpepar/`.
class ChatThemeModel {
  final String id;
  final String name;
  final String nameFa;
  final String wallpaperPath;
  final LinearGradient outgoingGradientDark;
  final LinearGradient outgoingGradientLight;
  final Color incomingBgDark;
  final Color incomingBgLight;
  final Color primaryAccent;
  final Color outgoingTextColorDark;
  final Color outgoingTextColorLight;
  final Color incomingTextColorDark;
  final Color incomingTextColorLight;
  final Color bubbleBorderDark;
  final Color bubbleBorderLight;

  const ChatThemeModel({
    required this.id,
    required this.name,
    required this.nameFa,
    required this.wallpaperPath,
    required this.outgoingGradientDark,
    required this.outgoingGradientLight,
    required this.incomingBgDark,
    required this.incomingBgLight,
    required this.primaryAccent,
    this.outgoingTextColorDark = Colors.white,
    this.outgoingTextColorLight = Colors.white,
    this.incomingTextColorDark = Colors.white,
    this.incomingTextColorLight = const Color(0xFF0F172A),
    required this.bubbleBorderDark,
    required this.bubbleBorderLight,
  });

  /// Whether this theme is the default dynamic system theme (not a custom colored theme)
  bool get isDefault => id == 'default' || id == 'theme_21';

  /// All 21 handcrafted custom chat themes
  static final List<ChatThemeModel> allThemes = [
    // 1. Royal Blue
    const ChatThemeModel(
      id: 'theme_1',
      name: 'Royal Blue',
      nameFa: 'آبی سلطنتی',
      wallpaperPath: 'assets/wallpepar/wallpaper_1.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF1E3A8A), Color(0xFF1D4ED8)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF2563EB), Color(0xFF3B82F6)],
      ),
      incomingBgDark: Color(0xFF0F172A),
      incomingBgLight: Color(0xFFF1F5F9),
      primaryAccent: Color(0xFF38BDF8),
      bubbleBorderDark: Color(0xFF1E40AF),
      bubbleBorderLight: Color(0xFFDBEAFE),
    ),

    // 2. Emerald Luxury
    const ChatThemeModel(
      id: 'theme_2',
      name: 'Emerald Luxury',
      nameFa: 'زمرد سلطنتی',
      wallpaperPath: 'assets/wallpepar/wallpaper_2.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF064E3B), Color(0xFF047857)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF059669), Color(0xFF10B981)],
      ),
      incomingBgDark: Color(0xFF06281E),
      incomingBgLight: Color(0xFFECFDF5),
      primaryAccent: Color(0xFF34D399),
      bubbleBorderDark: Color(0xFF065F46),
      bubbleBorderLight: Color(0xFFA7F3D0),
    ),

    // 3. Midnight Violet
    const ChatThemeModel(
      id: 'theme_3',
      name: 'Midnight Violet',
      nameFa: 'بنفش نیمه‌شب',
      wallpaperPath: 'assets/wallpepar/wallpaper_3.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF4C1D95), Color(0xFF6D28D9)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF7C3AED), Color(0xFF8B5CF6)],
      ),
      incomingBgDark: Color(0xFF1E1035),
      incomingBgLight: Color(0xFFF5F3FF),
      primaryAccent: Color(0xFFA78BFA),
      bubbleBorderDark: Color(0xFF5B21B6),
      bubbleBorderLight: Color(0xFFDDD6FE),
    ),

    // 4. Sunset Gold
    const ChatThemeModel(
      id: 'theme_4',
      name: 'Sunset Gold',
      nameFa: 'طلایی غروب',
      wallpaperPath: 'assets/wallpepar/wallpaper_4.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF9A3412), Color(0xFFC2410C)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFFEA580C), Color(0xFFF97316)],
      ),
      incomingBgDark: Color(0xFF27140B),
      incomingBgLight: Color(0xFFFFF7ED),
      primaryAccent: Color(0xFFFBBF24),
      bubbleBorderDark: Color(0xFF7C2D12),
      bubbleBorderLight: Color(0xFFFED7AA),
    ),

    // 5. Neon Cyberpunk
    const ChatThemeModel(
      id: 'theme_5',
      name: 'Neon Cyberpunk',
      nameFa: 'سایبرپانک نئون',
      wallpaperPath: 'assets/wallpepar/wallpaper_5.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF0891B2), Color(0xFFC026D3)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF06B6D4), Color(0xFFD946EF)],
      ),
      incomingBgDark: Color(0xFF0F172A),
      incomingBgLight: Color(0xFFFAF5FF),
      primaryAccent: Color(0xFF22D3EE),
      bubbleBorderDark: Color(0xFF0E7490),
      bubbleBorderLight: Color(0xFFF0ABFC),
    ),

    // 6. Clearmorphic Ice
    const ChatThemeModel(
      id: 'theme_6',
      name: 'Clearmorphic Ice',
      nameFa: 'یخی شفاف',
      wallpaperPath: 'assets/wallpepar/wallpaper_6.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF0369A1), Color(0xFF0284C7)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF0EA5E9), Color(0xFF38BDF8)],
      ),
      incomingBgDark: Color(0xFF082F49),
      incomingBgLight: Color(0xFFF0F9FF),
      primaryAccent: Color(0xFF7DD3FC),
      bubbleBorderDark: Color(0xFF075985),
      bubbleBorderLight: Color(0xFFBAE6FD),
    ),

    // 7. Crimson Velvet
    const ChatThemeModel(
      id: 'theme_7',
      name: 'Crimson Velvet',
      nameFa: 'مخملی یاقوتی',
      wallpaperPath: 'assets/wallpepar/wallpaper_7.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF881337), Color(0xFF9F1239)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFFBE123C), Color(0xFFE11D48)],
      ),
      incomingBgDark: Color(0xFF28050E),
      incomingBgLight: Color(0xFFFFF1F2),
      primaryAccent: Color(0xFFFB7185),
      bubbleBorderDark: Color(0xFF4C0519),
      bubbleBorderLight: Color(0xFFFECDD3),
    ),

    // 8. Forest Pine
    const ChatThemeModel(
      id: 'theme_8',
      name: 'Forest Pine',
      nameFa: 'کاج جنگلی',
      wallpaperPath: 'assets/wallpepar/wallpaper_8.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF14532D), Color(0xFF166534)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF15803D), Color(0xFF22C55E)],
      ),
      incomingBgDark: Color(0xFF052E16),
      incomingBgLight: Color(0xFFF0FDF4),
      primaryAccent: Color(0xFF4ADE80),
      bubbleBorderDark: Color(0xFF14532D),
      bubbleBorderLight: Color(0xFFBBF7D0),
    ),

    // 9. Rose Quartz
    const ChatThemeModel(
      id: 'theme_9',
      name: 'Rose Quartz',
      nameFa: 'کوارتز صورتی',
      wallpaperPath: 'assets/wallpepar/wallpaper_9.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF831843), Color(0xFF9D174D)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFFDB2777), Color(0xFFEC4899)],
      ),
      incomingBgDark: Color(0xFF2D0616),
      incomingBgLight: Color(0xFFFDF2F8),
      primaryAccent: Color(0xFFF472B6),
      bubbleBorderDark: Color(0xFF500724),
      bubbleBorderLight: Color(0xFFFBCFE8),
    ),

    // 10. Obsidian Stealth
    const ChatThemeModel(
      id: 'theme_10',
      name: 'Obsidian Stealth',
      nameFa: 'آبنوس تاریک',
      wallpaperPath: 'assets/wallpepar/wallpaper_10.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF1E293B), Color(0xFF334155)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF334155), Color(0xFF475569)],
      ),
      incomingBgDark: Color(0xFF0B0F19),
      incomingBgLight: Color(0xFFF8FAFC),
      primaryAccent: Color(0xFF94A3B8),
      bubbleBorderDark: Color(0xFF334155),
      bubbleBorderLight: Color(0xFFE2E8F0),
    ),

    // 11. Cosmic Nebula
    const ChatThemeModel(
      id: 'theme_11',
      name: 'Cosmic Nebula',
      nameFa: 'سحابی کیهانی',
      wallpaperPath: 'assets/wallpepar/wallpaper_11.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF312E81), Color(0xFF4338CA)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF4F46E5), Color(0xFF6366F1)],
      ),
      incomingBgDark: Color(0xFF13103A),
      incomingBgLight: Color(0xFFEEF2FF),
      primaryAccent: Color(0xFF818CF8),
      bubbleBorderDark: Color(0xFF3730A3),
      bubbleBorderLight: Color(0xFFC7D2FE),
    ),

    // 12. Desert Mirage
    const ChatThemeModel(
      id: 'theme_12',
      name: 'Desert Mirage',
      nameFa: 'سراب کویر',
      wallpaperPath: 'assets/wallpepar/wallpaper_12.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF78350F), Color(0xFF92400E)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFFB45309), Color(0xFFD97706)],
      ),
      incomingBgDark: Color(0xFF241005),
      incomingBgLight: Color(0xFFFFFBEB),
      primaryAccent: Color(0xFFFCD34D),
      bubbleBorderDark: Color(0xFF78350F),
      bubbleBorderLight: Color(0xFFFDE68A),
    ),

    // 13. Electric Lime
    const ChatThemeModel(
      id: 'theme_13',
      name: 'Electric Lime',
      nameFa: 'لیمویی درخشان',
      wallpaperPath: 'assets/wallpepar/wallpaper_13.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF3F6212), Color(0xFF4D7C0F)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF65A30D), Color(0xFF84CC16)],
      ),
      incomingBgDark: Color(0xFF131F05),
      incomingBgLight: Color(0xFFF7FEE7),
      primaryAccent: Color(0xFFA3E635),
      bubbleBorderDark: Color(0xFF3F6212),
      bubbleBorderLight: Color(0xFFD9F99D),
    ),

    // 14. Ocean Abyss
    const ChatThemeModel(
      id: 'theme_14',
      name: 'Ocean Abyss',
      nameFa: 'اعماق اقیانوس',
      wallpaperPath: 'assets/wallpepar/wallpaper_14.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF134E4A), Color(0xFF0F766E)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF0D9488), Color(0xFF14B8A6)],
      ),
      incomingBgDark: Color(0xFF042220),
      incomingBgLight: Color(0xFFF0FDFA),
      primaryAccent: Color(0xFF2DD4BF),
      bubbleBorderDark: Color(0xFF115E59),
      bubbleBorderLight: Color(0xFF99F6E4),
    ),

    // 15. Lavender Mist
    const ChatThemeModel(
      id: 'theme_15',
      name: 'Lavender Mist',
      nameFa: 'مه اسطوخودوس',
      wallpaperPath: 'assets/wallpepar/wallpaper_15.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF581C87), Color(0xFF6B21A8)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF9333EA), Color(0xFFA855F7)],
      ),
      incomingBgDark: Color(0xFF1F0833),
      incomingBgLight: Color(0xFFFAF5FF),
      primaryAccent: Color(0xFFC084FC),
      bubbleBorderDark: Color(0xFF581C87),
      bubbleBorderLight: Color(0xFFE9D5FF),
    ),

    // 16. Copper Luxe
    const ChatThemeModel(
      id: 'theme_16',
      name: 'Copper Luxe',
      nameFa: 'مسی متالیک',
      wallpaperPath: 'assets/wallpepar/wallpaper_16.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF7C2D12), Color(0xFF9A3412)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFFC2410C), Color(0xFFEA580C)],
      ),
      incomingBgDark: Color(0xFF250D05),
      incomingBgLight: Color(0xFFFFF7ED),
      primaryAccent: Color(0xFFFB923C),
      bubbleBorderDark: Color(0xFF7C2D12),
      bubbleBorderLight: Color(0xFFFED7AA),
    ),

    // 17. Matcha Zen
    const ChatThemeModel(
      id: 'theme_17',
      name: 'Matcha Zen',
      nameFa: 'ماچا ذن',
      wallpaperPath: 'assets/wallpepar/wallpaper_17.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF1E3A2F), Color(0xFF2D5A46)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF3B7A5F), Color(0xFF52A381)],
      ),
      incomingBgDark: Color(0xFF0D1D16),
      incomingBgLight: Color(0xFFF2F8F5),
      primaryAccent: Color(0xFF6EE7B7),
      bubbleBorderDark: Color(0xFF1E3A2F),
      bubbleBorderLight: Color(0xFFD1FAE5),
    ),

    // 18. Titanium Silver
    const ChatThemeModel(
      id: 'theme_18',
      name: 'Titanium Silver',
      nameFa: 'نقره‌ای تیتانیوم',
      wallpaperPath: 'assets/wallpepar/wallpaper_18.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF374151), Color(0xFF4B5563)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF6B7280), Color(0xFF9CA3AF)],
      ),
      incomingBgDark: Color(0xFF111827),
      incomingBgLight: Color(0xFFF3F4F6),
      primaryAccent: Color(0xFFD1D5DB),
      bubbleBorderDark: Color(0xFF374151),
      bubbleBorderLight: Color(0xFFE5E7EB),
    ),

    // 19. Tropical Coral
    const ChatThemeModel(
      id: 'theme_19',
      name: 'Tropical Coral',
      nameFa: 'مرجانی گرمسیری',
      wallpaperPath: 'assets/wallpepar/wallpaper_19.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF9F1239), Color(0xFFBE123C)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFFE11D48), Color(0xFFF43F5E)],
      ),
      incomingBgDark: Color(0xFF2E0410),
      incomingBgLight: Color(0xFFFFF1F2),
      primaryAccent: Color(0xFFFDA4AF),
      bubbleBorderDark: Color(0xFF9F1239),
      bubbleBorderLight: Color(0xFFFECDD3),
    ),

    // 20. Aurora Borealis
    const ChatThemeModel(
      id: 'theme_20',
      name: 'Aurora Borealis',
      nameFa: 'شفق قطبی',
      wallpaperPath: 'assets/wallpepar/wallpaper_20.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF065F46), Color(0xFF4C1D95)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF059669), Color(0xFF7C3AED)],
      ),
      incomingBgDark: Color(0xFF0A1828),
      incomingBgLight: Color(0xFFF0FDF4),
      primaryAccent: Color(0xFF34D399),
      bubbleBorderDark: Color(0xFF047857),
      bubbleBorderLight: Color(0xFFA7F3D0),
    ),

    // 21. Classic Clearmorphic (Default)
    const ChatThemeModel(
      id: 'theme_21',
      name: 'Classic Clearmorphic',
      nameFa: 'شیشه‌ای کلاسیک',
      wallpaperPath: 'assets/wallpepar/wallpaper_21.jpg',
      outgoingGradientDark: LinearGradient(
        colors: [Color(0xFF214A6B), Color(0xFF17354D)],
      ),
      outgoingGradientLight: LinearGradient(
        colors: [Color(0xFF007AFF), Color(0xFF0051A8)],
      ),
      incomingBgDark: Color(0xFF131927),
      incomingBgLight: Colors.white,
      primaryAccent: Color(0xFF007AFF),
      bubbleBorderDark: Color(0x1FFFFFFF),
      bubbleBorderLight: Color(0x33007AFF),
    ),
  ];

  static ChatThemeModel get defaultTheme => allThemes.last;

  static ChatThemeModel getById(String? id) {
    if (id == null || id.isEmpty || id == 'default') return defaultTheme;
    return allThemes.firstWhere(
      (t) => t.id == id,
      orElse: () => defaultTheme,
    );
  }
}
