import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../ui/app_tokens.dart';

/// 首页像素流水线（design/home.html `.engine-anim`，390×120）。
///
/// 按 SVG 原坐标绘制：面朝正面的人形机器人站在传送带后方，三个包裹依次
/// 经过夹爪。所有动画由一个 Ticker 驱动，各元素按自身周期取模，互不牵连；
/// 动画只触发 CustomPaint 重绘，不重建页面树。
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
    if (!WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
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
    return AspectRatio(
      aspectRatio: 390 / 120,
      child: CustomPaint(
        painter: _EnginePainter(_seconds),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _EnginePainter extends CustomPainter {
  _EnginePainter(this.seconds) : super(repaint: seconds);

  final ValueNotifier<double> seconds;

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
    final scale = size.width / 390;
    canvas.save();
    canvas.scale(scale, size.height / 120);
    final t = seconds.value;

    _background(canvas);
    _header(canvas, t);
    _robot(canvas, t);
    _belt(canvas, t);
    _packages(canvas, t);
    _arms(canvas, t);
    _footer(canvas);

    canvas.restore();
  }

  @override
  bool shouldRepaint(_EnginePainter old) => false;

  void _background(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 390, 120),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_bgTop, _bgBottom],
        ).createShader(const Rect.fromLTWH(0, 0, 390, 120)),
    );
    final grid = Paint()..color = _grid;
    for (var x = 0.0; x < 390; x += 10) {
      for (var y = 0.0; y < 120; y += 10) {
        canvas.drawRect(Rect.fromLTWH(x, y, 1, 1), grid);
      }
    }
  }

  void _header(Canvas canvas, double t) {
    _text(canvas, 'PX-FACTORY // LINE-01', 12, 15, 7, AppTokens.brandCyan);
    final ledColors = [
      const Color(0xFF2F9E7B),
      const Color(0xFFD3902F),
      const Color(0xFF2B8794),
    ];
    for (var i = 0; i < ledColors.length; i++) {
      final color = ledColors[i];
      final phase = (t / 1.6 + i * (0.5 / 1.6)) % 1;
      canvas.drawRect(
        Rect.fromLTWH(296.0 + i * 10, 9, 5, 5),
        Paint()
          ..color = color.withValues(alpha: phase <= 0.6 ? 1 : 0.25)
          ..isAntiAlias = false,
      );
    }
    _text(canvas, 'RUNNING', 379, 15, 7, AppTokens.brandCyan, alignRight: true);
    canvas.drawRect(
      const Rect.fromLTWH(12, 21, 366, 1),
      Paint()..color = _divider..isAntiAlias = false,
    );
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
      canvas.drawCircle(Offset(cx, 40), 4.5,
          Paint()..color = AppTokens.brandSteel.withValues(alpha: 0.35 * alpha));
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

  void _belt(Canvas canvas, double t) {
    void rect(double x, double y, double w, double h, Color color) {
      canvas.drawRect(
        Rect.fromLTWH(x, y, w, h),
        Paint()
          ..color = color
          ..isAntiAlias = false,
      );
    }
    rect(
      0,
      86,
      390,
      12,
      const Color(0x00000000),
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 86, 390, 12),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_beltTop, _beltBottom],
        ).createShader(const Rect.fromLTWH(0, 86, 390, 12))
        ..isAntiAlias = false,
    );
    // 齿纹：16px 周期横向滚动
    final shift = (t / 1.1 % 1) * 16;
    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(0, 86, 390, 12));
    for (var x = -16.0; x < 406; x += 16) {
      rect(x + shift, 86, 8, 12, _teethLight);
      rect(x + 8 + shift, 86, 1, 12, _teethDark);
    }
    canvas.restore();
    rect(0, 86, 390, 2, AppTokens.brandSteel.withValues(alpha: 0.55));
    // 滚轮：1.1s 转动
    final angle = (t / 1.1 % 1) * math.pi * 2;
    for (final cx in [60.0, 154.0, 334.0]) {
      canvas.save();
      canvas.translate(cx, 92);
      canvas.rotate(angle);
      rect(-4, -4, 8, 8, AppTokens.brandSteel);
      rect(-2, -2, 4, 4, AppTokens.brandDeep);
      canvas.restore();
    }
  }

  void _packages(Canvas canvas, double t) {
    for (final i in [0, 1, 2]) {
      final p = (t / 6 + (i == 0 ? 0 : (i == 1 ? 4 / 6 : 2 / 6))) % 1;
      final x = p < 0.92 ? -40 + 380 * p / 0.92 : 340 + 40 * (p - 0.92) / 0.08;
      final opacity = p < 0.06
          ? p / 0.06
          : p > 0.92
              ? (1 - p) / 0.08
              : 1.0;
      canvas.save();
      canvas.translate(x, 0);
      canvas.clipRect(const Rect.fromLTWH(0, 66, 390, 22));
      canvas.drawRect(
        const Rect.fromLTWH(20, 68, 30, 18),
        Paint()
          ..color = (i == 1 ? const Color(0xFFDFE8EC) : const Color(0xFFE7EFF2))
              .withValues(alpha: opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      final fill = Paint()
        ..color = (i == 1 ? const Color(0xFFDFE8EC) : const Color(0xFFE7EFF2))
            .withValues(alpha: opacity)
        ..isAntiAlias = false;
      canvas.drawRect(const Rect.fromLTWH(20, 68, 30, 18), fill);
      canvas.drawRect(
        const Rect.fromLTWH(20, 68, 30, 3),
        Paint()..color = const Color(0xBFFFFFFF).withValues(alpha: opacity),
      );
      canvas.drawRect(
        const Rect.fromLTWH(32, 68, 5, 18),
        Paint()..color = AppTokens.brandCyan.withValues(alpha: opacity),
      );
      canvas.drawRect(
        const Rect.fromLTWH(20, 77, 30, 1),
        Paint()..color = AppTokens.brandSteel.withValues(alpha: 0.6 * opacity),
      );
      canvas.drawRect(
        const Rect.fromLTWH(41, 72, 6, 5),
        Paint()..color = AppTokens.accentAmber.withValues(alpha: opacity),
      );
      canvas.restore();
    }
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

  void _claw(Canvas canvas, double leftX, double leftDx, double rightX,
      double rightDx) {
    final paint = Paint()..color = AppTokens.accentAmber..isAntiAlias = false;
    canvas.drawRect(Rect.fromLTWH(leftX + leftDx, 79, 4, 8), paint);
    canvas.drawRect(Rect.fromLTWH(rightX + rightDx, 79, 4, 8), paint);
  }

  void _footer(Canvas canvas) {
    _text(canvas, 'AUTO · LOCAL · OFFLINE', 12, 113, 6.5, AppTokens.ink4,
        letterSpacing: 1);
    _text(canvas, 'CYCLE 03 / 06', 379, 113, 6.5, AppTokens.ink4,
        alignRight: true, letterSpacing: 1);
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
