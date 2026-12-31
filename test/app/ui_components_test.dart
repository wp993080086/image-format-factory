import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:image_format_factory/app/theme.dart';
import 'package:image_format_factory/ui/app_tokens.dart';
import 'package:image_format_factory/ui/components.dart';

void main() {
  testWidgets('GradientButton 透传点击回调', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GradientButton(
            onPressed: () => tapped++,
            child: const Text('导出'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('导出'));
    await tester.pumpAndSettle();

    expect(tapped, 1);
  });

  testWidgets('GradientButton 禁用态按钮不可点击', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GradientButton(onPressed: null, child: Text('导出')),
        ),
      ),
    );

    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });

  testWidgets('AppChoiceChip 透传选中回调', (tester) async {
    bool? selectedValue;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppChoiceChip(
            label: '矩形',
            selected: false,
            onSelected: (value) => selectedValue = value,
          ),
        ),
      ),
    );

    await tester.tap(find.text('矩形'));
    await tester.pumpAndSettle();

    expect(selectedValue, isTrue);
  });

  testWidgets('AppListTile 透传点击回调', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppListTile(
            icon: Icons.image_outlined,
            title: '批量处理',
            subtitle: '多图一次配置',
            onTap: () => tapped++,
          ),
        ),
      ),
    );

    await tester.tap(find.text('批量处理'));
    await tester.pumpAndSettle();

    expect(tapped, 1);
  });

  testWidgets('AppImageTile 统一缩略图卡片并透传删除', (tester) async {
    var removed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppCard(
            child: AppImageTile(
              title: 'photo.png',
              subtitle: 'PNG · 480 KB',
              onRemove: () => removed++,
            ),
          ),
        ),
      ),
    );

    // 设计稿 .img-tile：缩略图 + 标题副标题 + 关闭图标（非 ListTile）
    expect(find.byType(AppImageTile), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
    await tester.tap(find.byTooltip('移除图片'));
    await tester.pumpAndSettle();

    expect(removed, 1);
  });

  testWidgets('AppTextField 点击外部自动失焦并回调', (tester) async {
    final focus = FocusNode();
    var unfocused = 0;
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppTextField(
            label: '目标大小（KB）',
            focusNode: focus,
            onUnfocused: () => unfocused++,
          ),
        ),
      ),
    );

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focus.hasFocus, isTrue);

    await tester.tapAt(const Offset(320, 300));
    await tester.pumpAndSettle();

    expect(focus.hasFocus, isFalse);
    expect(unfocused, 1);
  });

  testWidgets('AppSelectField 标签独立于显示框，下拉可展开', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppSelectField<String>(
            label: '目标格式',
            value: 'PNG',
            items: const [
              DropdownMenuItem(value: 'PNG', child: Text('PNG')),
              DropdownMenuItem(value: 'JPEG', child: Text('JPEG')),
            ],
            onChanged: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('目标格式'), findsOneWidget);
    expect(find.byType(PopupMenuButton<String>), findsOneWidget);
    await tester.tap(find.text('PNG'));
    await tester.pumpAndSettle();
    expect(find.text('JPEG'), findsOneWidget);
  });

  testWidgets('AppCard 使用设计规范的渐变银白底、圆角与描边', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AppCard(child: Text('卡片'))),
      ),
    );

    final decoration =
        tester
                .widget<Container>(
                  find.ancestor(
                    of: find.text('卡片'),
                    matching: find.byType(Container),
                  ),
                )
                .decoration!
            as BoxDecoration;

    expect(
      decoration.gradient,
      const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFDFEFE), Color(0xFFF6F9FA), Color(0xFFEFF4F6)],
        stops: [0, 0.6, 1],
      ),
    );
    expect(decoration.borderRadius, BorderRadius.circular(AppTokens.radiusMd));
    expect(decoration.boxShadow, AppTokens.shadows);
    expect(decoration.border?.top.color, AppTokens.line);
  });

  testWidgets('GradientButton 使用品牌渐变与光晕', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GradientButton(onPressed: () {}, child: const Text('导出')),
        ),
      ),
    );

    final decoration =
        tester
                .widget<DecoratedBox>(
                  find.ancestor(
                    of: find.text('导出'),
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .decoration
            as BoxDecoration;

    expect(decoration.gradient, AppTokens.brandGradient);
    expect(decoration.boxShadow, AppTokens.glow);
  });

  testWidgets('AppPanel 使用银白渐变底与顶部分隔线', (tester) async {
    tester.view.physicalSize = const Size(600, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: AppPanel(child: Text('面板'))),
      ),
    );

    final decoration =
        tester
                .widget<Container>(
                  find.ancestor(
                    of: find.text('面板'),
                    matching: find.byType(Container),
                  ),
                )
                .decoration!
            as BoxDecoration;

    expect(
      decoration.gradient,
      const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF7FAFB), Color(0xFFF0F4F6)],
      ),
    );
    expect(decoration.border?.top.color, AppTokens.line);
  });

  testWidgets('主题顶部栏为白色且标题字重符合规范', (tester) async {
    final theme = AppTheme.light();

    expect(theme.appBarTheme.backgroundColor, AppTokens.surface1);
    expect(theme.appBarTheme.foregroundColor, AppTokens.ink1);
    expect(theme.scaffoldBackgroundColor, AppTokens.pageBg);
    expect(theme.appBarTheme.titleTextStyle?.fontWeight, const FontWeight(650));
  });

  test('全局系统栏为银白底深色图标，启动页与应用内保持一致', () {
    final overlay = AppTheme.light().appBarTheme.systemOverlayStyle;

    expect(overlay?.statusBarColor, const Color(0xFFF7FAFB));
    expect(overlay?.statusBarIconBrightness, Brightness.dark);
    expect(overlay?.statusBarBrightness, Brightness.light);
  });

  testWidgets('选择组件选中态用品牌实底与白色文字，一眼可辨', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppChoiceChip(label: '矩形', selected: true, onSelected: (_) {}),
        ),
      ),
    );

    final chipTheme = tester.widget<ChipTheme>(find.byType(ChipTheme)).data;
    expect(chipTheme.selectedColor, AppTokens.brandPrimary);
    expect(chipTheme.labelStyle?.color, Colors.white);

    final segmented = AppTheme.light().segmentedButtonTheme.style;
    expect(
      segmented?.backgroundColor?.resolve(const {WidgetState.selected}),
      AppTokens.brandPrimary,
    );
    expect(
      segmented?.foregroundColor?.resolve(const {WidgetState.selected}),
      Colors.white,
    );
  });
}
