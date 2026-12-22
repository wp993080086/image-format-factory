import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/app_tokens.dart';

/// 应用主题（当前仅亮色主题）。
///
/// 全部取值来自 [AppTokens]，与 design/standards.html 保持一致。
abstract final class AppTheme {
  /// 渐变无法直接作为 seedColor，取品牌渐变的深青端作为配色种子。
  static const seedColor = AppTokens.brandPrimary;

  /// 全局系统栏样式：白色状态栏 + 深色图标，启动页到各页面保持一致。
  ///
  /// Android 15+ 强制 edge-to-edge，`statusBarColor` 会被系统忽略，
  /// 真正生效的是图标亮度与绘制在系统栏后面的白色内容/窗口背景。
  static const systemOverlayStyle = SystemUiOverlayStyle(
    statusBarColor: Color(0xFFF7FAFB),
    statusBarBrightness: Brightness.light,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: AppTokens.pageBg,
    systemNavigationBarIconBrightness: Brightness.dark,
  );

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      primary: AppTokens.brandPrimary,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFDCEDEF),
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
          backgroundColor: AppTokens.brandPrimary,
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
          foregroundColor: AppTokens.brandPrimary,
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
        selectedColor: AppTokens.brandPrimary,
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
          selectedBackgroundColor: AppTokens.brandPrimary,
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
        valueIndicatorColor: AppTokens.brandPrimary,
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
      pageTransitionsTheme: PageTransitionsTheme(
        builders: AppPageTransitions.builders,
      ),
    );
  }
}

/// 页面切换转场：新页整屏从右侧推入，旧页向左视差退让，松手后按原路反转。
///
/// 只用 SlideTransition 改 transform（GPU 合成层，不触发页面树 rebuild）。
/// 刻意不做淡入：页面半透明时会透出底下未移走的旧页，文字/卡片叠成「残影」。
/// 整屏推入则两层始终不重叠，是标准的 iOS/Material 推入语义。
/// 纯 framework 实现，Android / iOS / 鸿蒙 / Windows 共用一套。
abstract final class AppPageTransitions {
  /// 进/出场时长由 Route 决定，go_router 侧统一取这两个值。
  static const duration = Duration(milliseconds: 350);
  static const reverseDuration = Duration(milliseconds: 300);

  /// 各平台统一的页面转场配置。
  ///
  /// Flutter-OH 在 [TargetPlatform] 中新增了 `ohos`，但官方 Flutter SDK 没有
  /// 该枚举值，共享代码直接写符号会在 Windows / Android 构建时报错，因此按
  /// 枚举名运行期匹配，官方 SDK 下自然跳过。
  static Map<TargetPlatform, PageTransitionsBuilder> get builders => {
    TargetPlatform.android: const _SlideFadePageTransitionsBuilder(),
    TargetPlatform.iOS: const _SlideFadePageTransitionsBuilder(),
    TargetPlatform.windows: const _SlideFadePageTransitionsBuilder(),
    TargetPlatform.linux: const _SlideFadePageTransitionsBuilder(),
    TargetPlatform.macOS: const _SlideFadePageTransitionsBuilder(),
    for (final platform in TargetPlatform.values)
      if (platform.name == 'ohos')
        platform: const _SlideFadePageTransitionsBuilder(),
  };

  // easeInOutCubic：整屏位移需要两端减速才稳，曲线对称、返回时同样顺。
  static const _curve = Curves.easeInOutCubic;
  // 新页从右侧整屏外滑入：不透明覆盖，杜绝半透明叠加的残影。
  static final Animatable<Offset> _enterTranslation = Tween<Offset>(
    begin: const Offset(1, 0),
    end: Offset.zero,
  ).chain(CurveTween(curve: _curve));
  // 旧页被覆盖时以较慢速度向左视差退让，制造前后层次。
  static final Animatable<Offset> _exitTranslation = Tween<Offset>(
    begin: Offset.zero,
    end: const Offset(-0.3, 0),
  ).chain(CurveTween(curve: _curve));

  /// 供 PageTransitionsTheme 与 go_router CustomTransitionPage 共用的动画树。
  static Widget build(
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return SlideTransition(
      position: _exitTranslation.animate(secondaryAnimation),
      child: SlideTransition(
        position: _enterTranslation.animate(animation),
        child: child,
      ),
    );
  }
}

class _SlideFadePageTransitionsBuilder extends PageTransitionsBuilder {
  const _SlideFadePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return AppPageTransitions.build(animation, secondaryAnimation, child);
  }
}
