import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// 按窗口宽度划分的响应式断点（不按机型或设备名判断）。
///
/// 覆盖直屏、阔屏、二折展开、三折叠单/双/三屏、平板与 PC/2in1。
enum AppBreakpoint { compact, medium, unfolded, wide }

AppBreakpoint appBreakpointOf(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width < 600) return AppBreakpoint.compact;
  if (width < 960) return AppBreakpoint.medium;
  if (width < 1400) return AppBreakpoint.unfolded;
  return AppBreakpoint.wide;
}

/// 近方形窗口（二折展开常见形态）：宽高比落在 0.85–1.35。
bool isNearSquareWindow(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  if (size.height <= 0) return false;
  final ratio = size.width / size.height;
  return ratio >= 0.85 && ratio <= 1.35;
}

/// 内容列最大宽度：窄屏/中屏保持全宽，宽屏适度限宽避免过长单行。
double appContentMaxWidth(AppBreakpoint breakpoint) => switch (breakpoint) {
  AppBreakpoint.unfolded => 1040,
  AppBreakpoint.wide => 1280,
  _ => double.infinity,
};

/// 编辑页在展开态是否采用左右分栏（画布在左、属性面板在右）。
/// 阈值 760 覆盖二折展开（约 840–900vp）、三折叠多屏、平板与 PC 最小窗口。
bool isWideEditorLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 760;

/// 左右分栏时右侧属性面板宽度。
double editorSidePanelWidth(double width) => switch (width) {
  >= 1400 => 420,
  >= 960 => 380,
  _ => 340,
};

/// 首页功能网格列数：2 / 3 / 4 / 6。
int homeGridColumns(AppBreakpoint breakpoint) => switch (breakpoint) {
  AppBreakpoint.compact => 2,
  AppBreakpoint.medium => 3,
  AppBreakpoint.unfolded => 4,
  AppBreakpoint.wide => 6,
};

/// 首页顶部流水线横幅高度：横向铺满窗口，仅按断点小幅抬升，近方形屏不占半屏。
double homeAnimationHeight(BuildContext context) {
  final bp = appBreakpointOf(context);
  final base = switch (bp) {
    AppBreakpoint.compact => 120.0,
    AppBreakpoint.medium => 140.0,
    AppBreakpoint.unfolded => 160.0,
    AppBreakpoint.wide => 180.0,
  };
  return isNearSquareWindow(context) ? base * 0.85 : base;
}

/// 编辑页通用布局：窄屏上下堆叠，宽屏左右分栏（左画布、右面板与页脚）。
///
/// 折叠态切换时仅重排子树，编辑会话与控制器均保存在各页 State / Riverpod 中，不丢失。
class AppEditorLayout extends StatelessWidget {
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
  Widget build(BuildContext context) {
    if (isWideEditorLayout(context)) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: canvas),
          SizedBox(
            width: editorSidePanelWidth(MediaQuery.sizeOf(context).width),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  // 右侧面板：安全区 + 16px 四周内边距，与设计规范一致
                  child: SafeArea(
                    bottom: false,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppTokens.spaceLg),
                      child: panel,
                    ),
                  ),
                ),
                footer,
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        Expanded(child: canvas),
        panel,
        footer,
      ],
    );
  }
}

/// 居中限宽的内容容器；保留原有手机布局，宽屏下不铺满整窗。
class AppContent extends StatelessWidget {
  const AppContent({super.key, required this.child, this.maxWidth, this.padding});

  final Widget child;
  final double? maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final bp = appBreakpointOf(context);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth ?? appContentMaxWidth(bp)),
        child: padding == null ? child : Padding(padding: padding!, child: child),
      ),
    );
  }
}
