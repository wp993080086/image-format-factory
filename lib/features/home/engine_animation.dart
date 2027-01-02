import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../ui/app_tokens.dart';
import '../../ui/responsive.dart';

/// 首页像素流水线横幅：通栏贴顶贴边，宽度变化时延展传送带与工位，机器人保持
/// 1:1 比例居中。
///
/// 两种画幅对应设计稿：
/// - 阔直板 / 双折叠：440×120 / 747×120 横条（包裹沿传送带循环）；
/// - 三折叠 / PC：1108×170 / 1642×170 宽幅（机器人居中，包裹停在工位）。
class EngineAnimation extends StatefulWidget {
  const EngineAnimation({super.key});

  @override
  State<EngineAnimation> createState() => _EngineAnimationState();
}

class _EngineAnimationState extends State<EngineAnimation>
    with SingleTickerProviderStateMixin {
  /// 秒数通知器：Ticker 只改值，painter 通过 repaint 监听重绘。
  final ValueNotifier<double> _seconds = ValueNotifier(0);
  Ticker? _ticker;

  @override
  void initState() {
    super.initState();
    if (!WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations) {
      _ticker = createTicker((elapsed) {
        _seconds.value = elapsed.inMicroseconds / 1000000;
      })..start();
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final form = appFormOf(context);
    final tall = form == AppForm.tri || form == AppForm.pc;
    final aspect = homeAnimationAspect(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 440.0;
        return SizedBox(
          width: width,
          height: width / aspect,
          child: CustomPaint(painter: _EnginePainter(_seconds, tall: tall)),
        );
      },
    );
  }
}

class _EnginePainter extends CustomPainter {
  _EnginePainter(this.seconds, {required this.tall}) : super(repaint: seconds);

  final ValueNotifier<double> seconds;
  final bool tall;

  static const _bgTop = Color(0xFFF8FBFC);
  static const _bgBottom = Color(0xFFE6EEF2);
  static const _beltTop = Color(0xFF2B8794);
  static const _beltBottom = Color(0xFF164A56);
  static const _teethLight = Color(0x12FFFFFF);
  static const _teethDark = Color(0x730E3A44);
  static const _grid = Color(0x262B8794);
  static const _divider = Color(0xFFC9D8DE);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    // 以设计稿 viewBox 为逻辑坐标绘制，整体等比缩放到实际画框。
    final scale = h / (tall ? 170 : 120);
    final logicalW = w / scale;
    canvas.save();
    canvas.scale(scale);
    if (tall) {
      _paintTall(canvas, logicalW);
    } else {
      _paintShort(canvas, logicalW);
    }
    canvas.restore();
  }

  void _paintShort(Canvas canvas, double w) {
    const h = 120.0;
    const beltTop = 86.0;
    const beltHeight = 12.0;
    final t = seconds.value;

    _background(canvas, w, h);
    _header(canvas, w, top: 12, baseline: 15, ledTop: 9, dividerY: 21);
    _robotAt(canvas, w, beltTop, t);
    _belt(
      canvas,
      w,
      beltTop,
      beltHeight,
      t,
      rollers: _evenRollers(
        w,
        count: math.max(3, (w / 115).round()),
        y: beltTop + beltHeight / 2,
      ),
    );
    _packages(canvas, w, beltTop, t);
    _armsAt(canvas, w, beltTop, t);
    _footer(canvas, w, baseline: 113, left: 12, right: w - 12);
  }

  void _paintTall(Canvas canvas, double w) {
    const h = 170.0;
    const beltTop = 138.0;
    const beltHeight = 14.0;
    final t = seconds.value;

    _background(canvas, w, h);
    _header(canvas, w, top: 14, baseline: 17, ledTop: 10, dividerY: 24);
    _robotAt(canvas, w, beltTop, t);
    _belt(
      canvas,
      w,
      beltTop,
      beltHeight,
      t,
      rollers: _evenRollers(
        w,
        count: math.max(3, (w / 115).round()),
        y: beltTop + beltHeight / 2,
      ),
    );
    _busyPackages(canvas, w, beltTop);
    _armsAt(canvas, w, beltTop, t);
    _footer(canvas, w, baseline: 163, left: 14, right: w - 12);
  }

  @override
  bool shouldRepaint(_EnginePainter old) => old.tall != tall;

  List<Offset> _evenRollers(double w, {required int count, required double y}) {
    final step = w / count;
    return [for (var i = 0; i < count; i++) Offset(step * (i + 0.5), y)];
  }

  void _background(Canvas canvas, double w, double h) {
    final rect = Rect.fromLTWH(0, 0, w, h);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_bgTop, _bgBottom],
        ).createShader(rect),
    );
    final grid = Paint()..color = _grid;
    for (var x = 0.0; x < w; x += 10) {
      for (var y = 0.0; y < h; y += 10) {
        canvas.drawRect(Rect.fromLTWH(x, y, 1, 1), grid);
      }
    }
  }

  void _header(
    Canvas canvas,
    double w, {
    required double top,
    required double baseline,
    required double ledTop,
    required double dividerY,
  }) {
    _text(
      canvas,
      'PX-FACTORY // LINE-01',
      top,
      baseline,
      7,
      AppTokens.brandCyan,
    );
    final ledColors = [
      const Color(0xFF2F9E7B),
      const Color(0xFFD3902F),
      const Color(0xFF2B8794),
    ];
    final t = seconds.value;
    final ledStart = w - 94;
    for (var i = 0; i < ledColors.length; i++) {
      final color = ledColors[i];
      final phase = (t / 1.6 + i * (0.5 / 1.6)) % 1;
      canvas.drawRect(
        Rect.fromLTWH(ledStart + i * 10, ledTop, 5, 5),
        Paint()
          ..color = color.withValues(alpha: phase <= 0.6 ? 1 : 0.25)
          ..isAntiAlias = false,
      );
    }
    _text(
      canvas,
      'RUNNING',
      w - 12,
      baseline,
      7,
      AppTokens.brandCyan,
      alignRight: true,
    );
    canvas.drawRect(
      Rect.fromLTWH(top, dividerY, w - top * 2, 1),
      Paint()
        ..color = _divider
        ..isAntiAlias = false,
    );
  }

  void _footer(
    Canvas canvas,
    double w, {
    required double baseline,
    required double left,
    required double right,
  }) {
    _text(
      canvas,
      'AUTO · LOCAL · OFFLINE',
      left,
      baseline,
      6.5,
      AppTokens.ink4,
      letterSpacing: 1,
    );
    _text(
      canvas,
      'CYCLE 03 / 06',
      right,
      baseline,
      6.5,
      AppTokens.ink4,
      alignRight: true,
      letterSpacing: 1,
    );
    if (w >= 640) {
      final tick = Paint()
        ..color = AppTokens.brandCyan.withValues(alpha: 0.22)
        ..isAntiAlias = false;
      for (var x = 180.0; x < w - 150; x += 28) {
        canvas.drawRect(Rect.fromLTWH(x, baseline - 3, 2, 3), tick);
      }
    }
  }

  void _robotAt(Canvas canvas, double w, double beltTop, double t) {
    canvas.save();
    canvas.translate(w / 2 - 210, beltTop - 86);
    _robot(canvas, t);
    canvas.restore();
  }

  void _armsAt(Canvas canvas, double w, double beltTop, double t) {
    canvas.save();
    canvas.translate(w / 2 - 210, beltTop - 86);
    _arms(canvas, t);
    canvas.restore();
  }

  void _robot(Canvas canvas, double t) {
    void rect(double x, double y, double w, double h, Color color) {
      canvas.drawRect(
        Rect.fromLTWH(x, y, w, h),
        Paint()
          ..color = color
          ..isAntiAlias = false,
      );
    }

    // 天线
    rect(209, 22, 2, 6, AppTokens.accentAmber);
    rect(207, 20, 6, 3, AppTokens.accentAmber);
    // 头
    rect(196, 28, 28, 26, AppTokens.brandDeep);
    rect(199, 31, 22, 19, AppTokens.brandCyan);
    rect(199, 31, 22, 2, AppTokens.brandSteel);
    // 眼睛（4s 周期瞬时眨眼，右眼错开 0.12s）
    for (final (i, cx) in [205.0, 215.0].indexed) {
      final phase = (t / 4 + i * 0.03) % 1;
      final alpha = (phase > 0.92 && phase < 0.97) ? 0.15 : 1.0;
      canvas.drawCircle(
        Offset(cx, 40),
        4.5,
        Paint()..color = AppTokens.brandSteel.withValues(alpha: 0.35 * alpha),
      );
      canvas.drawCircle(
        Offset(cx, 40),
        3.5,
        Paint()..color = AppTokens.accentAmber.withValues(alpha: alpha),
      );
      canvas.drawCircle(
        Offset(cx - 1, 39),
        1,
        Paint()..color = const Color(0xBFFFFFFF).withValues(alpha: alpha),
      );
    }
    rect(193, 36, 3, 9, AppTokens.brandPrimary);
    rect(224, 36, 3, 9, AppTokens.brandPrimary);
    // 颈 / 躯干
    rect(205, 54, 10, 5, AppTokens.brandPrimary);
    rect(194, 59, 32, 27, AppTokens.brandDeep);
    rect(197, 62, 26, 20, AppTokens.brandCyan);
    rect(197, 62, 26, 2, AppTokens.brandSteel);
    final corePhase = (t / 2) % 1;
    rect(
      206,
      67,
      8,
      9,
      AppTokens.accentAmber.withValues(
        alpha: 0.65 + 0.35 * (0.5 + 0.5 * math.sin(corePhase * math.pi * 2)),
      ),
    );
    rect(200, 76, 9, 2, AppTokens.brandSteel);
    rect(211, 76, 9, 2, AppTokens.brandSteel);
    // 肩 / 腿 / 脚
    rect(188, 59, 8, 11, AppTokens.brandDeep);
    rect(224, 59, 8, 11, AppTokens.brandDeep);
    rect(199, 85, 8, 12, AppTokens.brandPrimary);
    rect(213, 85, 8, 12, AppTokens.brandPrimary);
    rect(197, 95, 12, 4, AppTokens.brandDeep);
    rect(211, 95, 12, 4, AppTokens.brandDeep);
  }

  void _belt(
    Canvas canvas,
    double w,
    double beltTop,
    double beltHeight,
    double t, {
    required List<Offset> rollers,
  }) {
    void rect(double x, double y, double w, double h, Color color) {
      canvas.drawRect(
        Rect.fromLTWH(x, y, w, h),
        Paint()
          ..color = color
          ..isAntiAlias = false,
      );
    }

    canvas.drawRect(
      Rect.fromLTWH(0, beltTop, w, beltHeight),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_beltTop, _beltBottom],
        ).createShader(Rect.fromLTWH(0, beltTop, w, beltHeight))
        ..isAntiAlias = false,
    );
    // 齿纹：16px 周期横向滚动
    final shift = (t / 1.1 % 1) * 16;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, beltTop, w, beltHeight));
    for (var x = -16.0; x < w + 32; x += 16) {
      rect(x + shift, beltTop, 8, beltHeight, _teethLight);
      rect(x + 8 + shift, beltTop, 1, beltHeight, _teethDark);
    }
    canvas.restore();
    rect(0, beltTop, w, 2, AppTokens.brandSteel.withValues(alpha: 0.55));
    // 滚轮：1.1s 转动
    final angle = (t / 1.1 % 1) * math.pi * 2;
    for (final center in rollers) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(angle);
      rect(-4, -4, 8, 8, AppTokens.brandSteel);
      rect(-2, -2, 4, 4, AppTokens.brandDeep);
      canvas.restore();
    }
  }

  void _drawPackage(
    Canvas canvas,
    double x,
    double top,
    double opacity, {
    bool odd = false,
  }) {
    canvas.save();
    canvas.translate(x, top);
    final fill = odd ? const Color(0xFFDFE8EC) : const Color(0xFFE7EFF2);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 30, 18),
      Paint()..color = fill.withValues(alpha: opacity),
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 30, 18),
      Paint()
        ..color = const Color(0xFF1B5E6B).withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 30, 3),
      Paint()..color = const Color(0xBFFFFFFF).withValues(alpha: opacity),
    );
    canvas.drawRect(
      const Rect.fromLTWH(12, 0, 5, 18),
      Paint()..color = AppTokens.brandCyan.withValues(alpha: opacity),
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 9, 30, 1),
      Paint()..color = AppTokens.brandSteel.withValues(alpha: 0.6 * opacity),
    );
    canvas.drawRect(
      const Rect.fromLTWH(21, 4, 6, 5),
      Paint()..color = AppTokens.accentAmber.withValues(alpha: opacity),
    );
    canvas.restore();
  }

  void _packages(Canvas canvas, double w, double beltTop, double t) {
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, beltTop - 20, w, 20));
    for (var i = 0; i < 3; i++) {
      final p = (t / 6 + i / 3) % 1;
      final opacity = p < 0.06
          ? p / 0.06
          : p > 0.92
          ? (1 - p) / 0.08
          : 1.0;
      final x = p < 0.92
          ? -40 + (w - 10) * (p / 0.92)
          : w - 50 + 40 * ((p - 0.92) / 0.08);
      _drawPackage(canvas, x, beltTop - 18, opacity.clamp(0, 1), odd: i.isOdd);
    }
    canvas.restore();
  }

  void _busyPackages(Canvas canvas, double w, double beltTop) {
    // 与设计稿一致：按 1040 基准宽比例分布（左侧 1 个 + 右侧 2 个）
    _drawPackage(canvas, (w * 150 / 1040).roundToDouble(), beltTop - 18, 1);
    _drawPackage(
      canvas,
      (w * 760 / 1040).roundToDouble(),
      beltTop - 18,
      1,
      odd: true,
    );
    _drawPackage(canvas, (w * 880 / 1040).roundToDouble(), beltTop - 18, 1);
  }

  void _arms(Canvas canvas, double t) {
    final phase = (t / 2) % 1;
    // 0→45% 抬起，45~55% 下压保持，55%→100% 抬起
    double bump(double p) {
      if (p < 0.35) return 0;
      if (p < 0.45) return (p - 0.35) / 0.10;
      if (p <= 0.55) return 1;
      if (p < 0.65) return (0.65 - p) / 0.10;
      return 0;
    }

    final leftDrop = 7 * bump(phase);
    final rightDrop = 6 * (1 - bump(phase));
    _arm(canvas, 187, leftDrop, left: true);
    _arm(canvas, 225, rightDrop, left: false);
    final claw = 2 * bump(phase);
    _claw(canvas, 185, claw, 193, -claw);
    _claw(canvas, 223, claw, 231, -claw);
  }

  void _arm(Canvas canvas, double x, double drop, {required bool left}) {
    canvas.save();
    canvas.translate(0, drop);
    void rect(double x, double y, double w, double h, Color color) {
      canvas.drawRect(
        Rect.fromLTWH(x, y, w, h),
        Paint()
          ..color = color
          ..isAntiAlias = false,
      );
    }

    rect(x, 60, 8, 16, AppTokens.brandCyan);
    rect(left ? x : x + 6, 60, 2, 16, AppTokens.brandSteel);
    rect(x - 2, 74, 12, 6, AppTokens.brandDeep);
    canvas.restore();
  }

  void _claw(
    Canvas canvas,
    double leftX,
    double leftDx,
    double rightX,
    double rightDx,
  ) {
    final paint = Paint()
      ..color = AppTokens.accentAmber
      ..isAntiAlias = false;
    canvas.drawRect(Rect.fromLTWH(leftX + leftDx, 79, 4, 8), paint);
    canvas.drawRect(Rect.fromLTWH(rightX + rightDx, 79, 4, 8), paint);
  }

  void _text(
    Canvas canvas,
    String text,
    double x,
    double y,
    double size,
    Color color, {
    bool alignRight = false,
    double letterSpacing = 0.6,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: AppTokens.monoFontFamily,
          fontFamilyFallback: AppTokens.monoFontFallback,
          fontSize: size,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: letterSpacing,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(alignRight ? x - painter.width : x, y - size * 0.82),
    );
  }
}
