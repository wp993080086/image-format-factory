import 'package:flutter/material.dart';

/// 按窗口宽度划分的响应式断点（不按机型或设备名判断）。
enum AppBreakpoint { compact, medium, expanded }

AppBreakpoint appBreakpointOf(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width < 600) return AppBreakpoint.compact;
  if (width < 960) return AppBreakpoint.medium;
  return AppBreakpoint.expanded;
}

/// 内容列最大宽度：窄屏/中屏保持全宽，超宽屏适度限宽避免过长单行。
double appContentMaxWidth(AppBreakpoint breakpoint) => switch (breakpoint) {
  AppBreakpoint.expanded => 1040,
  _ => double.infinity,
};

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
