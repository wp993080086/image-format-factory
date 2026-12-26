import 'dart:math' as math;

import 'package:image/image.dart' as img;

import 'cjk_text.dart';

/// 文字水印锚点位置（PRD 需求池一.1：四角 + 居中）。
enum WatermarkPosition { topLeft, topRight, bottomLeft, bottomRight, center }

/// 文字水印参数（v0.5 / M3）。
///
/// 字体：内嵌 Noto Sans SC 点阵（见 [CjkText]），支持中文与 ASCII，
/// 字号按 24px 基准缩放，纯 Dart、后台 Isolate 可用。
class TextWatermark {
  const TextWatermark({
    required this.text,
    this.fontSize = 24,
    this.colorArgb = 0xFFFFFFFF,
    this.opacity = 30,
    this.rotation = 0,
    this.position = WatermarkPosition.bottomRight,
    this.margin = 16,
    this.repeat = false,
  });

  /// 水印文字（支持中文与 ASCII，常用汉字取 GB2312 一级字库）。
  final String text;

  /// 字号与边距按「屏幕显示像素」解释：以图片铺满
  /// [referenceWidth] 逻辑像素宽屏幕时为基准，导出时按原图宽度等比换算，
  /// 保证高分辨率原图上水印的视觉占比与屏幕上看到的一致。
  static const int referenceWidth = 360;

  /// 字号（屏幕显示像素），按 [referenceWidth] 基准换算后作用于原图。
  final int fontSize;

  /// 颜色（ARGB 32 位）。
  final int colorArgb;

  /// 不透明度 0–100，默认 30。
  final int opacity;

  /// 旋转角度（度）。
  final int rotation;

  final WatermarkPosition position;

  /// 距边缘的像素边距。
  final int margin;

  /// 全屏斜铺（斜向等距重复，业界通用水印样式）；开启时忽略 [position]。
  final bool repeat;

  bool get isEmpty => text.trim().isEmpty || opacity <= 0;

  TextWatermark copyWithText(String text) => copyWith(text: text);

  TextWatermark copyWith({
    String? text,
    int? fontSize,
    int? colorArgb,
    int? opacity,
    int? rotation,
    WatermarkPosition? position,
    int? margin,
    bool? repeat,
  }) => TextWatermark(
    text: text ?? this.text,
    fontSize: fontSize ?? this.fontSize,
    colorArgb: colorArgb ?? this.colorArgb,
    opacity: opacity ?? this.opacity,
    rotation: rotation ?? this.rotation,
    position: position ?? this.position,
    margin: margin ?? this.margin,
    repeat: repeat ?? this.repeat,
  );
}

/// 把文字水印合成到位图，返回新图（不修改入参）。
img.Image applyTextWatermark(img.Image source, TextWatermark w) {
  if (w.isEmpty) return source;
  final result = img.Image.from(source);

  final alpha = (_a(w.colorArgb) * w.opacity / 100).round().clamp(0, 255);
  final color = img.ColorRgba8(
    _r(w.colorArgb),
    _g(w.colorArgb),
    _b(w.colorArgb),
    alpha,
  );
  // 字号与边距是屏幕显示像素，按原图宽度换算成位图像素
  // （3072 宽原图：字号 24 → 205px，与 360vp 屏宽预览的观感一致）
  final scale = source.width / TextWatermark.referenceWidth;
  final fontSize = math.max(6, (w.fontSize * scale).round());
  final margin = (w.margin * scale).round();

  // 用内嵌中文字体（按字号缩放），支持中文与 ASCII
  final font = CjkText.fontFor(w.text, fontSize);

  // 量出文字实际尺寸，用于定位与旋转画布。
  // 宽度按 xAdvance 累加，字库外字符跳过（与 drawString 的跳过行为一致）。
  var textW = 0;
  for (var c in w.text.codeUnits) {
    final ch = font.characters[c];
    if (ch != null) textW += ch.xAdvance;
  }
  // 高度含 yOffset，用 CjkText 的统一度量，避免与字形的留白规则脱节。
  final textH = CjkText.measureInkHeight(w.text, fontSize);
  if (textW <= 0 || textH <= 0) return result;

  // 在独立透明画布上画文字，支持旋转后再整体合成
  // 画布留 4px 余量，避免字形 xOffset/yOffset 为负时被裁切
  final layer = img.Image(width: textW + 4, height: textH + 4, numChannels: 4);
  img.drawString(layer, w.text, font: font, x: 2, y: 2, color: color);

  img.Image placed = layer;
  // 全屏斜铺走业界通用样式：默认斜向 30°（逆时针）；
  // 单枚水印保留用户设置的角度
  final angle = w.repeat && w.rotation == 0 ? -30 : w.rotation;
  if (angle != 0) {
    placed = img.copyRotate(
      layer,
      angle: angle.toDouble(),
      interpolation: img.Interpolation.linear,
    );
  }

  if (w.repeat) {
    // 斜向平铺：间距放大到与字块同尺寸（步距 = 字块 2 倍），
    // 视觉上松散覆盖整图
    final gapX = math.max(1, placed.width);
    final gapY = math.max(1, placed.height);
    for (var y = margin; y < result.height; y += placed.height + gapY) {
      for (var x = margin; x < result.width; x += placed.width + gapX) {
        img.compositeImage(result, placed, dstX: x, dstY: y);
      }
    }
  } else {
    final pos = _anchor(
      w.position,
      source.width,
      source.height,
      placed.width,
      placed.height,
      margin,
    );
    img.compositeImage(result, placed, dstX: pos.x, dstY: pos.y);
  }
  return result;
}

({int x, int y}) _anchor(
  WatermarkPosition p,
  int iw,
  int ih,
  int ww,
  int wh,
  int m,
) {
  final maxX = math.max(0, iw - ww);
  final maxY = math.max(0, ih - wh);
  return switch (p) {
    WatermarkPosition.topLeft => (x: m, y: m),
    WatermarkPosition.topRight => (x: math.max(0, maxX - m), y: m),
    WatermarkPosition.bottomLeft => (x: m, y: math.max(0, maxY - m)),
    WatermarkPosition.bottomRight => (
      x: math.max(0, maxX - m),
      y: math.max(0, maxY - m),
    ),
    WatermarkPosition.center => (x: (maxX / 2).round(), y: (maxY / 2).round()),
  };
}

int _a(int argb) => (argb >> 24) & 0xFF;
int _r(int argb) => (argb >> 16) & 0xFF;
int _g(int argb) => (argb >> 8) & 0xFF;
int _b(int argb) => argb & 0xFF;
