import 'package:flutter/material.dart';

/// 设计稿 Token（对应 design/standards.html 与 design/mobile/shared.css）。
///
/// 所有页面的颜色、圆角、间距、阴影、动效都必须从这里取值，
/// 不允许在页面里写死数值，保证与 HTML 设计稿严格一致。
abstract final class AppTokens {
  // 品牌渐变：用户指定值，唯一主色
  static const brandGradient = LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: [Color(0xFF30CFD0), Color(0xFF330867)],
  );
  static const brandCyan = Color(0xFF30CFD0);
  static const brandPurple = Color(0xFF330867);
  static const brandDeep = Color(0xFF25105C);

  static const tintCyan = Color(0x1A30CFD0);
  static const tintPurple = Color(0x0D330867);

  // 中性色：四级文本 + 三级背景 + 两级描边
  static const ink1 = Color(0xFF16182B);
  static const ink2 = Color(0xFF454860);
  static const ink3 = Color(0xFF7B7F96);
  static const ink4 = Color(0xFFAEB2C4);
  static const line = Color(0xFFECEEF5);
  static const lineStrong = Color(0xFFE0E3EE);
  static const surface1 = Color(0xFFFFFFFF);
  static const surface2 = Color(0xFFF7F8FC);
  static const surface3 = Color(0xFFEEF0F7);
  static const pageBg = Color(0xFFF4F6FB);

  // 语义色
  static const success = Color(0xFF2EA779);
  static const warning = Color(0xFFE08B2C);
  static const danger = Color(0xFFD95860);

  // 字体
  static const fontFamily = 'HarmonyOS Sans SC';
  static const fontFallback = ['PingFang SC', 'Microsoft YaHei'];

  // 圆角（与 CSS --r-* 一致）
  static const radiusXs = 8.0;
  static const radiusSm = 12.0;
  static const radiusMd = 18.0;
  static const radiusLg = 24.0;
  static const radiusPill = 999.0;

  // 间距：4px 栅格，全项目唯一标准
  static const spaceXs = 4.0;
  static const spaceSm = 8.0;
  static const spaceMd = 12.0;
  static const spaceLg = 16.0;
  static const spaceXl = 20.0;
  static const spaceXxl = 24.0;

  // 阴影：柔和分层
  static const shadows = [
    BoxShadow(color: Color(0x0916182B), blurRadius: 10, offset: Offset(0, 2)),
    BoxShadow(color: Color(0x0716182B), blurRadius: 2, offset: Offset(0, 1)),
  ];
  static const glow = [
    BoxShadow(color: Color(0x4730CFD0), blurRadius: 22, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x2E330867), blurRadius: 12, offset: Offset(0, 4)),
  ];

  // 动效
  static const ease = Cubic(0.22, 0.8, 0.24, 1);
  static const durationFast = Duration(milliseconds: 130);
  static const durationBase = Duration(milliseconds: 240);
}
