import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_format_factory/app/theme.dart';

/// 页面切换转场守卫（规范要求：丝滑但不卡顿、三端一致）。
///
/// 直接检查 buildTransitions 产出的 widget 树，不依赖真实动画时序，
/// 避免重内容页的 pumpAndSettle 超时干扰。
void main() {
  const platforms = [
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.windows,
    TargetPlatform.linux,
    TargetPlatform.macOS,
  ];

  test('Flutter-OH 的 ohos 平台同样使用整屏推入', () {
    final ohos = TargetPlatform.values.where((p) => p.name == 'ohos');
    if (ohos.isEmpty) return; // 官方 Flutter SDK 无 ohos 枚举
    final builders = AppTheme.light().pageTransitionsTheme.builders;
    final builder = builders[ohos.first];
    expect(builder, isNotNull, reason: 'ohos 缺少转场 builder');
    expect(
      builder.runtimeType,
      builders[TargetPlatform.android]!.runtimeType,
      reason: 'ohos 未使用与 Android 一致的整屏推入转场',
    );
  });

  test('所有目标平台统一使用整屏推入，不再用纯淡入', () {
    final builders = AppTheme.light().pageTransitionsTheme.builders;
    for (final platform in platforms) {
      expect(builders[platform], isNotNull, reason: '$platform 缺少转场 builder');
      expect(
        builders[platform],
        isNot(isA<FadeForwardsPageTransitionsBuilder>()),
        reason: '$platform 仍是纯淡入转场',
      );
    }
  });

  testWidgets('新页整屏从右侧推入且不做淡入，旧页向左视差退让', (tester) async {
    final builder =
        AppTheme.light().pageTransitionsTheme.builders[TargetPlatform.android]!;
    late BuildContext context;
    await tester.pumpWidget(
      Builder(
        builder: (ctx) {
          context = ctx;
          return const SizedBox.shrink();
        },
      ),
    );
    final route = MaterialPageRoute<void>(
      builder: (_) => const SizedBox.shrink(),
    );

    Widget buildAt(double primary, double secondary) =>
        builder.buildTransitions<void>(
          route,
          context,
          AlwaysStoppedAnimation(primary),
          AlwaysStoppedAnimation(secondary),
          const SizedBox.shrink(),
        );

    // 进入起点：新页整个在右侧屏外，旧页不位移。
    final start = buildAt(0, 0) as SlideTransition;
    expect(start.position.value, Offset.zero, reason: '起始时旧页不位移');
    final startInner = start.child as SlideTransition;
    expect(
      startInner.position.value.dx,
      closeTo(1, 0.001),
      reason: '新页应从右侧整屏外推入，两层不重叠',
    );
    // 关键守卫：不能有 FadeTransition，否则半透明叠加会出现「残影」。
    expect(
      startInner.child,
      isNot(isA<FadeTransition>()),
      reason: '页面推进不能带淡入，否则透出底下旧页产生残影',
    );

    // 进入终点：新页归位，旧页向左视差退让。
    final end = buildAt(1, 1) as SlideTransition;
    expect(
      end.position.value.dx,
      closeTo(-0.3, 0.001),
      reason: '旧页被覆盖时应向左视差退让 30%',
    );
    final endInner = end.child as SlideTransition;
    expect(endInner.position.value, Offset.zero, reason: '新页结束应归位');
  });

  test('进/出场时长为 350/300ms，明确长于默认转场', () {
    expect(AppPageTransitions.duration, const Duration(milliseconds: 350));
    expect(
      AppPageTransitions.reverseDuration,
      const Duration(milliseconds: 300),
    );
  });
}
