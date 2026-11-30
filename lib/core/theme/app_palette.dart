import 'package:material_ui/material_ui.dart';

/// Flat, zero-gradient stationery palette and color utilities.
abstract final class AppPalette {
  static const Color appBackground = Color(0xFFF3F1EC);
  static const Color surface = Color(0xFFFAF8F4);
  static const Color border = Color(0xFFDCD7CE);
  static const Color iconPrimary = Color(0xFF23211E);
  static const Color iconMuted = Color(0xFF7D776E);
  static const Color accent = Color(0xFF2B2824);
  static const Color danger = Color(0xFFB83B32);

  static const int defaultPaperColorValue = 0xFFFBF8F1;
  static const int defaultInkColorValue = 0xFF1F1E1C;

  /// Curated flat stationery paper colors (solid only, no gradients).
  static const List<Color> paperPresets = <Color>[
    Color(0xFFFBF8F1), // 宣纸米白
    Color(0xFFFFFFFF), // 纯白信纸
    Color(0xFFF3EAD8), // 复古牛皮
    Color(0xFFEAF1F6), // 雾蓝信笺
    Color(0xFFEBF2EC), // 青竹素纸
    Color(0xFFF7ECEE), // 樱雾信纸
    Color(0xFFE8E6E1), // 暖灰素笺
    Color(0xFF1E1F22), // 深夜墨纸
  ];

  /// Curated flat ink colors (solid only, no gradients).
  static const List<Color> inkPresets = <Color>[
    Color(0xFF1F1E1C), // 松烟墨
    Color(0xFF4A4946), // 炭灰
    Color(0xFF1D3557), // 靛蓝
    Color(0xFF2B59C3), // 钢笔蓝
    Color(0xFFA62626), // 朱砂红
    Color(0xFF24523B), // 松柏绿
    Color(0xFF6B4226), // 赭石棕
    Color(0xFFF4F1EA), // 月白（配深色纸）
  ];

  /// Derives a subtle, high-craft ruled-line color from any solid paper color.
  static Color ruledLineColor(Color paper) {
    final bool isDark = paper.computeLuminance() < 0.25;
    return isDark
        ? Color.lerp(paper, const Color(0xFFFFFFFF), 0.16)!
        : Color.lerp(paper, const Color(0xFF4A4338), 0.16)!;
  }

  /// Derives a subtle margin-line color from any solid paper color.
  static Color marginLineColor(Color paper) {
    final bool isDark = paper.computeLuminance() < 0.25;
    return isDark
        ? Color.lerp(paper, const Color(0xFFE07A70), 0.28)!
        : Color.lerp(paper, const Color(0xFFC95B52), 0.26)!;
  }

  /// Derives a flat foreground color (icons/text) that stays legible on [bg].
  static Color foregroundFor(Color bg) {
    return bg.computeLuminance() < 0.35
        ? const Color(0xFFF5F2EC)
        : const Color(0xFF1F1E1C);
  }

  static ThemeData buildTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: appBackground,
      colorScheme: const ColorScheme.light(
        primary: accent,
        onPrimary: Color(0xFFFAF8F4),
        secondary: Color(0xFF5A554D),
        onSecondary: Color(0xFFFAF8F4),
        surface: surface,
        onSurface: iconPrimary,
        outline: border,
        error: danger,
        onError: Color(0xFFFFFFFF),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: appBackground,
        foregroundColor: iconPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      splashFactory: NoSplash.splashFactory,
    );
  }
}
