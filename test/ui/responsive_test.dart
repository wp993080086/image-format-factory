import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_format_factory/app/app.dart';
import 'package:image_format_factory/core/di/providers.dart';
import 'package:image_format_factory/core/image/decode_service.dart';
import 'package:image_format_factory/core/image/encode_service.dart';
import 'package:image_format_factory/core/image/image_format.dart';
import 'package:image_format_factory/core/image/image_header_probe.dart';
import 'package:image_format_factory/core/platform/app_platform.dart';
import 'package:image_format_factory/core/platform/capabilities.dart';
import 'package:image_format_factory/features/editor/editor_controller.dart';
import 'package:image_format_factory/features/home/engine_animation.dart';
import 'package:image_format_factory/services/file/export_service.dart';
import 'package:image_format_factory/services/file/import_service.dart';
import 'package:image_format_factory/ui/components.dart';
import 'package:image_format_factory/ui/responsive.dart';

final Uint8List _onePixelPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _StubImport extends ImportService {
  _StubImport() : super(PlatformCapabilities.of(AppTarget.windows));

  @override
  Future<ImportResult?> pickImage() async => ImportResult(
    fileName: 'a.png',
    bytes: Uint8List.fromList([1, 2, 3]),
    format: ImageFormat.png,
    isAnimated: false,
    extensionMismatch: false,
  );
}

class _StubDecode extends DecodeService {
  const _StubDecode();

  @override
  Future<DecodeResult?> decodePreview(Uint8List bytes) async => DecodeResult(
    previewPng: _onePixelPng,
    sourceSize: const ImageDimensions(512, 512),
    previewSize: const ImageDimensions(512, 512),
    hasSemiTransparent: false,
  );
}

class _StubExport extends ExportService {
  const _StubExport();
}

Future<void> _boot(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(() {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        importServiceProvider.overrideWithValue(_StubImport()),
        decodeServiceProvider.overrideWithValue(const _StubDecode()),
        exportServiceProvider.overrideWithValue(const _StubExport()),
        encodeServiceProvider.overrideWithValue(const EncodeService()),
        diagnosticsProvider.overrideWithValue(
          ({String header = ''}) async => '',
        ),
      ],
      child: const ImageFormatFactoryApp(),
    ),
  );
  await tester.pumpAndSettle();
}

int _gridColumns(WidgetTester tester) {
  final grid = tester.widget<GridView>(find.byType(GridView).first);
  return (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
      .crossAxisCount;
}

Future<void> _enterAnnotateWithMosaic(WidgetTester tester) async {
  await tester.tap(find.text('标注与打码'));
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining('选择一张图片'));
  await tester.pumpAndSettle();
  final chip = find.widgetWithText(ChoiceChip, '头像块');
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
  await tester.tapAt(
    tester.getCenter(find.byKey(const ValueKey('annotateCanvas'))),
  );
  await tester.pumpAndSettle();
}

void main() {
  final viewports = <Size>[
    const Size(360, 800), // 直屏 / 折叠外屏 / 三折单屏
    const Size(600, 960), // medium 起点
    const Size(840, 1200), // 平板竖屏
    const Size(900, 1000), // 二折近方形展开
    const Size(1100, 2200), // 二折展开 / 三折双屏
    const Size(1280, 800), // 平板横屏 / PC 窗口
    const Size(1600, 900), // 三折叠三屏 / PC
    const Size(2400, 2200), // 三折叠三屏（近方形）
    const Size(2200, 1200), // 超宽窗
    const Size(800, 600), // PC 最小窗口
    const Size(800, 480), // 折叠悬停态 / 矮窗兜底
  ];

  for (final size in viewports) {
    testWidgets('响应式 ${size.width.toInt()}×${size.height.toInt()}：首页与标注页无溢出', (
      tester,
    ) async {
      await _boot(tester, size);
      expect(find.text('图片格式工厂'), findsOneWidget);
      // 鸿蒙稿：手机 / 双折叠 2 列，三折叠 / PC 3 列（宽屏分栏阈值 740）
      final expectedColumns = size.width < 960 ? 2 : 3;
      expect(_gridColumns(tester), expectedColumns);

      await _enterAnnotateWithMosaic(tester);
      expect(find.text('整图模糊'), findsOneWidget);
      expect(find.text('像素块'), findsOneWidget);

      final blockSlider = find.byWidgetPredicate(
        (w) => w is Slider && w.divisions == 2,
      );
      final blurSlider = find.byWidgetPredicate(
        (w) => w is Slider && w.divisions == null,
      );
      // 整图模糊行去掉左侧图标后，滑块比像素块行（带 50+32 标签列）长 24
      expect(
        tester.getRect(blurSlider).width,
        closeTo(tester.getRect(blockSlider).width + 24, 2),
      );
    });
  }

  for (final size in const <Size>[
    Size(360, 800),
    Size(800, 600),
    Size(2200, 1200),
  ]) {
    testWidgets(
      '响应式 ${size.width.toInt()}×${size.height.toInt()}：裁剪/尺寸/导出页无溢出',
      (tester) async {
        await _boot(tester, size);
        for (final entry in ['裁剪', '尺寸与比例', '格式转换']) {
          await tester.tap(find.text(entry));
          await tester.pumpAndSettle();
          await tester.tap(find.textContaining('选择一张图片'));
          // 导出面板有体积估算 debounce，固定推进帧避免 pumpAndSettle 挂起
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: entry);
          await tester.tap(find.byType(AppBackButton).first);
          await tester.pumpAndSettle();
        }
      },
    );
  }

  testWidgets('折叠展开 / 窗口缩放后编辑状态保留', (tester) async {
    await _boot(tester, const Size(390, 844));
    await _enterAnnotateWithMosaic(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    expect(
      container
          .read(editorControllerProvider(EditorFeature.annotate))
          .annotations
          .length,
      1,
    );

    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();
    expect(
      container
          .read(editorControllerProvider(EditorFeature.annotate))
          .annotations
          .length,
      1,
    );
    expect(find.text('像素块'), findsOneWidget);
  });

  testWidgets('展开态编辑页左右分栏：画布在左、属性面板在右', (tester) async {
    await _boot(tester, const Size(1200, 900));
    await _enterAnnotateWithMosaic(tester);
    final canvas = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    final panel = tester.getRect(find.byType(AppPanel).last);
    expect(panel.left, greaterThanOrEqualTo(canvas.right - 1));
  });

  testWidgets('折叠↔展开↔三折叠流转：标注状态保留且分栏布局同步更新', (tester) async {
    await _boot(tester, const Size(390, 844));
    await _enterAnnotateWithMosaic(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    int count() => container
        .read(editorControllerProvider(EditorFeature.annotate))
        .annotations
        .length;
    expect(count(), 1);

    for (final size in const <Size>[
      Size(900, 1000),
      Size(2400, 2200),
      Size(390, 844),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(count(), 1, reason: '流转到 ${size.width}×${size.height} 不应丢标注');
      final canvas = tester.getRect(
        find.byKey(const ValueKey('annotateCanvas')),
      );
      final panel = tester.getRect(find.byType(AppPanel).last);
      if (size.width >= 760) {
        expect(
          panel.left,
          greaterThanOrEqualTo(canvas.right - 1),
          reason: '${size.width}×${size.height} 应左右分栏',
        );
      } else {
        expect(
          panel.top,
          greaterThanOrEqualTo(canvas.bottom - 1),
          reason: '${size.width}×${size.height} 应上下堆叠',
        );
      }
    }
  });

  testWidgets('折叠流转后裁剪选区不丢且分栏布局生效', (tester) async {
    await _boot(tester, const Size(390, 844));
    await tester.tap(find.text('裁剪'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('选择一张图片'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1:1'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    final before = container
        .read(editorControllerProvider(EditorFeature.crop))
        .crop;
    expect(before, isNotNull);

    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();
    final after = container
        .read(editorControllerProvider(EditorFeature.crop))
        .crop;
    expect(after, before, reason: '流转不应重置裁剪选区');

    final canvas = tester.getRect(find.byKey(const ValueKey('cropCanvas')));
    final panel = tester.getRect(find.byType(AppPanel).last);
    expect(panel.left, greaterThanOrEqualTo(canvas.right - 1));
  });

  testWidgets('首页横幅通栏贴顶贴边，下方功能网格按形态边距与限宽排布', (tester) async {
    for (final c in const <(Size, double, double)>[
      // 尺寸, 网格宽, 应用栏高
      (Size(390, 844), 358, 50),
      (Size(747, 813), 699, 50),
      (Size(1100, 2200), 1032, 50),
      (Size(1642, 1094), 1280, 52),
    ]) {
      final size = c.$1;
      await _boot(tester, size);
      final banner = tester.getRect(find.byType(EngineAnimation));
      final grid = tester.getRect(find.byType(GridView));
      expect(banner.left, closeTo(0, 1), reason: '${size.width} banner 左边贴边');
      expect(
        banner.width,
        closeTo(size.width, 1),
        reason: '${size.width} banner 通栏满宽',
      );
      expect(
        banner.top,
        closeTo(c.$3, 1),
        reason: '${size.width} banner 顶部贴应用栏',
      );
      expect(grid.width, closeTo(c.$2, 1), reason: '${size.width} 功能网格内容宽');
      expect(
        grid.center.dx,
        closeTo(size.width / 2, 1),
        reason: '${size.width} 功能网格水平居中',
      );
      // 标语与功能卡间距严格 20（网格默认内边距会把底部安全区算进去）
      expect(
        tester.getRect(find.text('让每一张图片，刚刚好')).top - grid.bottom,
        closeTo(20, 1),
        reason: '${size.width} 标语与功能卡间距应为 20',
      );
    }
  });

  testWidgets('宽屏分栏：画布占满高度、选项顶部起排、导出栏贴右侧底部、气泡换行', (tester) async {
    await _boot(tester, const Size(1000, 1000));
    await _enterAnnotateWithMosaic(tester);

    final canvas = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    final panel = tester.getRect(find.byType(AppPanel).last);
    final footer = tester.getRect(find.byType(AppFooterBar).last);
    // 三折叠形态：面板占 1/3 屏宽（333.33），画布内容居中于左栏（.image-frame）
    expect(panel.left, closeTo(1000 - 1000 / 3, 1));
    expect(panel.right, closeTo(1000, 1));
    expect(panel.width, closeTo(1000 / 3, 1));
    expect(canvas.center.dx, closeTo((1000 - 1000 / 3) / 2, 2));
    expect(
      tester.getRect(find.byType(AppEditorLayout)).bottom,
      closeTo(1000, 2),
      reason: '左侧画布应占满整高',
    );
    expect(footer.left, closeTo(panel.left, 1), reason: '导出栏应位于右侧列');
    expect(footer.bottom, closeTo(1000, 2), reason: '导出栏应贴底');
    expect(panel.top, closeTo(50, 1), reason: '面板紧贴 50vp 应用栏下方');

    // 设计规范 .panel-scroll：内容四周 16px 内边距（顶部 16、底部 12）
    expect(panel.top, lessThan(300), reason: '选项应从顶部往下排');
    final scroll = tester.widget<SingleChildScrollView>(
      find.byKey(const PageStorageKey<String>('app-editor-panel')),
    );
    expect(scroll.padding, const EdgeInsets.fromLTRB(16, 16, 16, 12));
    final firstChip = find
        .descendant(
          of: find.byType(AppPanel).last,
          matching: find.byType(ChoiceChip),
        )
        .first;
    expect(
      tester.getRect(firstChip).left,
      closeTo(panel.left + 16, 1),
      reason: '右侧面板内容应有左边距 16px',
    );
    expect(
      tester.getRect(firstChip).top,
      closeTo(panel.top + 16, 1),
      reason: '右侧面板内容顶部应有 16px 间距',
    );

    // 底部导出栏 .panel-footer：左右 16px，底部 16px（重选 + 导出 两枚按钮）
    final reselectButton = find.widgetWithText(AppOutlineButton, '重选');
    final exportButton = find.widgetWithText(GradientButton, '导出');
    expect(
      tester.getRect(reselectButton).left,
      closeTo(footer.left + 16, 1),
      reason: '按钮行应有 16px 左边距',
    );
    final exportRect = tester.getRect(exportButton);
    expect(exportRect.right, closeTo(1000 - 16, 1), reason: '导出按钮应有 16px 右边距');
    expect(
      exportRect.bottom,
      closeTo(1000 - 16, 1),
      reason: '导出按钮距底 16px，底边与左侧画布虚线框对齐',
    );

    // 宽屏 chips 换行展示（.chips wrap）
    for (final label in ['文字', '直线', '箭头', '矩形', '圆形']) {
      final chip = find.widgetWithText(ChoiceChip, label);
      expect(chip, findsOneWidget, reason: '$label 工具气泡应可见');
      expect(
        tester.getRect(chip).right,
        lessThanOrEqualTo(1000),
        reason: '$label 不应被横向裁切',
      );
    }
  });

  testWidgets('形态档位：首页限宽、应用栏高度与编辑分栏宽度', (tester) async {
    for (final c in const <(Size, double, double, double)>[
      // 尺寸, 首页内容宽, 分栏面板宽, 应用栏高
      (Size(747, 813), 699, 373.5, 50),
      (Size(1100, 776), 1032, 1100 / 3, 50),
      (Size(1642, 1094), 1280, 420, 52),
    ]) {
      await _boot(tester, c.$1);
      final banner = tester.getRect(find.byType(EngineAnimation));
      final grid = tester.getRect(find.byType(GridView));
      expect(
        banner.width,
        closeTo(c.$1.width, 1),
        reason: '${c.$1.width} 横幅通栏满宽',
      );
      expect(banner.left, closeTo(0, 1), reason: '${c.$1.width} 横幅左边贴边');
      expect(banner.top, closeTo(c.$4, 1), reason: '${c.$1.width} 横幅顶部贴应用栏');
      expect(
        grid.width,
        closeTo(c.$2, 1),
        reason: '${c.$1.width} 首页内容宽应为 ${c.$2}',
      );
      expect(
        grid.center.dx,
        closeTo(c.$1.width / 2, 1),
        reason: '${c.$1.width} 首页内容应水平居中',
      );
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).toolbarHeight,
        c.$4,
        reason: '${c.$1.width} 应用栏高度应为 ${c.$4}',
      );

      await tester.tap(find.text('标注与打码'));
      await tester.pumpAndSettle();
      final panel = tester.getRect(find.byType(AppPanel).last);
      final footer = tester.getRect(find.byType(AppFooterBar).last);
      expect(
        panel.width,
        closeTo(c.$3, 1),
        reason: '${c.$1.width} 分栏面板宽应为 ${c.$3}',
      );
      expect(footer.width, closeTo(c.$3, 1));
      expect(panel.right, closeTo(c.$1.width, 1));
      // 返回首页，避免下一轮复用导航栈留在标注页
      await tester.tap(find.byType(AppBackButton).first);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('宽屏批量空态：左栏不显示「选择图片」标题，选图区自顶部起排', (tester) async {
    for (final c in const <(Size, double, double)>[
      // 尺寸, 应用栏高, 左栏上内边距
      (Size(747, 813), 50, 16),
      (Size(1100, 776), 50, 18),
      (Size(1642, 1094), 52, 26),
    ]) {
      await _boot(tester, c.$1);
      await tester.tap(find.text('批量处理'));
      await tester.pumpAndSettle();
      expect(
        find.text('选择图片'),
        findsNothing,
        reason: '${c.$1.width} 批量空态左栏不应出现标题',
      );
      final pick = tester.getRect(find.byType(AppPickEmpty).first);
      expect(
        pick.top,
        closeTo(c.$2 + c.$3, 1),
        reason: '${c.$1.width} 选图区应自左栏顶部内边距起排',
      );
      await tester.tap(find.byType(AppBackButton).first);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('AppEditorLayout 跨分栏阈值切换时淡出→重排→淡入', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppEditorLayout(
            canvas: Center(child: Text('canvas')),
            panel: Center(child: Text('panel')),
            footer: Text('footer'),
          ),
        ),
      ),
    );
    await tester.pump();
    // 初始单栏堆叠：面板在画布下方
    expect(
      tester.getRect(find.text('panel')).top,
      greaterThanOrEqualTo(tester.getRect(find.text('canvas')).bottom - 1),
    );

    // 展开为宽屏：先淡出，重排后再淡入
    tester.view.physicalSize = const Size(800, 800);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 55));
    final fading = tester.widget<Opacity>(find.byType(Opacity).first);
    expect(fading.opacity, lessThan(1.0), reason: '切换过程中应处于淡出/淡入');
    expect(fading.opacity, greaterThan(0.0));

    await tester.pumpAndSettle();
    final settled = tester.widget<Opacity>(find.byType(Opacity).first);
    expect(settled.opacity, 1.0, reason: '切换完成后恢复完全不透明');
    // 分栏：面板在画布右侧
    expect(
      tester.getRect(find.text('panel')).left,
      greaterThanOrEqualTo(tester.getRect(find.text('canvas')).right - 1),
    );
  });
}
