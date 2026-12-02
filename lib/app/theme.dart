import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/app_tokens.dart';

/// 应用主题（当前仅亮色主题）。
///
/// 全部取值来自 [AppTokens]，与 design/standards.html 保持一致。
abstract final class AppTheme {
  /// 渐变无法直接作为 seedColor，取品牌渐变的深紫端作为配色种子。
  static const seedColor = AppTokens.brandPurple;

  /// 全局系统栏样式：白色状态栏 + 深色图标，启动页到各页面保持一致。
  ///
  /// Android 15+ 强制 edge-to-edge，`statusBarColor` 会被系统忽略，
  /// 真正生效的是图标亮度与绘制在系统栏后面的白色内容/窗口背景。
  static const systemOverlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.white,
    statusBarBrightness: Brightness.light,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.white,
    systemNavigationBarIconBrightness: Brightness.dark,
  );

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      primary: AppTokens.brandPurple,
      onPrimary: Colors.white,
      primaryContainer: AppTokens.tintCyan,
      onPrimaryContainer: AppTokens.brandDeep,
      secondary: AppTokens.brandCyan,
      onSecondary: AppTokens.brandDeep,
      surface: AppTokens.surface1,
      onSurface: AppTokens.ink1,
      surfaceContainerHighest: AppTokens.surface2,
      // 不覆盖 outline / error：让 fromSeed 生成满足 WCAG 守卫的配对。
      // 设计稿的浅描边色（line / lineStrong）由组件直接用 AppTokens 绘制，
      // 属于装饰性描边，不占 colorScheme.outline 的语义位。
    );

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppTokens.pageBg,
      fontFamily: AppTokens.fontFamily,
      fontFamilyFallback: AppTokens.fontFallback,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppTokens.surface1,
        foregroundColor: AppTokens.ink1,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: systemOverlayStyle,
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight(650),
          color: AppTokens.ink1,
          letterSpacing: -0.2,
        ),
        iconTheme: IconThemeData(color: AppTokens.ink2, size: 22),
        shape: Border(bottom: BorderSide(color: AppTokens.line, width: 1)),
      ),
      cardTheme: CardThemeData(
        color: AppTokens.surface1,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          side: const BorderSide(color: AppTokens.line),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppTokens.brandPurple,
          foregroundColor: Colors.white,
          shape: buttonShape,
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.spaceLg,
            vertical: AppTokens.spaceMd + 2,
          ),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTokens.brandPurple,
          side: const BorderSide(color: AppTokens.lineStrong),
          shape: buttonShape,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: AppTokens.ink2,
          hoverColor: AppTokens.surface3,
        ),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: AppTokens.surface1,
        selectedColor: AppTokens.brandPurple,
        disabledColor: AppTokens.surface3,
        showCheckmark: false,
        side: BorderSide(color: AppTokens.lineStrong),
        shape: StadiumBorder(),
        labelStyle: TextStyle(fontSize: 12.5, color: AppTokens.ink2),
        padding: EdgeInsets.symmetric(
          horizontal: AppTokens.spaceMd + 1,
          vertical: AppTokens.spaceSm,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: AppTokens.surface2,
          selectedBackgroundColor: AppTokens.brandPurple,
          foregroundColor: AppTokens.ink2,
          selectedForegroundColor: Colors.white,
          side: const BorderSide(color: AppTokens.lineStrong),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.spaceSm,
            vertical: AppTokens.spaceSm + 1,
          ),
          textStyle: const TextStyle(fontSize: 12.5),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppTokens.brandCyan,
        inactiveTrackColor: AppTokens.surface3,
        thumbColor: AppTokens.surface1,
        overlayColor: AppTokens.brandCyan.withValues(alpha: 0.16),
        valueIndicatorColor: AppTokens.brandPurple,
        trackHeight: 5,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppTokens.surface2,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.spaceMd + 1,
          vertical: AppTokens.spaceMd,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm - 1),
          borderSide: const BorderSide(color: AppTokens.lineStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm - 1),
          borderSide: const BorderSide(color: AppTokens.lineStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm - 1),
          borderSide: const BorderSide(color: AppTokens.brandCyan, width: 1.5),
        ),
        hintStyle: const TextStyle(fontSize: 13.5, color: AppTokens.ink4),
      ),
      dividerTheme: const DividerThemeData(
        color: AppTokens.line,
        thickness: 1,
        space: 1,
      ),
      textTheme: const TextTheme(
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppTokens.ink1,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppTokens.ink1,
          letterSpacing: -0.2,
        ),
        titleSmall: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: AppTokens.ink1,
        ),
        bodyLarge: TextStyle(fontSize: 14, color: AppTokens.ink1),
        bodyMedium: TextStyle(fontSize: 13, color: AppTokens.ink2),
        bodySmall: TextStyle(fontSize: 11.5, color: AppTokens.ink3),
        labelLarge: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}
