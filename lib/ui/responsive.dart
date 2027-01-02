import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// 按窗口宽度划分的响应式断点（不按机型或设备名判断）。
///
/// 覆盖直屏、阔屏、二折展开、三折叠单/双/三屏、平板与 PC/2in1。
enum AppBreakpoint { compact, medium, unfolded, wide }

/// 设计稿中的形态档位（窗口宽度驱动）：
/// - [phone]：窄窗 / 单屏 / 阔直板（< 740vp，含三折叠双屏 712vp 的单栏回落）；
/// - [dual]：双折叠展开 747vp 一档（740–960vp，左右 5:5）；
/// - [tri]：三折叠三屏 1108vp 一档（960–1400vp，S1+S2 / S3 1/3）；
/// - [pc]：PC/2in1 1642vp 一档（≥ 1400vp，画布 + 420 面板）。
enum AppForm { phone, dual, tri, pc }

AppBreakpoint appBreakpointOf(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width < 600) return AppBreakpoint.compact;
  if (width < 960) return AppBreakpoint.medium;
  if (width < 1400) return AppBreakpoint.unfolded;
  return AppBreakpoint.wide;
}

AppForm appFormOf(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width < 740) return AppForm.phone;
  if (width < 960) return AppForm.dual;
  if (width < 1400) return AppForm.tri;
  return AppForm.pc;
}

/// 内容列最大宽度：窄屏/中屏保持全宽，宽屏适度限宽避免过长单行。
double appContentMaxWidth(AppBreakpoint breakpoint) => switch (breakpoint) {
  AppBreakpoint.unfolded => 1040,
  AppBreakpoint.wide => 1280,
  _ => double.infinity,
};

/// 首页内容区最大宽度（含左右内边距）：双折叠 747、三折叠 1108、PC 1364，手机不限。
double homeContentMaxWidth(BuildContext context) =>
    switch (appFormOf(context)) {
      AppForm.phone => double.infinity,
      AppForm.dual => 747,
      AppForm.tri => 1108,
      AppForm.pc => 1364,
    };

/// 关于页内容最大宽度：手机 600，其余形态统一 1080。
double aboutContentMaxWidth(BuildContext context) =>
    appFormOf(context) == AppForm.phone ? 600 : 1080;

/// 诊断日志内容最大宽度：手机 720 / 双折叠 1080 / 三折叠 1040 / PC 1100。
double logsContentMaxWidth(BuildContext context) =>
    switch (appFormOf(context)) {
      AppForm.phone => 720,
      AppForm.dual => 1080,
      AppForm.tri => 1040,
      AppForm.pc => 1100,
    };

/// 首页横幅下方内容区外边距（对应设计稿 .home-inner，横幅通栏贴顶贴边）。
EdgeInsets homePaddingOf(BuildContext context) => switch (appFormOf(context)) {
  AppForm.phone => const EdgeInsets.fromLTRB(16, 0, 16, 16),
  AppForm.dual => const EdgeInsets.fromLTRB(24, 0, 24, 22),
  AppForm.tri => const EdgeInsets.fromLTRB(34, 0, 34, 18),
  AppForm.pc => const EdgeInsets.fromLTRB(42, 0, 42, 26),
};

/// 关于页外边距（对应设计稿 .about-wrap）。
EdgeInsets aboutPaddingOf(BuildContext context) => switch (appFormOf(context)) {
  AppForm.phone => const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
  AppForm.dual => const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
  AppForm.tri => const EdgeInsets.symmetric(vertical: 20, horizontal: 30),
  AppForm.pc => const EdgeInsets.symmetric(vertical: 26, horizontal: 40),
};

/// 诊断日志外边距（对应设计稿 .logs-wrap）。
EdgeInsets logsPaddingOf(BuildContext context) => switch (appFormOf(context)) {
  AppForm.phone ||
  AppForm.dual => const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
  AppForm.tri => const EdgeInsets.symmetric(vertical: 16, horizontal: 26),
  AppForm.pc => const EdgeInsets.symmetric(vertical: 20, horizontal: 34),
};

/// 首页横幅宽高比：横幅通栏贴边，按各形态屏宽绘制（440/747×120，1108/1642×170）。
double homeAnimationAspect(BuildContext context) =>
    switch (appFormOf(context)) {
      AppForm.phone => 440 / 120,
      AppForm.dual => 747 / 120,
      AppForm.tri => 1108 / 170,
      AppForm.pc => 1642 / 170,
    };

/// 编辑页在展开态是否采用左右分栏（画布在左、属性面板在右）。
///
/// 双折叠展开 747 起分栏；三折叠双屏 712 仍沿用手机单栏，PC 最小窗口 800 分栏。
bool isWideEditorLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 740;

/// 左右分栏时右侧属性面板宽度：双折叠 50%、三折叠 1/3 屏宽、PC 420。
double editorSidePanelWidth(double width) => switch (width) {
  >= 1400 => 420,
  >= 960 => width / 3,
  _ => width / 2,
};

/// 分栏面板滚动区内边距（设计稿 .panel-scroll）。
EdgeInsets editorPanelPadding(BuildContext context) =>
    appFormOf(context) == AppForm.pc
    ? const EdgeInsets.fromLTRB(24, 22, 24, 14)
    : const EdgeInsets.fromLTRB(16, 16, 16, 12);

/// 单栏堆叠面板内边距（设计稿 .stack-panel）。
const EdgeInsets editorStackPanelPadding = EdgeInsets.fromLTRB(16, 12, 16, 10);

/// 分栏页脚内边距（设计稿 .panel-footer：按钮底边与左侧画布虚线框底边对齐，
/// 距底 16vp；PC 左右 24）。
EdgeInsets editorPanelFooterPadding(BuildContext context) =>
    appFormOf(context) == AppForm.pc
    ? const EdgeInsets.fromLTRB(24, 8, 24, 16)
    : const EdgeInsets.fromLTRB(16, 8, 16, 16);

/// 单栏堆叠页脚内边距（设计稿 .stack-footer：按钮悬浮贴底 8vp）。
const EdgeInsets editorStackFooterPadding = EdgeInsets.fromLTRB(16, 8, 16, 8);

/// 应用栏高度：常规 50vp（鸿蒙稿 .dev-appbar），PC 52vp。
double appBarHeightOf(BuildContext context) =>
    appFormOf(context) == AppForm.pc ? 52 : 50;

/// 首页功能网格列数：手机 / 双折叠 2 列，三折叠 / PC 3 列。
int homeGridColumns(BuildContext context) => switch (appFormOf(context)) {
  AppForm.phone || AppForm.dual => 2,
  AppForm.tri || AppForm.pc => 3,
};

/// 尺寸页预览最大框（与设计稿 .image-frame 一致）：按目标宽高比在框内 contain。
Size resizePreviewMaxSize(BuildContext context) => switch (appFormOf(context)) {
  AppForm.phone => const Size(264, 352),
  AppForm.dual => const Size(322, 429),
  AppForm.tri => const Size(310, 413),
  AppForm.pc => const Size(540, 720),
};

/// 导出页左侧预览框（设计稿 .image-frame.preview）；单栏形态不单独展示预览。
Size? exportPreviewFrameSize(BuildContext context) =>
    switch (appFormOf(context)) {
      AppForm.phone => null,
      AppForm.dual => const Size(280, 373),
      AppForm.tri => const Size(310, 413),
      AppForm.pc => const Size(440, 587),
    };

/// 编辑页通用布局：窄屏上下堆叠，宽屏左右分栏（左画布、右面板与页脚）。
///
/// 形态切换（单屏展开 / 折叠 / PC 窗口拖过阈值）时做淡出→重排→淡入过渡，
/// 同一页面的 State 与 Riverpod 会话不重建；面板滚动位置由 PageStorage 保留。
class AppEditorLayout extends StatefulWidget {
  const AppEditorLayout({
    super.key,
    required this.canvas,
    required this.panel,
    required this.footer,
  });

  final Widget canvas;
  final Widget panel;
  final Widget footer;

  @override
  State<AppEditorLayout> createState() => _AppEditorLayoutState();
}

class _AppEditorLayoutState extends State<AppEditorLayout>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: AppTokens.durationFast,
    value: 1,
  );

  /// 当前已生效的布局（true=左右分栏）。
  bool? _split;

  /// 窗口宽度变化后希望切换到的目标布局。
  bool? _target;

  bool _switching = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final target = isWideEditorLayout(context);
    if (_split == null) {
      _split = target;
      _target = target;
      return;
    }
    if (target != _target) {
      _target = target;
      if (!_switching) _runSwitch();
    }
  }

  Future<void> _runSwitch() async {
    final target = _target;
    if (target == null || target == _split) return;
    _switching = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _split = target);
      _fade.value = 1;
      _switching = false;
      return;
    }
    await _fade.animateTo(
      0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeIn,
    );
    if (!mounted) return;
    if (_target == _split) {
      await _fade.animateTo(
        1,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
      );
      _switching = false;
      return;
    }
    setState(() => _split = _target);
    await _fade.animateTo(
      1,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
    );
    if (!mounted) return;
    _switching = false;
    if (_split != _target) _runSwitch();
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final split = _split ?? isWideEditorLayout(context);
    final width = MediaQuery.sizeOf(context).width;
    final Widget layout;
    if (split) {
      final panelWidth = editorSidePanelWidth(width);
      layout = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: widget.canvas),
          SizedBox(
            width: panelWidth,
            // 右侧整列为连续的面板底：渐变背景 + 左边框 + 竖向渐隐线贯穿
            // 滚动区与底部悬浮按钮，按钮直接浮在面板背景上（设计稿 .pane-panel）
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFF8FAFB), AppTokens.surface2],
                ),
                border: Border(left: BorderSide(color: AppTokens.line)),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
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
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: widget.panel),
                      widget.footer,
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    } else {
      layout = Column(
        children: [
          Expanded(child: widget.canvas),
          widget.panel,
          widget.footer,
        ],
      );
    }
    return AnimatedBuilder(
      animation: _fade,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_fade.value);
        return Opacity(
          opacity: _fade.value,
          child: Transform.scale(
            scale: 0.992 + 0.008 * t,
            alignment: Alignment.center,
            child: child,
          ),
        );
      },
      child: layout,
    );
  }
}

/// 居中限宽的内容容器；保留原有手机布局，宽屏下不铺满整窗。
class AppContent extends StatelessWidget {
  const AppContent({
    super.key,
    required this.child,
    this.maxWidth,
    this.padding,
  });

  final Widget child;
  final double? maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final bp = appBreakpointOf(context);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth ?? appContentMaxWidth(bp),
        ),
        child: padding == null
            ? child
            : Padding(padding: padding!, child: child),
      ),
    );
  }
}
