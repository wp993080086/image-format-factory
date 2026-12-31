import 'dart:math' as math;
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'app_tokens.dart';
import 'line_icon.dart';
import 'responsive.dart';

/// 页顶返回按钮：「<」形 chevron（设计规范），替代默认的箭头 BackButton。
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: '返回',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 38, height: 38),
      icon: Transform.rotate(
        angle: math.pi,
        child: const LineDraw(
          LineIcon.chevronRight,
          size: 21,
          color: AppTokens.ink2,
        ),
      ),
      onPressed: onPressed ?? () => Navigator.maybePop(context),
    );
  }
}

/// 顶栏右侧图标动作（设计稿 .dev-appbar .act .icon-btn：36×36、20 图标）。
class AppBarActionButton extends StatelessWidget {
  const AppBarActionButton({
    super.key,
    required this.tooltip,
    required this.icon,
    this.onPressed,
    this.iconSize = 20,
  });

  final String tooltip;
  final LineIcon icon;
  final VoidCallback? onPressed;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      icon: LineDraw(
        icon,
        size: iconSize,
        color: onPressed == null ? AppTokens.ink4 : AppTokens.ink2,
      ),
    );
  }
}

/// 全局顶栏（design/HarmonyOS/harmony.css `.dev-appbar`）：
/// 银白渐变底 + 青→琥珀渐变细线；PC 形态标题左对齐（桌面窗口惯例）。
///
/// [height] 由页面按窗口宽度传入（常规 50vp、PC 52vp，见 [appBarHeightOf]）。
class AppAppBar extends StatelessWidget implements PreferredSizeWidget {
  const AppAppBar({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.height = 50,
  });

  final String title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool automaticallyImplyLeading;
  final double height;

  @override
  Size get preferredSize => Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final pc = appFormOf(context) == AppForm.pc;
    return AppBar(
      automaticallyImplyLeading: automaticallyImplyLeading,
      leading: leading,
      leadingWidth: pc ? 54 : 50,
      title: Text(
        title,
        style: TextStyle(
          fontSize: pc ? 16.5 : 16,
          fontWeight: const FontWeight(650),
          color: AppTokens.ink1,
          letterSpacing: 0.4,
        ),
      ),
      centerTitle: !pc,
      titleSpacing: pc ? 4 : 0,
      actions: actions == null
          ? null
          : [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: actions!),
              ),
            ],
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: height,
      flexibleSpace: const Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFF6F9FA), Color(0xFFF0F4F6)],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Color(0x802B8794),
                    Color(0x66D3902F),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 全局屏幕底纹（design/shared.css `.screen`）：冷银白底 + 20px 网格 + 缓慢扫描线。
///
/// 扫描线只在有动画时运行；系统开启「减弱动效」时保留静态底纹。
class AppScreen extends StatefulWidget {
  const AppScreen({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 24),
    this.scan = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool scan;

  @override
  State<AppScreen> createState() => _AppScreenState();
}

class _AppScreenState extends State<AppScreen>
    with SingleTickerProviderStateMixin {
  AnimationController? _scan;

  @override
  void initState() {
    super.initState();
    if (widget.scan &&
        !WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations) {
      _scan = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 9),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _scan?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scan = _scan;
    return Stack(
      fit: StackFit.expand,
      children: [
        const Positioned.fill(child: AppScreenGrid()),
        Positioned.fill(
          child: Padding(padding: widget.padding, child: widget.child),
        ),
        if (scan != null)
          AnimatedBuilder(
            animation: scan,
            builder: (context, _) {
              final top = -140 + 1040 * scan.value;
              return Positioned(
                top: top,
                left: 0,
                right: 0,
                height: 120,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Color(0x0D2B8794),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// 全局屏幕网格底纹（设计稿 .screen 背景：20px 网格 + 顶部径向青光）。
/// 供 AppScreen 及需要铺底的页面复用，避免各页重复实现。
class AppScreenGrid extends StatelessWidget {
  const AppScreenGrid({super.key});

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(painter: _ScreenGridPainter());
  }
}

class _ScreenGridPainter extends CustomPainter {
  const _ScreenGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppTokens.pageBg);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.1),
          radius: 1.1,
          colors: [Color(0x142B8794), Colors.transparent],
        ).createShader(Offset.zero & size),
    );
    final grid = Paint()
      ..color = const Color(0x0C2B5F6E)
      ..strokeWidth = 1;
    for (var x = 0.0; x <= size.width; x += 20) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 0.0; y <= size.height; y += 20) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
  }

  @override
  bool shouldRepaint(_ScreenGridPainter old) => false;
}

/// 按压缩放：统一所有可点击元素的按压反馈（设计稿 :active scale）。
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.scale = 0.97});

  final Widget child;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: AppTokens.durationFast,
        curve: AppTokens.ease,
        child: widget.child,
      ),
    );
  }
}

/// 统一卡片：1px 描边 + 18px 圆角 + 分层柔和阴影。
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.tinted = false,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool tinted;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(
          color: tinted
              ? AppTokens.brandCyan.withValues(alpha: 0.34)
              : AppTokens.line,
        ),
        boxShadow: AppTokens.shadows,
        gradient: tinted
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppTokens.tintCyan, AppTokens.tintAmber],
              )
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFDFEFE),
                  Color(0xFFF6F9FA),
                  Color(0xFFEFF4F6),
                ],
                stops: [0, 0.6, 1],
              ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// 参数提示条：浅色卡片 + 信息图标，用于告知导出限制（透明通道丢失、
/// HDR Vivid 不保留等）。文字自动换行，不改变页面其余布局。
class AppHintBar extends StatelessWidget {
  const AppHintBar({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      tinted: true,
      padding: const EdgeInsets.all(AppTokens.spaceMd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline,
            size: 18,
            color: AppTokens.brandPrimary,
          ),
          const SizedBox(width: AppTokens.spaceSm),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: AppTokens.brandDeep),
            ),
          ),
        ],
      ),
    );
  }
}

/// 分组标题（设计稿 .section-title）：渐变竖条 + 小号大字距三级文本。
class SectionLabel extends StatelessWidget {
  const SectionLabel(
    this.text, {
    super.key,
    this.top = AppTokens.spaceXs,
    this.bottom = 11,
  });

  final String text;
  final double top;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: 2, top: top, bottom: bottom),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 4,
            height: 11,
            decoration: BoxDecoration(
              gradient: AppTokens.brandGradient,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTokens.ink3,
              letterSpacing: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

/// 渐变主按钮：品牌渐变 + 内高光 + 光晕，按压回弹。
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.expanded = true,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppTokens.spaceLg,
      vertical: AppTokens.spaceMd + 2,
    ),
  });

  factory GradientButton.icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    bool expanded = true,
    EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
      horizontal: AppTokens.spaceLg,
      vertical: AppTokens.spaceMd + 2,
    ),
  }) {
    return GradientButton(
      key: key,
      onPressed: onPressed,
      expanded: expanded,
      padding: padding,
      child: Row(
        mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          icon,
          const SizedBox(width: AppTokens.spaceSm - 1),
          label,
        ],
      ),
    );
  }

  final VoidCallback? onPressed;
  final Widget child;
  final bool expanded;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    // 以 FilledButton 承载点击与语义（保留 widgetWithText(FilledButton) 测试锚点），
    // 渐变背景交给外层 DecoratedBox 绘制，FilledButton 自身背景透明。
    return PressScale(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: enabled
              ? AppTokens.brandGradient
              : const LinearGradient(
                  colors: [AppTokens.lineStrong, AppTokens.lineStrong],
                ),
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: enabled
              ? const Border(top: BorderSide(color: Color(0x47FFFFFF)))
              : null,
          boxShadow: enabled ? AppTokens.glow : null,
        ),
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledForegroundColor: AppTokens.ink3,
            shadowColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            padding: padding,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight(650),
              letterSpacing: 0.2,
            ),
          ),
          child: SizedBox(
            width: expanded ? double.infinity : null,
            child: DefaultTextStyle(
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
              child: IconTheme(
                data: const IconThemeData(size: 18, color: Colors.white),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 统一底部面板（裁剪 / 尺寸 / 标注 / 导出 / 批量共用）。
///
/// - 单栏堆叠（设计稿 .stack-panel）：顶部 1px 描边 + 左上渐隐品牌线；
/// - 宽屏分栏（设计稿 .pane-panel）：左侧分隔线 + 竖向青→琥珀渐隐线，
///   内容在面板内滚动，滚动位置通过 PageStorage 在形态切换时保留。
class AppPanel extends StatelessWidget {
  const AppPanel({
    super.key,
    required this.child,
    this.padding = editorStackPanelPadding,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    if (isWideEditorLayout(context)) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF8FAFB), AppTokens.surface2],
          ),
          border: Border(left: BorderSide(color: AppTokens.line)),
        ),
        child: Stack(
          children: [
            // 左侧竖向渐隐线（.pane-panel::before）
            const Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x992B8794),
                      Color(0x002B8794),
                      Color(0x002B8794),
                      Color(0x61D3902F),
                    ],
                    stops: [0, 0.3, 0.7, 1],
                  ),
                ),
              ),
            ),
            SingleChildScrollView(
              key: const PageStorageKey<String>('app-editor-panel'),
              padding: editorPanelPadding(context),
              child: child,
            ),
          ],
        ),
      );
    }
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF7FAFB), Color(0xFFF0F4F6)],
        ),
        border: Border(top: BorderSide(color: AppTokens.line)),
      ),
      child: Stack(
        children: [
          // 顶部左侧渐隐品牌线（.shot-panel::before）
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 1,
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: 0.42,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppTokens.brandCyan,
                      AppTokens.brandCyan.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// 设计稿 .progress-track：6px 轨道 + 115° 青/浅青斜纹流动填充。
/// 斜纹每 20px 交替（brandCyan / brandSteel），1.1s 线性循环；减弱动效时静止。
/// value 为 null 时单向从 0 推进到满，短暂停留后归零重来（不会倒退）。
class AppProgressBar extends StatefulWidget {
  const AppProgressBar({super.key, this.value, this.height = 6});

  /// 进度 0.0–1.0；null 表示不确定进度，由组件自动推进。
  final double? value;
  final double height;

  @override
  State<AppProgressBar> createState() => _AppProgressBarState();
}

class _AppProgressBarState extends State<AppProgressBar>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _phase = ValueNotifier(0);
  final ValueNotifier<double> _progress = ValueNotifier(0);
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
        // 一个条纹周期（20px）内平移，保证无缝循环。
        _phase.value = (elapsed.inMicroseconds / 1100000) % 1;
        if (widget.value == null) {
          // 单程 1.4s 从 0 长到满，到顶后保持 0.25s 再归零重来（只前进不倒退）。
          const cycle = 1650000;
          const grow = 1400000;
          final e = elapsed.inMicroseconds % cycle;
          _progress.value = e >= grow ? 1 : _smooth(e / grow);
        }
      })..start();
    } else if (widget.value == null) {
      _progress.value = 1;
    }
  }

  static double _smooth(double t) => t * t * (3 - 2 * t);

  @override
  void dispose() {
    _ticker?.dispose();
    _phase.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: _phase,
      builder: (context, phase, _) => ValueListenableBuilder<double>(
        valueListenable: _progress,
        builder: (context, progress, _) => CustomPaint(
          painter: _ProgressBarPainter(
            value: (widget.value ?? progress).clamp(0.0, 1.0),
            phase: phase,
          ),
          size: Size(double.infinity, widget.height),
        ),
      ),
    );
  }
}

class _ProgressBarPainter extends CustomPainter {
  const _ProgressBarPainter({required this.value, required this.phase});

  final double value;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    final track = RRect.fromRectAndRadius(Offset.zero & size, radius);
    canvas.drawRRect(track, Paint()..color = AppTokens.surface3);
    canvas.drawRRect(
      track,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x1A1E3C48),
    );
    if (value <= 0) return;

    final fillWidth = size.width * value;
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, fillWidth, size.height),
        radius,
      ),
    );
    // CSS 115deg 渐变方向 (sin115°, -cos115°)≈(0.906,0.423)，
    // 旋转 25° 使条纹轴对齐画布 x 轴，画竖直交替色带。
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(25 * math.pi / 180);
    final span = size.width + size.height + 80;
    final shift = phase * 20;
    final cyan = Paint()..color = AppTokens.brandCyan;
    final steel = Paint()..color = AppTokens.brandSteel;
    for (var x = -span / 2 - 20 + shift; x < span / 2 + 20; x += 20) {
      canvas.drawRect(Rect.fromLTWH(x, -span / 2, 10, span), cyan);
      canvas.drawRect(Rect.fromLTWH(x + 10, -span / 2, 10, span), steel);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ProgressBarPainter old) =>
      old.value != value || old.phase != phase;
}

/// 统一处理中态：流动斜纹进度 + 阶段文案，不使用无限旋转指示器。
class AppBusyState extends StatelessWidget {
  const AppBusyState({super.key, required this.label, this.value});

  final String label;
  final double? value;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 240, child: AppProgressBar(value: value)),
          const SizedBox(height: AppTokens.spaceLg),
          Text(label),
        ],
      ),
    );
  }
}

/// 空态点按拦截：功能页未选图时，点按面板里的按钮 / 配置控件统一提示，
/// 而不是禁用后毫无响应。屏幕中间偏上的轻提示（bot_toast 纯 Dart Overlay 实现）。
void showPickImageToast(BuildContext context) {
  BotToast.showText(
    text: '请先选择一张图片',
    align: const Alignment(0, -0.15),
    duration: const Duration(milliseconds: 1500),
  );
}

/// 空态拦截包装：子树整体忽略指针（禁用控件内的 PressScale 等手势识别器
/// 不再抢占点击），点按该区域统一触发「请先选择一张图片」toast。
class PickBlockTap extends StatelessWidget {
  const PickBlockTap({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showPickImageToast(context),
      child: IgnorePointer(child: child),
    );
  }
}

/// 渐变淡底图标容器：功能入口 / 列表行左侧通用图标。
class AppIconBadge extends StatelessWidget {
  const AppIconBadge(
    this.icon, {
    super.key,
    this.lineIcon,
    this.size = 42,
    this.color = AppTokens.brandCyan,
  });

  final IconData icon;
  final LineIcon? lineIcon;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTokens.tintCyan, AppTokens.tintAmber],
        ),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.brandCyan.withValues(alpha: 0.24)),
      ),
      child: lineIcon != null
          ? Center(
              child: LineDraw(lineIcon!, size: size * 0.5, color: color),
            )
          : Icon(icon, size: size * 0.5, color: color),
    );
  }
}

/// 统一列表行：图标 + 标题/副标题 + 尾部。
class AppListTile extends StatelessWidget {
  const AppListTile({
    super.key,
    this.icon = Icons.image_outlined,
    this.lineIcon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
    this.divider = false,
    this.iconColor,
    this.verticalPadding = 13,
  });

  final IconData icon;
  final LineIcon? lineIcon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool divider;
  final Color? iconColor;

  /// 行内上下间距（设计稿 .list-row 默认 13px，阔直板关于页压缩为 10px）。
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      children: [
        AppIconBadge(
          icon,
          lineIcon: lineIcon,
          size: 38,
          color: iconColor ?? AppTokens.brandCyan,
        ),
        const SizedBox(width: AppTokens.spaceMd + 1),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight(620),
                  color: AppTokens.ink1,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(height: AppTokens.spaceXs - 1),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTokens.ink3,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppTokens.spaceSm),
          trailing!,
        ],
      ],
    );
    return Column(
      children: [
        // 设计稿 .list-row 的行内边距为 13px
        if (onTap != null)
          PressScale(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppTokens.radiusXs),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: verticalPadding),
                child: row,
              ),
            ),
          )
        else
          Padding(
            padding: EdgeInsets.symmetric(vertical: verticalPadding),
            child: row,
          ),
        if (divider)
          const Divider(height: 1, color: AppTokens.line, thickness: 1),
      ],
    );
  }
}

/// 统一图片卡片：56×56 缩略图 + 名称/元信息 + 尾部操作。
///
/// 首页导入卡、批量已选列表、格式转换顶部图片信息统一走这里，避免各页
/// 自己拼 ListTile 导致缩略图尺寸、圆角、字重不一致。
class AppImageTile extends StatelessWidget {
  const AppImageTile({
    super.key,
    required this.title,
    required this.subtitle,
    this.previewPng,
    this.onRemove,
    this.trailing,
    this.removeTooltip = '移除图片',
    this.divider = false,
    this.fit = BoxFit.cover,
    this.contentPadding = EdgeInsets.zero,
  });

  final Uint8List? previewPng;
  final String title;
  final String subtitle;
  final VoidCallback? onRemove;
  final Widget? trailing;
  final String removeTooltip;
  final bool divider;

  /// 缩略图适配方式：cover 铺满裁边（列表缩略图默认）；
  /// 编辑后的输出图用 contain，保留透明留白等编辑痕迹
  final BoxFit fit;

  final EdgeInsetsGeometry contentPadding;

  @override
  Widget build(BuildContext context) {
    final thumb = ClipRRect(
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: AppTokens.surface2,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: Border.all(color: const Color(0x3D2B8794)),
        ),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        child: previewPng == null
            ? const LineDraw(LineIcon.image, size: 24, color: AppTokens.ink4)
            : Image.memory(
                previewPng!,
                fit: fit,
                width: 56,
                height: 56,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
              ),
      ),
    );

    final action = onRemove != null
        ? IconButton(
            tooltip: removeTooltip,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 38, height: 38),
            icon: const LineDraw(
              LineIcon.close,
              size: 19,
              color: AppTokens.ink3,
            ),
            onPressed: onRemove,
          )
        : trailing;

    final row = Padding(
      padding: contentPadding,
      child: Row(
        children: [
          thumb,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight(620),
                    color: AppTokens.ink1,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTokens.ink3,
                    height: 1.45,
                    fontFamily: AppTokens.monoFontFamily,
                    fontFamilyFallback: AppTokens.monoFontFallback,
                  ),
                ),
              ],
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: AppTokens.spaceSm),
            action,
          ],
        ],
      ),
    );
    if (!divider) return row;
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTokens.line)),
      ),
      child: row,
    );
  }
}

/// 统一文本输入：点击输入框外部自动失焦，并提供统一失焦回调。
///
/// 尺寸页/裁剪页需要「失焦即提交并钳制」，批量配置需要「失焦即收起键盘」，
/// 都由 [onUnfocused] 承接，页面不再各自重复写 Focus + onTapOutside。
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.inputAction,
    this.onChanged,
    this.onSubmitted,
    this.onUnfocused,
    this.autofocus = false,
    this.enabled = true,
    this.dense = true,
    this.maxLines = 1,
    this.maxLength,
    this.prefixIcon,
    this.suffixIcon,
    this.labelOutside = false,
  }) : assert(
         controller == null || initialValue == null,
         'controller 与 initialValue 不能同时提供',
       );

  final String label;
  final TextEditingController? controller;
  final String? initialValue;
  final FocusNode? focusNode;
  final String? hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? inputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onUnfocused;
  final bool autofocus;
  final bool enabled;
  final bool dense;
  final int maxLines;
  final int? maxLength;
  final Widget? prefixIcon;
  final Widget? suffixIcon;

  /// 标签置于输入框上方（设计稿 .field label），false 时沿用 labelText 浮动标签。
  final bool labelOutside;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  FocusNode? _ownedFocus;
  FocusNode? _listeningFocus;
  TextEditingController? _ownedController;
  bool _hadFocus = false;

  FocusNode get _focus => widget.focusNode ?? (_ownedFocus ??= FocusNode());

  TextEditingController? get _controller {
    if (widget.controller != null) return widget.controller;
    if (widget.initialValue == null) return null;
    return _ownedController ??= TextEditingController(
      text: widget.initialValue,
    );
  }

  @override
  void initState() {
    super.initState();
    _listeningFocus = _focus;
    _listeningFocus!.addListener(_handleFocusChanged);
  }

  @override
  void didUpdateWidget(covariant AppTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      _listeningFocus?.removeListener(_handleFocusChanged);
      _listeningFocus = _focus;
      _listeningFocus!.addListener(_handleFocusChanged);
    }
  }

  void _handleFocusChanged() {
    if (_focus.hasFocus) {
      _hadFocus = true;
      return;
    }
    if (_hadFocus) {
      _hadFocus = false;
      widget.onUnfocused?.call();
    }
  }

  @override
  void dispose() {
    _listeningFocus?.removeListener(_handleFocusChanged);
    _ownedFocus?.dispose();
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: _controller,
      focusNode: _focus,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      keyboardType: widget.keyboardType,
      inputFormatters: widget.inputFormatters,
      textInputAction: widget.inputAction,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      maxLines: widget.maxLines,
      maxLength: widget.maxLength,
      style: const TextStyle(
        fontSize: 13.5,
        color: AppTokens.ink1,
        fontFamily: AppTokens.monoFontFamily,
        fontFamilyFallback: AppTokens.monoFontFallback,
      ),
      decoration: InputDecoration(
        labelText: widget.labelOutside ? null : widget.label,
        hintText: widget.hint,
        isDense: widget.dense,
        prefixIcon: widget.prefixIcon,
        suffixIcon: widget.suffixIcon,
      ),
      // 全项目统一：点面板空白、图片画布、AppBar 都会先收起键盘，
      // 页面再通过 onUnfocused 做提交/钳制，不再出现「焦点粘住」。
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    );
    if (!widget.labelOutside) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight(560),
            letterSpacing: 0.4,
            color: AppTokens.ink3,
          ),
        ),
        const SizedBox(height: AppTokens.spaceSm),
        field,
      ],
    );
  }
}

/// 统一选择字段：标签在输入框上方，选中值独占一行显示框。
///
/// 菜单用 PopupMenuButton + `PopupMenuPosition.under` 实现：
/// 菜单顶部对齐按钮底部，始终向下展开（DropdownButton 的菜单按
/// 「选中项对齐按钮」定位，无法做到这一点）。
class AppSelectField<T> extends StatelessWidget {
  const AppSelectField({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = items.where((item) => item.value == value).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppTokens.ink3,
            fontWeight: const FontWeight(620),
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: AppTokens.spaceSm),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppTokens.surface2,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm - 1),
            border: Border.all(color: AppTokens.lineStrong),
          ),
          child: PopupMenuButton<T>(
            position: PopupMenuPosition.under,
            enabled: enabled,
            initialValue: value,
            onSelected: onChanged,
            constraints: const BoxConstraints(minWidth: 220),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            color: Colors.white,
            itemBuilder: (context) => [
              for (final item in items)
                PopupMenuItem<T>(
                  value: item.value,
                  height: 40,
                  child: Row(
                    children: [
                      Expanded(child: item.child),
                      if (item.value == value)
                        const Icon(
                          Icons.check,
                          size: 16,
                          color: AppTokens.brandPrimary,
                        ),
                    ],
                  ),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.spaceMd + 1,
                vertical: AppTokens.spaceSm + 2,
              ),
              child: Row(
                children: [
                  Expanded(child: current?.child ?? const SizedBox.shrink()),
                  const Icon(
                    Icons.expand_more,
                    size: 18,
                    color: AppTokens.ink3,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 统一 chip：选中态渐变淡底 + 青色描边。
class AppChoiceChip extends StatelessWidget {
  const AppChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
    this.dense = false,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final LineIcon? icon;

  /// 紧凑模式：更小的内边距与字号，多枚 chip 挤一行时用（批量页输出格式）
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final chipTheme = Theme.of(context).chipTheme;
    final enabled = onSelected != null;
    final textColor = !enabled
        ? AppTokens.ink4
        : selected
        ? Colors.white
        : AppTokens.ink2;
    return PressScale(
      scale: 0.95,
      child: Opacity(
        opacity: enabled ? 1 : 0.34,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: selected
                ? AppTokens.brandGradient
                : const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Color(0xFFF2F6F8)],
                  ),
            borderRadius: BorderRadius.circular(AppTokens.radiusPill),
            border: selected ? null : Border.all(color: AppTokens.lineStrong),
            boxShadow: selected ? AppTokens.glowCyan : null,
          ),
          // ChoiceChip 内部 Material 默认取 Theme.canvasColor 作为底色，
          // 这里置透明，让外层渐变（选中品牌渐变 / 未选银白）透出来。
          child: Theme(
            data: Theme.of(context).copyWith(canvasColor: Colors.transparent),
            child: ChipTheme(
              data: chipTheme.copyWith(
                selectedColor: AppTokens.brandPrimary,
                backgroundColor: Colors.transparent,
                side: BorderSide.none,
                labelStyle: TextStyle(
                  fontSize: dense ? 12 : 12.5,
                  color: textColor,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: dense ? 11 : 13,
                  vertical: dense ? 7 : 8,
                ),
              ),
              child: ChoiceChip(
                label: Text(label),
                selected: selected,
                onSelected: onSelected,
                avatar: icon == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(right: 5),
                        child: LineDraw(icon!, size: 15, color: textColor),
                      ),
                showCheckmark: false,
                labelPadding: EdgeInsets.zero,
                backgroundColor: Colors.transparent,
                selectedColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 单选 chip 组（输出格式、比例等）：Wrap 平铺换行，间距统一。
class AppChipGroup<T> extends StatelessWidget {
  const AppChipGroup({
    super.key,
    required this.values,
    required this.labelOf,
    required this.selected,
    required this.onSelected,
    this.dense = false,
  });

  final List<T> values;
  final String Function(T) labelOf;
  final T selected;
  final ValueChanged<T> onSelected;

  /// 紧凑模式，透传给 AppChoiceChip
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppTokens.spaceSm,
      runSpacing: AppTokens.spaceSm,
      children: [
        for (final value in values)
          AppChoiceChip(
            label: labelOf(value),
            selected: value == selected,
            onSelected: (_) => onSelected(value),
            dense: dense,
          ),
      ],
    );
  }
}

/// 「标签 + 当前值 + 滑条」参数控件（质量、压缩级别等），全项目统一样式。
class AppSliderField extends StatelessWidget {
  const AppSliderField({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    this.onChanged,
    this.onChangeEnd,
    this.valueText,
    this.hint,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double>? onChanged;

  /// 拖动结束回调：耗时的联动计算（如体积预估）挂这里，拖动中不触发
  final ValueChanged<double>? onChangeEnd;

  /// 值显示文本，缺省按整数显示
  final String? valueText;

  /// 标题后的小字说明
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final text = valueText ?? '${value.round()}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight(640),
                color: AppTokens.ink1,
              ),
            ),
            if (hint != null) ...[
              const SizedBox(width: 4),
              Text(
                hint!,
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.2,
                  color: AppTokens.ink3,
                ),
              ),
            ],
          ],
        ),
        // 值贴进度条末端；固定宽度避免位数变化（100↔99）时轨道宽度抖动
        Row(
          children: [
            Expanded(
              child: SliderTheme(
                data: _appSliderTheme(context),
                child: Slider(
                  value: value,
                  min: min,
                  max: max,
                  divisions: divisions,
                  label: text,
                  onChanged: onChanged,
                  onChangeEnd: onChangeEnd,
                ),
              ),
            ),
            SizedBox(
              width: 32,
              child: Text(
                text,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: AppTokens.brandDeep,
                  fontWeight: FontWeight(650),
                  fontSize: 13,
                  fontFamily: AppTokens.monoFontFamily,
                  fontFamilyFallback: AppTokens.monoFontFallback,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 紧凑横向滑条（标注属性条等「标签 + 滑条 + 值」行）。
///
/// 与 [AppSliderField] 共用主题色和全宽轨道，只省去上方标签与右侧数值，
/// 避免各页直接写裸 Slider 导致轨道内缩、样式漂移。
class AppInlineSlider extends StatelessWidget {
  const AppInlineSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
    this.label,
    this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
  });

  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String? label;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    return SliderTheme(
      data: _appSliderTheme(context),
      child: Slider(
        value: value,
        min: min,
        max: max,
        divisions: divisions,
        label: label,
        onChanged: onChanged,
        onChangeStart: onChangeStart,
        onChangeEnd: onChangeEnd,
      ),
    );
  }
}

/// 轨道全宽形状：去掉 Material 默认轨道的左右内缩，
/// 使轨道两端与文本边缘对齐（AppSliderField / AppInlineSlider 共用）。
class _FullWidthTrackShape extends RoundedRectSliderTrackShape {
  const _FullWidthTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 4.0;
    return Rect.fromLTWH(
      offset.dx,
      offset.dy + (parentBox.size.height - trackHeight) / 2,
      parentBox.size.width,
      trackHeight,
    );
  }
}

/// 带细描边的全宽轨道（设计稿 .slider 的 inset 1px 边框）。
/// 浅色网格底上勾出轨道轮廓，避免 inactive 轨道色与背景糊在一起。
class _OutlinedFullWidthTrackShape extends _FullWidthTrackShape {
  const _OutlinedFullWidthTrackShape();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
    required TextDirection textDirection,
  }) {
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
      textDirection: textDirection,
    );
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    ).deflate(0.5);
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
      Paint()
        ..color = const Color(0x1F1E3C48)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }
}

/// 青色外环 thumb（设计稿 .slider::after 的 2px 青环 + 白色圆点）。
class _RingThumbShape extends RoundSliderThumbShape {
  const _RingThumbShape()
    : super(enabledThumbRadius: 8.5, elevation: 0, pressedElevation: 0);

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(21, 21);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    context.canvas.drawCircle(
      center,
      10.5,
      Paint()..color = const Color(0x732B8794),
    );
    super.paint(
      context,
      center,
      activationAnimation: activationAnimation,
      enableAnimation: enableAnimation,
      isDiscrete: isDiscrete,
      labelPainter: labelPainter,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      textDirection: textDirection,
      value: value,
      textScaleFactor: textScaleFactor,
      sizeWithOverflow: sizeWithOverflow,
    );
  }
}

/// 全局滑条主题：全宽轨道 + 1px 描边 + 青环 thumb（设计稿 .slider）。
/// AppSliderField / AppInlineSlider 共用，保证批量/导出/标注等所有页滑条外观一致。
SliderThemeData _appSliderTheme(BuildContext context) =>
    Theme.of(context).sliderTheme.copyWith(
      trackShape: const _OutlinedFullWidthTrackShape(),
      thumbShape: const _RingThumbShape(),
    );

/// 统一分段选择器（设计稿 .seg / .shot-panel .seg）。
///
/// 滑块式交互：选中态紫色圆角滑块在段间平滑滑动，而非点击直接变色。
///
/// [bordered] 为工具面板内的白底描边变体；[onChanged] 为 null 时整体只读，
/// 但选中项仍按设计稿显示激活样式（空态面板如此）。
class AppSegmented<T> extends StatelessWidget {
  const AppSegmented({
    super.key,
    required this.segments,
    required this.selected,
    this.onChanged,
    this.bordered = false,
    this.dense = false,
  });

  final List<({T value, String label})> segments;
  final T selected;
  final ValueChanged<T>? onChanged;
  final bool bordered;

  /// 面板内紧凑样式（鸿蒙稿 .panel-scroll / .stack-panel .seg button）：
  /// 上下 8px、字号 12.5px。
  final bool dense;

  @override
  Widget build(BuildContext context) {
    // selected 不在 segments 里时（理论不会发生）回落到第一段
    final activeIndex = math.max(
      0,
      segments.indexWhere((segment) => segment.value == selected),
    );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppTokens.surface3,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(
          color: bordered ? AppTokens.lineStrong : AppTokens.line,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 滑块宽度 = 内区宽 / 段数；随选中索引平滑滑动
          final thumbWidth = (constraints.maxWidth - 6) / segments.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: AppTokens.durationBase,
                curve: AppTokens.ease,
                left: activeIndex * thumbWidth,
                top: 0,
                bottom: 0,
                width: thumbWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Colors.white, Color(0xFFF4F8F9)],
                    ),
                    borderRadius: BorderRadius.circular(AppTokens.radiusXs),
                    border: Border.all(color: const Color(0x472B8794)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x241E3C48),
                        blurRadius: 3,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (final segment in segments)
                    Expanded(
                      child: _SegmentButton(
                        label: segment.label,
                        active: segment.value == selected,
                        bordered: bordered,
                        dense: dense,
                        onTap: onChanged == null
                            ? null
                            : () => onChanged!(segment.value),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.active,
    required this.bordered,
    required this.dense,
    this.onTap,
  });

  final String label;
  final bool active;
  final bool bordered;
  final bool dense;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // 背景滑块由 AppSegmented 的 Stack 统一绘制，这里只负责点击与文字
    return InkWell(
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(vertical: dense ? 8 : 9, horizontal: 4),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: dense ? 12.5 : (bordered ? 13 : 12.5),
            fontWeight: active ? const FontWeight(660) : const FontWeight(520),
            color: active ? AppTokens.brandDeep : AppTokens.ink3,
          ),
        ),
      ),
    );
  }
}

/// 开关（设计稿 .switch）：46×27 胶囊 + 21px 白色圆钮，开启态品牌渐变。
class AppSwitch extends StatelessWidget {
  const AppSwitch({super.key, required this.value, this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return GestureDetector(
      onTap: enabled ? () => onChanged!(!value) : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Container(
          width: 46,
          height: 27,
          decoration: BoxDecoration(
            color: value ? null : const Color(0xFFC7D2D8),
            gradient: value ? AppTokens.brandGradient : null,
            borderRadius: BorderRadius.circular(AppTokens.radiusPill),
            border: Border.all(color: AppTokens.lineStrong),
            boxShadow: value ? AppTokens.glowCyan : null,
          ),
          child: Stack(
            children: [
              if (value)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x33FFFFFF), Color(0x00FFFFFF)],
                        stops: [0, 0.55],
                      ),
                    ),
                  ),
                ),
              AnimatedAlign(
                duration: AppTokens.durationBase,
                curve: AppTokens.ease,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Container(
                    width: 21,
                    height: 21,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: value
                          ? null
                          : const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.white, Color(0xFFDCE5E9)],
                            ),
                      color: value ? Colors.white : null,
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x4D1E3C48),
                          blurRadius: 3,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 开关列表行（设计稿 .list-row：标题 + 说明 + 右侧开关）。
class AppSwitchRow extends StatelessWidget {
  const AppSwitchRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    this.onChanged,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight(620),
                  color: AppTokens.ink1,
                  letterSpacing: -0.1,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTokens.ink3,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: AppTokens.spaceMd),
        AppSwitch(value: value, onChanged: onChanged),
      ],
    );
  }
}

/// 统一选图空态（设计稿 .pick-empty）：虚线框 + 渐变加号 + 引导文案。
///
/// 桌面端悬停时边框转品牌青并叠加淡渐变；[width]/[height] 由调用方
/// 按页面布局给定（画布内固定尺寸、卡片内自适应），不传则撑满父级。
class AppPickEmpty extends StatefulWidget {
  const AppPickEmpty({
    super.key,
    required this.message,
    this.onTap,
    this.width,
    this.height,
    this.bordered = true,
  });

  final String message;
  final VoidCallback? onTap;
  final double? width;
  final double? height;

  /// 虚线描边；卡片内嵌时按设计稿去边框（export.html 状态 A border:0）。
  final bool bordered;

  @override
  State<AppPickEmpty> createState() => _AppPickEmptyState();
}

class _AppPickEmptyState extends State<AppPickEmpty>
    with SingleTickerProviderStateMixin {
  bool _hover = false;

  /// 加号浮动（设计稿 .pick-empty .plus 的 floaty 3.6s：上下 4px）。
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
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: PressScale(
        scale: 0.99,
        // onTap 的 GestureDetector 必须在 PressScale 内层：
        // 手势竞技场中最深识别器胜出，放外层会被 PressScale 的按压缩放识别器吞掉
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: widget.width,
            height: widget.height,
            alignment: Alignment.center,
            // 无底色：只有虚线框本身（选图区放大后白色背景块会喧宾夺主），
            // 悬停反馈为虚线边框变品牌青
            child: widget.bordered
                ? CustomPaint(
                    // 虚线交给 painter：Flutter 没有原生 dashed border；
                    // CustomPaint 默认缩到内容尺寸，Center 撑满可用空间
                    // 让虚线铺满整个框，内容保持居中
                    painter: _DashedRectPainter(
                      color: _hover
                          ? AppTokens.brandCyan
                          : AppTokens.lineStrong,
                    ),
                    child: Center(child: _content),
                  )
                : _content,
          ),
        ),
      ),
    );
  }

  /// 加号 + 引导文案（设计稿 .pick-empty 主体）。
  Widget get _content => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _FloatingPlus(seconds: _seconds, animated: _animated),
      const SizedBox(height: 9),
      Flexible(
        child: Text(
          widget.message,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            height: 1.3,
            fontWeight: FontWeight(640),
            color: AppTokens.ink2,
          ),
        ),
      ),
    ],
  );
}

/// 选图加号：floaty 3.6s 上下浮动（设计稿 .pick-empty .plus）。
class _FloatingPlus extends StatelessWidget {
  const _FloatingPlus({required this.seconds, required this.animated});

  final ValueNotifier<double> seconds;
  final bool animated;

  static const _plus = DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF4F8F9), Color(0xFFE5EEF0)],
      ),
      borderRadius: BorderRadius.all(Radius.circular(14)),
      border: Border.fromBorderSide(BorderSide(color: Color(0x422B8794))),
      boxShadow: [
        BoxShadow(color: Color(0x242B8794), spreadRadius: 3),
        BoxShadow(color: Color(0xEBFFFFFF), offset: Offset(0, 1)),
      ],
    ),
    child: SizedBox(
      width: 58,
      height: 58,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.all(5),
              child: CustomPaint(
                painter: _DashedRectPainter(
                  color: Color(0x382B8794),
                  radius: 9,
                ),
              ),
            ),
          ),
          LineDraw(LineIcon.plus, size: 30, color: AppTokens.brandCyan),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!animated) return _plus;
    return ValueListenableBuilder<double>(
      valueListenable: seconds,
      builder: (context, t, _) {
        // floaty keyframes：0%/100% → 0，50% → -4px，ease-in-out 用余弦近似。
        final dy = -2 * (1 - math.cos((t / 3.6) * math.pi * 2));
        return Transform.translate(offset: Offset(0, dy), child: _plus);
      },
    );
  }
}

/// 虚线描边矩形（设计稿 .pick-empty 的 1.5px dashed 边框，圆角 18）。
class _DashedRectPainter extends CustomPainter {
  const _DashedRectPainter({
    required this.color,
    this.radius = AppTokens.radiusMd,
  });

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    // 沿路径按 dash 5 / gap 4 切段绘制
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final end = math.min(dist + 5, metric.length);
        canvas.drawPath(metric.extractPath(dist, end), paint);
        dist = end + 4;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRectPainter old) =>
      old.color != color || old.radius != radius;
}

/// 统一描边按钮（设计稿 .btn-outline）：白底 + 品牌紫文字。
class AppOutlineButton extends StatelessWidget {
  const AppOutlineButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.expanded = true,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppTokens.spaceLg,
      vertical: 14,
    ),
  });

  final VoidCallback? onPressed;
  final Widget child;
  final bool expanded;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return PressScale(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: enabled
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Color(0xFFF1F5F7)],
                )
              : null,
          color: enabled ? null : AppTokens.surface2,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          border: Border.all(
            color: enabled ? AppTokens.lineStrong : AppTokens.line,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: expanded ? double.infinity : null,
              child: DefaultTextStyle(
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: const FontWeight(650),
                  letterSpacing: 0.5,
                  color: enabled ? AppTokens.brandDeep : AppTokens.ink3,
                ),
                child: Padding(padding: padding!, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 编辑页页脚容器（设计稿 .panel-footer / .stack-footer）。
///
/// 宽屏分栏时固定在右侧面板底部（渐变底 + 顶部分隔线）；单栏堆叠时贴在
/// 页面底部（pageBg + 网格线顶边）。[stackedBorder] 为 false 时用于导出页
/// 单栏贴底按钮（不画顶部分隔线，底部安全区 + 16）。
class AppPanelFooter extends StatelessWidget {
  const AppPanelFooter({
    super.key,
    required this.child,
    this.stackedBorder = true,
  });

  final Widget child;
  final bool stackedBorder;

  @override
  Widget build(BuildContext context) {
    final split = isWideEditorLayout(context);
    final BoxDecoration? decoration;
    final EdgeInsets padding;
    if (split) {
      decoration = const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFAFCFD), Color(0xFFEFF3F6)],
        ),
        border: Border(top: BorderSide(color: Color(0x1F2B6474))),
      );
      padding = editorPanelFooterPadding(context);
    } else if (stackedBorder) {
      decoration = const BoxDecoration(
        color: AppTokens.pageBg,
        border: Border(top: BorderSide(color: Color(0x1A2B6474))),
      );
      padding = editorStackFooterPadding;
    } else {
      decoration = null;
      padding = const EdgeInsets.fromLTRB(16, 0, 16, 16);
    }
    return Container(
      decoration: decoration,
      padding: padding,
      child: SafeArea(top: false, child: child),
    );
  }
}

/// 功能页页脚（设计稿 .panel-footer / .stack-footer）：pageBg 底 + 按钮行。
///
/// 编辑态为「重选（32% 描边）+ 导出（渐变）」；空态 [onReselect] 传 null、
/// [onExport] 传 null 显示禁用导出（设计稿状态 A）。
class AppFooterBar extends StatelessWidget {
  const AppFooterBar({super.key, this.onReselect, this.onExport});

  final VoidCallback? onReselect;
  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) {
    final reselect = onReselect;
    return AppPanelFooter(
      child: reselect == null
          ? GradientButton(onPressed: onExport, child: const Text('导出'))
          : Row(
              children: [
                // 重选占 32%（设计稿 .btn-reselect flex 0 0 32%）
                Expanded(
                  flex: 32,
                  child: AppOutlineButton(
                    onPressed: reselect,
                    child: const Text('重选'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 68,
                  child: GradientButton(
                    onPressed: onExport,
                    child: const Text('导出'),
                  ),
                ),
              ],
            ),
    );
  }
}

/// 统一确认弹窗（设计稿 .confirm-dialog）：居中标题/说明 + 取消/确认，无图标。
///
/// 返回是否点击了确认（点击遮罩或取消均返回 false）。
Future<bool> showAppConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = '取消',
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    barrierColor: const Color(0x6B193039),
    builder: (context) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 26),
      child: ConstrainedBox(
        // 设计稿 .confirm-dialog：PC 最大 360，其余 320
        constraints: BoxConstraints(
          maxWidth: appFormOf(context) == AppForm.pc ? 360 : 320,
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFDFEFE), Color(0xFFF0F5F7)],
            ),
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: const Color(0x572B8794)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x471E3C48),
                blurRadius: 50,
                offset: Offset(0, 18),
              ),
              BoxShadow(color: Color(0x242B8794), spreadRadius: 3),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  color: AppTokens.ink1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.6,
                  color: AppTokens.ink3,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: AppOutlineButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(cancelLabel),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: GradientButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(confirmLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return confirmed ?? false;
}
