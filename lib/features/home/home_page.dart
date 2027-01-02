import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../ui/app_tokens.dart';
import '../../ui/components.dart';
import '../../ui/line_icon.dart';
import '../../ui/responsive.dart';
import 'engine_animation.dart';

/// 首页：纯功能入口（设计稿 home.html / 设计规范 08 节）。
///
/// 首页只放各功能入口卡片，不再集中导入图片；用户点击功能卡片直接进入
/// 对应功能页，在功能页内选择要处理的图片（进入即选图，数据不跨功能共享）。
///
/// 格式转换与图片压缩是同一个导出面板（参数同屏、一次编码，PRD 四章首 /
/// 五.6），仅入口文案不同。
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final form = appFormOf(context);
    return Scaffold(
      appBar: AppAppBar(
        title: '图片格式工厂',
        height: appBarHeightOf(context),
        actions: [
          AppBarActionButton(
            tooltip: '关于',
            icon: LineIcon.info,
            onPressed: () => context.push(AppRoutes.about),
          ),
        ],
      ),
      body: AppScreen(
        padding: EdgeInsets.zero,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = homeContentMaxWidth(context);
            final width = maxWidth.isFinite
                ? math.min(constraints.maxWidth, maxWidth)
                : constraints.maxWidth;
            // 横幅通栏贴顶贴边；下方内容按形态限宽并保留原左右/底部边距
            final bannerHeight =
                constraints.maxWidth / homeAnimationAspect(context);
            return SingleChildScrollView(
              key: const PageStorageKey<String>('home-scroll'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const EngineAnimation(),
                  const SizedBox(height: 16),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: math.max(
                        0,
                        constraints.maxHeight - bannerHeight - 16,
                      ),
                    ),
                    child: Align(
                      alignment: form == AppForm.pc
                          ? Alignment.center
                          : Alignment.topCenter,
                      child: SizedBox(
                        width: width,
                        child: Padding(
                          padding: homePaddingOf(context),
                          child: const Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [_FeatureGrid(), _HomeSign()],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 功能入口数据：图标 / 标题 / 英文小标 / 路由 / 渐变色 / 编号。
class _Entry {
  const _Entry(
    this.number,
    this.icon,
    this.title,
    this.tag,
    this.route,
    this.colors, {
    this.query,
  });

  final String number;
  final LineIcon icon;
  final String title;
  final String tag;
  final String route;

  /// 附加路由查询参数（如导出面板的 `entry=compress`），null 则不带参数。
  final String? query;

  /// 设计稿首页专属渐变（140deg）。
  final List<Color> colors;
}

const _entries = <_Entry>[
  _Entry('01', LineIcon.batch, '批量处理', 'BATCH', AppRoutes.pipeline, [
    Color(0xFF1B5E6B),
    Color(0xFF2B8794),
  ]),
  _Entry('02', LineIcon.crop, '裁剪', 'CROP', AppRoutes.crop, [
    Color(0xFF2B8794),
    Color(0xFF3F9FAE),
  ]),
  _Entry('03', LineIcon.image, '尺寸与比例', 'RESIZE', AppRoutes.resize, [
    Color(0xFF164A56),
    Color(0xFF2B8794),
  ]),
  _Entry('04', LineIcon.swap, '格式转换', 'CONVERT', AppRoutes.exportPanel, [
    Color(0xFF397A86),
    Color(0xFF6BB1B3),
  ]),
  _Entry('05', LineIcon.compress, '图片压缩', 'COMPRESS', AppRoutes.exportPanel, [
    Color(0xFF3F7D6B),
    Color(0xFF5C9E86),
  ], query: 'compress'),
  _Entry('06', LineIcon.annotate, '标注与打码', 'ANNOTATE', AppRoutes.annotate, [
    Color(0xFFB87628),
    Color(0xFFD3902F),
  ]),
];

class _FeatureGrid extends StatelessWidget {
  const _FeatureGrid();

  @override
  Widget build(BuildContext context) {
    final columns = homeGridColumns(context);
    return GridView.count(
      crossAxisCount: columns,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      mainAxisExtent: 86,
      childAspectRatio: 1,
      // 置零默认内边距，否则 GridView 会把底部 MediaQuery 安全区算进高度，
      // 导致标语与功能卡之间凭空多出一段间距
      padding: EdgeInsets.zero,
      children: [
        for (var i = 0; i < _entries.length; i++)
          _FeatureCard(
            index: i,
            number: _entries[i].number,
            icon: _entries[i].icon,
            title: _entries[i].title,
            tag: _entries[i].tag,
            colors: _entries[i].colors,
            onTap: () => context.push(
              _entries[i].query == null
                  ? _entries[i].route
                  : '${_entries[i].route}?entry=${_entries[i].query}',
            ),
          ),
      ],
    );
  }
}

class _FeatureCard extends StatefulWidget {
  const _FeatureCard({
    required this.index,
    required this.number,
    required this.icon,
    required this.title,
    required this.tag,
    required this.colors,
    required this.onTap,
  });

  /// 网格序号，用于入场动画错峰。
  final int index;
  final String number;
  final LineIcon icon;
  final String title;
  final String tag;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  State<_FeatureCard> createState() => _FeatureCardState();
}

class _FeatureCardState extends State<_FeatureCard>
    with SingleTickerProviderStateMixin {
  // 单一手势识别器：PressScale 与点击共用，避免双识别器竞争导致点击迟滞。
  bool _down = false;

  /// 入场动画：从底部升起 + 淡入，按网格序号错峰。
  late final AnimationController _enterController = AnimationController(
    vsync: this,
    duration: AppTokens.durationSlow,
  );
  late final Animation<double> _enter = CurvedAnimation(
    parent: _enterController,
    curve: AppTokens.ease,
  );

  @override
  void initState() {
    super.initState();
    // 首帧绘制后再启动：app 冷启动时原生闪屏 + 引擎首帧要几百毫秒，
    // 若在 initState 就计时，等页面可见时动画早已跑完，看不到升起过程。
    WidgetsBinding.instance.addPostFrameCallback((_) => _startEntrance());
  }

  void _startEntrance() {
    if (!mounted) return;
    if (WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations) {
      // 减弱动效：直接显示终态。
      _enterController.value = 1;
      return;
    }
    // 首帧后留 1 帧缓冲，再按卡片序号错峰升起（自左上到右下）。
    Future<void>.delayed(Duration(milliseconds: 60 + 60 * widget.index), () {
      if (mounted) _enterController.forward();
    });
  }

  @override
  void dispose() {
    _enterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wideCard =
        appFormOf(context) == AppForm.tri || appFormOf(context) == AppForm.pc;
    return AnimatedBuilder(
      animation: _enter,
      builder: (context, child) => Opacity(
        opacity: _enter.value,
        child: Transform.translate(
          offset: Offset(0, (1 - _enter.value) * 24),
          child: child,
        ),
      ),
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: AppTokens.durationFast,
        curve: AppTokens.ease,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            onTapDown: (_) => setState(() => _down = true),
            onTapUp: (_) => setState(() => _down = false),
            onTapCancel: () => setState(() => _down = false),
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            child: Ink(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFDFEFE), Color(0xFFF2F6F8)],
                ),
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                border: Border.all(color: AppTokens.line),
                boxShadow: AppTokens.shadows,
              ),
              padding: EdgeInsets.zero,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: wideCard
                          ? const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 18,
                            )
                          : const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 15,
                            ),
                      child: Row(
                        children: [
                          _FeatureIcon(
                            icon: widget.icon,
                            colors: widget.colors,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    height: 1.25,
                                    fontWeight: FontWeight(650),
                                    color: AppTokens.ink1,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  widget.tag,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: AppTokens.monoFontFamily,
                                    fontFamilyFallback:
                                        AppTokens.monoFontFallback,
                                    fontSize: 9,
                                    height: 1.15,
                                    fontWeight: FontWeight(700),
                                    letterSpacing: 1.6,
                                    color: AppTokens.brandCyan,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // 设计稿 .fno：相对卡片顶/右定位的右上角角标，不与标题齐平。
                  Positioned(
                    top: 8,
                    right: 10,
                    child: Text(
                      widget.number,
                      style: const TextStyle(
                        fontFamily: AppTokens.monoFontFamily,
                        fontFamilyFallback: AppTokens.monoFontFallback,
                        fontSize: 9,
                        fontWeight: FontWeight(700),
                        letterSpacing: 0.5,
                        color: AppTokens.ink4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 46×46 渐变图标：白色线性图标 + 仪表刻度内环 + 顶部高光。
class _FeatureIcon extends StatelessWidget {
  const _FeatureIcon({required this.icon, required this.colors});

  final LineIcon icon;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x381E3C48),
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x4DFFFFFF), Colors.transparent],
                  stops: [0, 0.55],
                ),
              ),
            ),
          ),
          // 仪表刻度内环（.fi::after）
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: const Color(0x47FFFFFF)),
                ),
              ),
            ),
          ),
          Center(child: LineDraw(icon, size: 23, color: Colors.white)),
        ],
      ),
    );
  }
}

/// 底部标语（design/home.html `.home-sign`）：左星 + 文字 + 右星呼吸。
class _HomeSign extends StatefulWidget {
  const _HomeSign();

  @override
  State<_HomeSign> createState() => _HomeSignState();
}

class _HomeSignState extends State<_HomeSign>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _seconds = ValueNotifier(0);
  Ticker? _ticker;

  bool _animated = false;

  @override
  void initState() {
    super.initState();
    if (!WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations) {
      _animated = true;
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
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _Sparkle(seconds: _seconds, phase: 0, animated: _animated),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 9),
            child: Text(
              '让每一张图片，刚刚好',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight(540),
                letterSpacing: 0.5,
                color: AppTokens.ink4,
              ),
            ),
          ),
          _Sparkle(seconds: _seconds, phase: 1.3, animated: _animated),
        ],
      ),
    );
  }
}

class _Sparkle extends StatelessWidget {
  const _Sparkle({
    required this.seconds,
    required this.phase,
    required this.animated,
  });

  final ValueNotifier<double> seconds;
  final double phase;
  final bool animated;

  @override
  Widget build(BuildContext context) {
    if (!animated) return const _SparkleMark(opacity: 0.75);
    return ValueListenableBuilder<double>(
      valueListenable: seconds,
      builder: (context, t, _) {
        final p = ((t + phase) / 2.6) % 1;
        final opacity = 0.5 + 0.5 * (0.5 - 0.5 * math.cos(p * math.pi * 2));
        return _SparkleMark(opacity: opacity);
      },
    );
  }
}

/// 四芒星填充标记（design/home.html `.home-sign-mark` 的 SVG path）。
class _SparkleMark extends StatelessWidget {
  const _SparkleMark({required this.opacity});

  final double opacity;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size.square(14),
      painter: _SparklePainter(opacity),
    );
  }
}

class _SparklePainter extends CustomPainter {
  const _SparklePainter(this.opacity);

  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final path = Path()
      ..moveTo(12 * s, 2 * s)
      ..lineTo(14.2 * s, 8.6 * s)
      ..lineTo(21 * s, 12 * s)
      ..lineTo(14.2 * s, 15.4 * s)
      ..lineTo(12 * s, 22 * s)
      ..lineTo(9.8 * s, 15.4 * s)
      ..lineTo(3 * s, 12 * s)
      ..lineTo(9.8 * s, 8.6 * s)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = AppTokens.accentAmber.withValues(alpha: opacity)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.opacity != opacity;
}
