import 'package:flutter/material.dart';

/// 设计稿 Token（对应 design/standards.html 与 design/shared.css）。
///
/// 所有页面的颜色、圆角、间距、阴影、动效都必须从这里取值，
/// 不允许在页面里写死数值，保证与 HTML 设计稿严格一致。
abstract final class AppTokens {
  // 品牌：深青灰 → 青 → 银青（设计稿 --brand-gradient）
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1B5E6B), Color(0xFF308F9B), Color(0xFF6BB1B3)],
    stops: [0, 0.48, 1],
  );
  static const brandGradientAmber = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFC57F24), Color(0xFFE2A742)],
  );
  static const brandPrimary = Color(0xFF1B5E6B);
  static const brandCyan = Color(0xFF2B8794);
  static const brandDeep = Color(0xFF164A56);
  static const brandSteel = Color(0xFF6BB1B3);
  static const accentAmber = Color(0xFFD3902F);

  static const tintCyan = Color(0x1A2B8794);
  static const tintAmber = Color(0x1AD3902F);

  // 冷银白 / 金属中性色
  static const ink1 = Color(0xFF193039);
  static const ink2 = Color(0xFF3D5863);
  static const ink3 = Color(0xFF6C8792);
  static const ink4 = Color(0xFF9DB0B8);
  static const line = Color(0x2B2B6474);
  static const lineStrong = Color(0x4D2B6474);
  static const surface1 = Color(0xFFFBFCFD);
  static const surface2 = Color(0xFFF1F5F7);
  static const surface3 = Color(0xFFE7EFF1);
  static const pageBg = Color(0xFFEEF3F6);
  static const bgDeep = Color(0xFFDFE7EC);

  // 语义色
  static const success = Color(0xFF2F9E7B);
  static const warning = Color(0xFFD3902F);
  static const danger = Color(0xFFD05A5A);
  static const info = Color(0xFF2B8794);

  // 字体
  static const fontFamily = 'HarmonyOS Sans SC';
  static const fontFallback = ['PingFang SC', 'Microsoft YaHei'];
  static const monoFontFamily = 'JetBrains Mono';
  static const monoFontFallback = ['SF Mono', 'Consolas'];

  // 圆角（与 CSS --r-* 一致）
  static const radiusXs = 4.0;
  static const radiusSm = 8.0;
  static const radiusMd = 12.0;
  static const radiusLg = 16.0;
  static const radiusPill = 999.0;

  // 间距：4px 栅格，全项目唯一标准
  static const spaceXs = 4.0;
  static const spaceSm = 8.0;
  static const spaceMd = 12.0;
  static const spaceLg = 16.0;
  static const spaceXl = 20.0;
  static const spaceXxl = 24.0;

  // 阴影：银白分层投影（--shadow-1 / --shadow-2）
  static const shadows = [
    BoxShadow(color: Color(0x0F1E3C48), blurRadius: 14, offset: Offset(0, 4)),
    BoxShadow(color: Color(0x0F1E3C48), blurRadius: 2, offset: Offset(0, 1)),
  ];
  static const shadowsElevated = [
    BoxShadow(color: Color(0x2E1E3C48), blurRadius: 32, offset: Offset(0, 12)),
    BoxShadow(color: Color(0x1A1E3C48), blurRadius: 8, offset: Offset(0, 3)),
  ];

  // 光晕：主按钮 / 焦点 / 琥珀读数
  static const glow = [
    BoxShadow(color: Color(0x6B2B8794), blurRadius: 0, spreadRadius: 1),
    BoxShadow(color: Color(0x382B8794), blurRadius: 20, offset: Offset(0, 8)),
  ];
  static const glowCyan = [
    BoxShadow(color: Color(0x242B8794), blurRadius: 0, spreadRadius: 3),
  ];
  static const glowAmber = [
    BoxShadow(color: Color(0x29D3902F), blurRadius: 0, spreadRadius: 3),
  ];

  // 动效（--ease / --t-fast / --t-base / --t-slow）
  static const ease = Cubic(0.22, 0.8, 0.24, 1);
  static const durationFast = Duration(milliseconds: 140);
  static const durationBase = Duration(milliseconds: 260);
  static const durationSlow = Duration(milliseconds: 420);
}
