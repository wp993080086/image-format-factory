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
import 'package:image_format_factory/services/file/export_service.dart';
import 'package:image_format_factory/services/file/import_service.dart';
import 'package:image_format_factory/ui/components.dart';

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
        diagnosticsProvider.overrideWithValue(({String header = ''}) async => ''),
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
    const Size(360, 800), // 直屏 / 阔屏 / 折叠外屏
    const Size(600, 960), // medium 起点
    const Size(840, 1200), // 折叠展开 / 平板竖屏
    const Size(1280, 800), // 平板横屏 / PC 窗口
    const Size(1600, 900), // 三折叠三屏 / PC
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
      expect(_gridColumns(tester), size.width < 600 ? 2 : 3);

      await _enterAnnotateWithMosaic(tester);
      expect(find.text('整图模糊'), findsOneWidget);
      expect(find.text('像素块'), findsOneWidget);

      final blockSlider = find.byWidgetPredicate(
        (w) => w is Slider && w.divisions == 2,
      );
      final blurSlider = find.byWidgetPredicate(
        (w) => w is Slider && w.divisions == null,
      );
      expect(
        tester.getRect(blockSlider).width,
        closeTo(tester.getRect(blurSlider).width, 2),
      );
    });
  }

  for (final size in const <Size>[
    Size(360, 800),
    Size(800, 600),
    Size(2200, 1200),
  ]) {
    testWidgets('响应式 ${size.width.toInt()}×${size.height.toInt()}：裁剪/尺寸/导出页无溢出', (
      tester,
    ) async {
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
    });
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
}
