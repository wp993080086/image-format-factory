import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_format_factory/app/app.dart';
import 'package:image_format_factory/app/app_info.dart';
import 'package:image_format_factory/core/di/providers.dart';
import 'package:image_format_factory/core/error/app_error.dart';
import 'package:image_format_factory/core/image/annotation.dart';
import 'package:image_format_factory/core/image/cjk_text.dart';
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

/// 导入/解码替身：返回一张 4×4 的假图，避免测试依赖真实文件选择器与解码。
class _FakeImportService extends ImportService {
  _FakeImportService({this.animated = false, this.format = ImageFormat.png})
    : super(PlatformCapabilities.of(AppTarget.windows));

  final bool animated;
  final ImageFormat format;

  @override
  Future<ImportResult?> pickImage() async => ImportResult(
    fileName: animated ? 'a.gif' : 'a.png',
    bytes: Uint8List.fromList([1, 2, 3]),
    format: format,
    isAnimated: animated,
    extensionMismatch: false,
  );
}

class _FakeDecodeService extends DecodeService {
  const _FakeDecodeService([
    this.size = const ImageDimensions(4, 4),
    this.hasSemiTransparent = false,
  ]);

  /// 伪造的原图尺寸，供 ICO 尺寸矩阵等依赖真实宽高的用例切换。
  final ImageDimensions size;

  /// 伪造的半透明标记，供 PNG 调色板禁用逻辑的用例切换。
  final bool hasSemiTransparent;

  @override
  Future<DecodeResult?> decodePreview(Uint8List bytes) async => DecodeResult(
    previewPng: _onePixelPng,
    sourceSize: size,
    previewSize: size,
    hasSemiTransparent: hasSemiTransparent,
  );
}

/// 编码替身：记录最后一次请求，供断言裁剪/缩放参数是否随导出链路带下去。
class _RecordingEncodeService extends EncodeService {
  EncodeRequest? lastRequest;

  @override
  Future<EncodeResult?> encode(EncodeRequest request) async {
    lastRequest = request;
    final resize = request.resize;
    return EncodeResult(
      bytes: _onePixelPng,
      size: resize == null
          ? const ImageDimensions(4, 4)
          : ImageDimensions(resize.width, resize.height),
      alphaFlattened: false,
    );
  }
}

/// 预估替身：记录体积估算次数，用于验证重复点同一格式不会重复计算。
class _CountingEstimateService extends EncodeService {
  int calls = 0;

  @override
  Future<int?> estimate(EstimateRequest request) async {
    calls++;
    return 1024;
  }
}

/// 保存替身：不唤起系统弹窗，直接返回一个假路径，并记录保存过的文件名与内容。
class _FakeExportService extends ExportService {
  _FakeExportService();

  final List<String> savedNames = <String>[];

  /// 最近一次保存的文本内容（诊断日志用例断言用）。
  String savedContent = '';

  @override
  Future<ExportResult?> save(ExportRequest request) async {
    savedNames.add(request.suggestedName);
    return ExportResult(savedPath: 'C:/out/${request.suggestedName}');
  }

  @override
  Future<ExportResult?> saveAs({
    required String suggestedName,
    required Uint8List bytes,
    required List<String> extensions,
    required String label,
    List<String>? mimeTypes,
  }) async {
    savedNames.add(suggestedName);
    savedContent = utf8.decode(bytes);
    return ExportResult(savedPath: 'C:/out/$suggestedName');
  }
}

/// 诊断日志替身：真实实现要读磁盘日志目录，组件测试里没有 path_provider
/// 通道，直接调用会永久挂起。
Future<String> _stubDiagnostics({String header = ''}) async =>
    '$header\n===== 当前会话 =====\n（测试会话）';

/// 一张真实的 1×1 透明 PNG，供 `Image.memory` 正常解码（假字节会触发 codec 异常）。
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

Future<void> _bootHome(
  WidgetTester tester, {
  ImageDimensions size = const ImageDimensions(4, 4),
  bool hasSemiTransparent = false,
  Size viewSize = const Size(720, 1400),
  EncodeService? encodeService,
  ExportService? exportService,
  ImportService? importService,
}) async {
  // 裁剪页底部参数面板较高，默认 800×600 视口会把画布压到溢出
  tester.view.physicalSize = viewSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // 首页扫描线/流水线/标语均为循环动画，禁用系统动效使 pumpAndSettle 可收敛
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(() {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        importServiceProvider.overrideWithValue(
          importService ?? _FakeImportService(),
        ),
        decodeServiceProvider.overrideWithValue(
          _FakeDecodeService(size, hasSemiTransparent),
        ),
        exportServiceProvider.overrideWithValue(
          exportService ?? _FakeExportService(),
        ),
        diagnosticsProvider.overrideWithValue(_stubDiagnostics),
        if (encodeService != null)
          encodeServiceProvider.overrideWithValue(encodeService),
      ],
      child: const ImageFormatFactoryApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// 从首页进入功能页并在页内选图（数据隔离：各功能页独立会话，设计规范 08 节）。
///
/// 裁剪页已按设计稿改为「选择一张图片…」空态卡；其余页迁移完成前仍是
/// 旧「选择图片」按钮，全部页面迁移后删除回退。
Future<void> _enterFeature(WidgetTester tester, String entry) async {
  await tester.tap(find.text(entry));
  await tester.pumpAndSettle();
  final pick = find.textContaining('选择一张图片');
  if (tester.any(pick)) {
    await tester.tap(pick.first);
  } else {
    await tester.tap(find.text('选择图片'));
  }
  await tester.pumpAndSettle();
}

/// 标注工具栏在窄屏/分栏侧边可横向滚动，点击前先滚动到可见。
Future<void> _tapAnnotateChip(WidgetTester tester, String label) async {
  final chip = find.widgetWithText(ChoiceChip, label);
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

/// 功能页面板输入框锚点：设计稿标签在输入框上方（labelOutside），
/// 需从 AppTextField 向下定位内部 TextField（裁剪/尺寸页共用）。
Finder _field(String label) => find.descendant(
  of: find.widgetWithText(AppTextField, label),
  matching: find.byType(TextField),
);

/// 裁剪画布的无障碍选区描述（设计稿移除可见坐标文本后由它承载选区信息）。
String _selectionValue(WidgetTester tester) =>
    tester.getSemantics(find.bySemanticsLabel('裁剪画布')).value;

/// 尺寸页锁宽高比按钮：锁定时文案会变，按两种提示任一匹配。
Finder _resizeLockButton() => find.byWidgetPredicate(
  (w) => w is Tooltip && (w.message == '锁定宽高比' || w.message == '已锁定宽高比'),
);

/// 设置行内的开关（AppSwitchRow 的标题 + AppSwitch）。
Finder _switchInRow(String title) => find.descendant(
  of: find.widgetWithText(AppSwitchRow, title),
  matching: find.byType(AppSwitch),
);

void main() {
  testWidgets('首页渲染：标题与功能入口可见', (tester) async {
    await _bootHome(tester);

    expect(find.text('图片格式工厂'), findsOneWidget);
    expect(find.text('裁剪'), findsOneWidget);
    expect(find.text('尺寸与比例'), findsOneWidget);
    expect(find.text('格式转换'), findsOneWidget);
    expect(find.text('图片压缩'), findsOneWidget);
    expect(find.text('标注与打码'), findsOneWidget);
  });

  testWidgets('首页无导入卡：功能入口始终可点，未选图显示空态', (tester) async {
    await _bootHome(tester);

    // 首页纯入口（设计规范 08 节）：不需要先导入即可进入功能页
    await tester.tap(find.text('格式转换'));
    await tester.pumpAndSettle();
    expect(find.text('选择一张图片转换格式'), findsOneWidget);
  });

  testWidgets('空态点按面板控件：中央轻提示先选图，而不是无响应', (tester) async {
    await _bootHome(tester);
    await tester.tap(find.text('格式转换'));
    await tester.pumpAndSettle();

    // 空态面板的格式 chip 点击 → bot_toast 居中轻提示拦截
    // chip 子树按设计忽略了指针，tap 落在外层拦截区域上，属预期，关掉警告
    await tester.tap(find.text('PNG'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('请先选择一张图片'), findsOneWidget);

    // 等轻提示自动消失的计时器走完，避免测试结束时残留挂起定时器
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('数据隔离：裁剪页选图后，尺寸与比例页仍是空态', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '裁剪');
    expect(find.byType(Image), findsOneWidget);

    await tester.tap(find.byType(AppBackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('尺寸与比例'));
    await tester.pumpAndSettle();

    // 在 A 功能选的图不带入 B 功能（设计规范 08 节）
    expect(find.text('选择一张图片调整尺寸'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('格式转换入口进入导出参数面板', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '格式转换');
    await tester.pumpAndSettle();

    expect(find.text('格式转换'), findsOneWidget);
    expect(find.text('输出格式'), findsOneWidget);
    // 源格式 PNG 可导出 → 默认跟随源格式（PRD 九.4）
    expect(find.widgetWithText(FilledButton, '导出 PNG'), findsOneWidget);
  });

  testWidgets('导出面板：重复点击当前格式不重复估算体积，切换格式才重算', (tester) async {
    final encode = _CountingEstimateService();
    await _bootHome(tester, encodeService: encode);
    await _enterFeature(tester, '格式转换');
    await tester.pumpAndSettle();

    final baseline = encode.calls;
    expect(baseline, greaterThan(0), reason: '首次进入应预估一次');

    await tester.tap(find.widgetWithText(ChoiceChip, 'PNG'));
    await tester.pumpAndSettle();
    expect(encode.calls, baseline, reason: '再点当前 PNG 不应重复计算');

    await tester.tap(find.widgetWithText(ChoiceChip, 'JPEG'));
    // 参数变化走 300ms debounce，固定推进时钟等预估触发
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(encode.calls, baseline + 1, reason: '换成 JPEG 应重算一次');
  });

  testWidgets('图片压缩入口进入同一导出面板', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '图片压缩');
    await tester.pumpAndSettle();

    // 两个入口共用同一面板：参数同屏、一次编码（PRD 五.6）
    expect(find.text('输出格式'), findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
  });

  testWidgets('导出面板：ICO 尺寸超过原图较短边的项置灰', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(128, 128));
    await _enterFeature(tester, '格式转换');
    await tester.pumpAndSettle();
    await tester.tap(find.text('ICO'));
    await tester.pumpAndSettle();

    expect(find.text('图标尺寸'), findsOneWidget);
    // 128 边长可生成 16/32/48/64/128 共 5 项，256 超出原图 → 置灰
    final chip256 = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, '256'),
    );
    expect(chip256.onSelected, isNull);
    final chip128 = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, '128'),
    );
    expect(chip128.onSelected, isNotNull);
    expect(chip128.selected, isTrue);
    expect(find.widgetWithText(FilledButton, '导出 ICO（5 个尺寸）'), findsOneWidget);
  });

  testWidgets('导出面板：ICO 说明看图软件只显示一张是查看器行为', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(128, 128));
    await _enterFeature(tester, '格式转换');
    await tester.pumpAndSettle();
    await tester.tap(find.text('ICO'));
    await tester.pumpAndSettle();

    // 多尺寸 ICO 常被误解为导出失败，UI 需明确说明
    expect(find.textContaining('看图软件打开 .ico 通常只显示其中一张'), findsOneWidget);
    expect(find.textContaining('文件内已写入 5 个尺寸'), findsOneWidget);
  });

  testWidgets('裁剪页：可编辑态展示预览图与原图尺寸', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '裁剪');
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
    // 设计稿裁剪编辑态：选区默认全选整图，面板以输入框展示选区宽高
    expect(tester.widget<TextField>(_field('选区宽度')).controller!.text, '4');
    expect(tester.widget<TextField>(_field('选区高度')).controller!.text, '4');
    // 系统返回手势已恢复，顶部返回按钮仍可主动返回。
    expect(find.byType(PopScope), findsNothing);
    expect(find.byType(AppBackButton), findsOneWidget);
  });

  testWidgets('裁剪页：默认全选整图，展示选区坐标与导出入口', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '裁剪');
    await tester.pumpAndSettle();

    // 默认全选：选区坐标由画布无障碍描述承载，页脚提供重选与导出
    expect(_selectionValue(tester), contains('选区左上角 x 0, y 0，宽 4，高 4'));
    expect(find.text('重选'), findsOneWidget);
    expect(find.text('导出'), findsOneWidget);
  });

  testWidgets('裁剪页：切到圆形后非 1:1 比例置灰', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '裁剪');
    await tester.pumpAndSettle();
    await tester.tap(find.text('圆形'));
    await tester.pumpAndSettle();

    // 圆形只允许自由与 1:1（PRD 二.2 合法性矩阵）
    final chip43 = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, '4:3'),
    );
    expect(chip43.onSelected, isNull);
    final chip11 = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, '1:1'),
    );
    expect(chip11.onSelected, isNotNull);
  });

  testWidgets('裁剪页：常用比例齐全，尺寸输入失焦后钳制到原图边界', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(400, 300));
    await _enterFeature(tester, '裁剪');
    await tester.pumpAndSettle();

    for (final label in [
      '1:1',
      '4:3',
      '3:4',
      '3:2',
      '2:3',
      '16:9',
      '9:16',
      '4:5',
      '5:4',
      '2:1',
      '1:2',
      '21:9',
    ]) {
      expect(find.widgetWithText(ChoiceChip, label), findsOneWidget);
    }

    final widthField = _field('选区宽度');
    await tester.enterText(widthField, '9999');
    await tester.pump();
    // 点面板外让输入框失焦，超限文本应被钳制回原图宽度
    await tester.tapAt(const Offset(500, 30));
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(widthField).controller!.text, '400');
  });

  testWidgets('裁剪页：画布四周留白，切换形状/比例不改变图片显示尺寸', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(400, 300));
    await _enterFeature(tester, '裁剪');
    await tester.pumpAndSettle();

    final image = find.byType(Image);
    final canvasRect = tester.getRect(find.byKey(const ValueKey('cropCanvas')));
    final imageRect = tester.getRect(image);
    // 图片在留白区内按 contain 居中，因此实际间距 ≥ 16px（还含上下/左右居中余量）。
    expect(
      imageRect.top - canvasRect.top,
      greaterThanOrEqualTo(15.5),
      reason: '上方应有留白',
    );
    expect(
      imageRect.bottom - canvasRect.bottom,
      lessThanOrEqualTo(-15.5),
      reason: '下方应有留白',
    );
    expect(
      imageRect.left - canvasRect.left,
      greaterThanOrEqualTo(15.5),
      reason: '左侧应有留白',
    );
    expect(
      imageRect.right - canvasRect.right,
      lessThanOrEqualTo(-15.5),
      reason: '右侧应有留白',
    );
    final originalSize = tester.getSize(image);

    await tester.tap(find.text('圆形'));
    await tester.pumpAndSettle();
    expect(tester.getSize(image), originalSize, reason: '切圆形不应让图片忽大忽小');

    await tester.tap(find.text('矩形'));
    await tester.pumpAndSettle();
    expect(tester.getSize(image), originalSize, reason: '切回矩形应保持同一画布尺寸');

    await tester.tap(find.widgetWithText(ChoiceChip, '16:9'));
    await tester.pumpAndSettle();
    expect(tester.getSize(image), originalSize, reason: '切比例不应改变图片显示尺寸');
  });

  testWidgets('裁剪页：单指拖动不会把图片拖出留白区', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(400, 300));
    await _enterFeature(tester, '裁剪');
    await tester.pumpAndSettle();

    final canvas = find.byKey(const ValueKey('cropCanvas'));
    final canvasRect = tester.getRect(canvas);
    // 选区默认贴满整图，此时单指拖动归视图平移。
    await tester.drag(canvas, const Offset(600, 400));
    await tester.pumpAndSettle();

    final imageRect = tester.getRect(find.byType(Image));
    expect(
      imageRect.left - canvasRect.left,
      greaterThanOrEqualTo(15.5),
      reason: '图片左侧不能进入留白区',
    );
    expect(
      imageRect.right - canvasRect.right,
      lessThanOrEqualTo(-15.5),
      reason: '图片右侧不能超出画布',
    );
    expect(
      imageRect.top - canvasRect.top,
      greaterThanOrEqualTo(15.5),
      reason: '图片上方不能进入留白区',
    );
    expect(
      imageRect.bottom - canvasRect.bottom,
      lessThanOrEqualTo(-15.5),
      reason: '图片下方不能超出画布',
    );
  });

  testWidgets('裁剪页：拖动手柄按累计位移线性缩放，不会越拖越快地暴涨', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(400, 300));
    await _enterFeature(tester, '裁剪');
    await tester.pumpAndSettle();

    // 默认全选，左上手柄就落在图片左上角；先越过 touch slop，再逐帧累加位移。
    final handle = tester.getRect(find.byType(Image)).topLeft;
    final gesture = await tester.startGesture(handle);
    await gesture.moveTo(handle + const Offset(5, 4));
    await tester.pump();
    for (var i = 1; i <= 12; i++) {
      await gesture.moveTo(handle + Offset(5 + i * 2.0, 4 + i * 1.6));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();

    final width = int.parse(
      tester.widget<TextField>(_field('选区宽度')).controller!.text,
    );
    // 旧实现每帧都在已改写的 frameSize 上重复累加整段位移，会瞬间缩到下限。
    expect(width, greaterThan(300), reason: '小幅拖动手柄不应让框尺寸暴跌');
    expect(width, lessThan(400), reason: '拖动手柄应真实改变框尺寸');
  });

  testWidgets('裁剪页：下一步进入导出面板，并提示已裁剪', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '裁剪');
    await tester.pumpAndSettle();

    // 缩小选区后再进导出，导出面板应显式告知内容已被裁剪
    await tester.enterText(_field('选区宽度'), '2');
    await tester.enterText(_field('选区高度'), '2');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(find.text('导出'));
    await tester.pumpAndSettle();

    // 从功能页进入导出：顶部卡片展示编辑后的输出尺寸，不提供还原入口
    expect(find.text('输出格式'), findsOneWidget);
    expect(find.text('2 × 2 · PNG'), findsOneWidget);
    expect(find.text('还原整图'), findsNothing);
  });

  testWidgets('导出面板：PNG 显示压缩级别与调色板开关', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '格式转换');
    await tester.pumpAndSettle();

    // 源格式 PNG → 默认目标 PNG，直接显示 PNG 参数（PRD 五.2）
    expect(find.text('压缩级别'), findsOneWidget);
    final palette = tester.widget<AppSwitch>(_switchInRow('调色板压缩（PNG8）'));
    expect(palette.onChanged, isNotNull);
    expect(find.textContaining('最多 256 色'), findsOneWidget);
    // 体积预估块（PRD 四.7）：首次进入即开始计算
    expect(find.text('预估体积'), findsOneWidget);
  });

  testWidgets('导出面板：半透明源禁用调色板压缩并说明原因', (tester) async {
    await _bootHome(tester, hasSemiTransparent: true);
    await _enterFeature(tester, '格式转换');
    await tester.pumpAndSettle();

    final palette = tester.widget<AppSwitch>(_switchInRow('调色板压缩（PNG8）'));
    expect(palette.onChanged, isNull);
    expect(find.textContaining('源图含半透明像素'), findsOneWidget);
  });

  testWidgets('导出面板：JPEG 显示色度抽样，默认 4:2:0', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '格式转换');
    await tester.pumpAndSettle();
    await tester.tap(find.text('JPEG'));
    await tester.pumpAndSettle();

    expect(find.text('色度抽样'), findsOneWidget);
    // 标题样式与上方「质量」一致（同一字段标题组件）
    expect(find.widgetWithText(AppFieldLabel, '色度抽样'), findsOneWidget);
    expect(find.widgetWithText(AppFieldLabel, '质量'), findsOneWidget);
    expect(find.text('体积优先'), findsOneWidget);
    expect(find.text('保留色彩'), findsOneWidget);
    // 选项只显示简短中文，术语与说明放在底部
    expect(find.textContaining('4:2:0 · 体积更小'), findsOneWidget);
  });

  testWidgets('导出面板：WebP 显示质量滑块，无色度抽样', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '格式转换');
    await tester.pumpAndSettle();
    await tester.tap(find.text('WebP'));
    await tester.pumpAndSettle();

    expect(find.text('质量'), findsOneWidget);
    expect(find.text('85'), findsOneWidget);
    expect(find.text('色度抽样'), findsNothing);
    expect(find.textContaining('WebP 质量参数与 JPEG 一致'), findsOneWidget);
  });

  testWidgets('尺寸页：展示原图与目标尺寸，默认不缩放', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(400, 300));
    await _enterFeature(tester, '尺寸与比例');
    await tester.pumpAndSettle();

    // 设计稿尺寸编辑态：宽高输入框默认填原图尺寸（不缩放）
    expect(tester.widget<TextField>(_field('宽（px）')).controller!.text, '400');
    expect(tester.widget<TextField>(_field('高（px）')).controller!.text, '300');
    expect(find.text('导出'), findsOneWidget);
  });

  testWidgets('尺寸页：留白底色只在 contain 模式出现', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(400, 300));
    await _enterFeature(tester, '尺寸与比例');
    await tester.pumpAndSettle();

    // 默认拉伸填充：不产生留白，因此没有底色选项
    expect(find.text('透明'), findsNothing);

    await tester.tap(find.text('留白填充'));
    await tester.pumpAndSettle();

    expect(find.text('透明'), findsOneWidget);
    expect(find.text('白色'), findsOneWidget);
  });

  testWidgets('尺寸页：超过 4 倍放大被钳制并提示', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(400, 300));
    await _enterFeature(tester, '尺寸与比例');
    await tester.pumpAndSettle();

    // 400×300 的单边上限为 1600×1200
    await tester.enterText(_field('宽（px）'), '2000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.textContaining('已达单边放大上限'), findsOneWidget);
    expect(tester.widget<TextField>(_field('宽（px）')).controller!.text, '1600');
    expect(tester.widget<TextField>(_field('高（px）')).controller!.text, '1200');
  });

  testWidgets('尺寸页：下一步进入导出面板并提示已调整', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(400, 300));
    await _enterFeature(tester, '尺寸与比例');
    await tester.pumpAndSettle();
    await tester.enterText(_field('宽（px）'), '200');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(find.text('导出'));
    await tester.pumpAndSettle();

    // 从功能页进入导出：顶部卡片展示调整后的输出尺寸，不提供还原入口
    expect(find.text('输出格式'), findsOneWidget);
    expect(find.text('200 × 150 · PNG'), findsOneWidget);
    expect(find.text('还原原始尺寸'), findsNothing);
  });

  // ---------- S5 快捷键与无障碍（PRD 九.6） ----------

  testWidgets('快捷键：Ctrl+O 在功能页内选图，首页不响应', (tester) async {
    await _bootHome(tester);
    await tester.tap(find.text('裁剪'));
    await tester.pumpAndSettle();
    expect(find.text('选择一张图片开始裁剪'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    // 裁剪页内触发选图：进入可编辑态
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('快捷键：Esc 返回上一页', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '格式转换');
    await tester.pumpAndSettle();
    expect(find.text('输出格式'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('图片格式工厂'), findsOneWidget);
    expect(find.text('输出格式'), findsNothing);
  });

  testWidgets('快捷键：Ctrl+S 直接导出', (tester) async {
    final encode = _RecordingEncodeService();
    await _bootHome(tester, encodeService: encode);
    await _enterFeature(tester, '格式转换');
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(find.text('导出完成'), findsOneWidget);
    // 与导出按钮同一套参数：格式跟随源格式 PNG
    expect(encode.lastRequest?.format, ImageFormat.png);
  });

  testWidgets('裁剪页：方向键微调选区，Shift 步长为 10', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '裁剪');
    await tester.pumpAndSettle();

    // 先缩到 2×2，默认居中于 (1,1)
    await tester.enterText(_field('选区宽度'), '2');
    await tester.enterText(_field('选区高度'), '2');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_selectionValue(tester), contains('选区左上角 x 1, y 1'));

    // 点画布把键盘焦点从输入框收回到画布
    await tester.tap(find.byKey(const ValueKey('cropCanvas')));
    await tester.pumpAndSettle();

    // Shift + 方向键：10px 步长，4×4 图内钳制到右边界 x = 4-2 = 2
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(_selectionValue(tester), contains('选区左上角 x 2, y 1'));

    // 单按方向键：1px 步长
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(_selectionValue(tester), contains('选区左上角 x 2, y 2'));
  });

  testWidgets('裁剪页：画布提供无障碍选区描述', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '裁剪');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('cropCanvas')), findsOneWidget);
    expect(find.bySemanticsLabel('裁剪画布'), findsOneWidget);
  });

  // ---------- S6 关于页与诊断日志（PRD 十三、十六.2） ----------

  testWidgets('关于页：展示版本号与隐私说明', (tester) async {
    await _bootHome(tester);

    await tester.tap(find.byTooltip('关于'));
    await tester.pumpAndSettle();

    expect(find.text('版本 $appVersionLabel'), findsOneWidget);
    expect(find.text('隐私说明'), findsOneWidget);
    // 隐私声明是上架硬要求，逐条列出而不是一句话概括
    expect(find.textContaining('不上传任何图片'), findsOneWidget);
    expect(find.text('第三方组件许可'), findsOneWidget);
  });

  testWidgets('关于页诊断日志入口进日志页，导出走保存通道', (tester) async {
    final export = _FakeExportService();
    await _bootHome(tester, exportService: export);
    await tester.tap(find.byTooltip('关于'));
    await tester.pumpAndSettle();

    // 设计稿 about.html：诊断日志区只有一个带右箭头的入口卡，
    // 点进日志页才导出；关于页不再单独放说明+导出按钮卡。
    expect(find.text('操作记录 · 最近 3 次会话'), findsOneWidget);
    expect(find.text('导出诊断日志'), findsNothing);

    await tester.tap(find.text('操作记录 · 最近 3 次会话'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('导出日志'));
    await tester.pumpAndSettle();

    expect(export.savedNames.length, 1);
    expect(export.savedNames.single, startsWith('imageformatfactory-log-'));
    expect(export.savedNames.single, endsWith('.txt'));
    expect(export.savedContent, contains('当前会话'));
    expect(find.textContaining('诊断日志已保存'), findsOneWidget);
  });

  // ---------- S8 全流程验收（PRD 十一、十五章） ----------

  testWidgets('全流程：裁剪会话内裁剪 → 导出，一次编码携带裁剪参数', (tester) async {
    final encode = _RecordingEncodeService();
    await _bootHome(
      tester,
      size: const ImageDimensions(800, 600),
      encodeService: encode,
    );
    await _enterFeature(tester, '裁剪');

    // 1) 裁剪到 400×300：以原图中心为锚点，落点 x=200 y=150
    await tester.pumpAndSettle();
    await tester.enterText(_field('选区宽度'), '400');
    await tester.enterText(_field('选区高度'), '300');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_selectionValue(tester), contains('选区左上角 x 200, y 150'));

    // 2) 导出：数据隔离后裁剪会话独立导出（设计规范 08 节），
    //    裁剪参数在同一次编码请求内（PRD 五.6 一次编码）
    await tester.tap(find.text('导出'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导出 PNG'));
    await tester.pumpAndSettle();

    expect(find.text('导出完成'), findsOneWidget);
    final request = encode.lastRequest!;
    expect(request.format, ImageFormat.png);
    expect(request.crop?.x, 200);
    expect(request.crop?.y, 150);
    expect(request.crop?.width, 400);
    expect(request.crop?.height, 300);
  });

  testWidgets('导入：能力矩阵之外的格式提示不支持而非文件损坏', (tester) async {
    await _bootHome(tester);
    await tester.tap(find.text('裁剪'));
    await tester.pumpAndSettle();

    // 拖拽路径可绕过选择器的扩展名过滤，SVG 能被探测但无光栅化能力；
    // 直接注入裁剪会话（等价于拖拽落地）
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    await container
        .read(editorControllerProvider(EditorFeature.crop).notifier)
        .loadImport(
          ImportResult(
            fileName: 'a.svg',
            bytes: Uint8List.fromList(utf8.encode('<svg></svg>')),
            format: ImageFormat.svg,
            isAnimated: false,
            extensionMismatch: false,
          ),
        );
    await tester.pumpAndSettle();

    expect(
      find.textContaining(AppErrorCode.unsupportedFormat.code),
      findsOneWidget,
    );
    expect(find.textContaining(AppErrorCode.corruptedFile.code), findsNothing);
  });

  testWidgets('尺寸页：锁定关闭再打开后，改宽仍联动高度', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(400, 300));
    await _enterFeature(tester, '尺寸与比例');
    await tester.pumpAndSettle();

    String fieldText(String label) =>
        tester.widget<TextField>(_field(label)).controller!.text;

    final widthField = _field('宽（px）');
    final lock = _resizeLockButton();

    // 默认锁定（原图 4:3）：400 → 300
    await tester.enterText(widthField, '200');
    await tester.pumpAndSettle();
    expect(fieldText('高（px）'), '150');

    // 关掉锁定后改宽，高度不动
    await tester.tap(lock);
    await tester.pumpAndSettle();
    await tester.enterText(widthField, '300');
    await tester.pumpAndSettle();
    expect(fieldText('高（px）'), '150');

    // 重新打开锁定：高度立刻对齐原图比 4:3（300 → 225）
    await tester.tap(lock);
    await tester.pumpAndSettle();
    expect(fieldText('高（px）'), '225');

    // 之后改宽仍按锁定比例联动：400 → 300
    await tester.enterText(widthField, '400');
    await tester.pumpAndSettle();
    expect(fieldText('高（px）'), '300');
  });

  // 数据隔离后（设计规范 08 节）裁剪与尺寸是两个独立会话，
  // 「裁剪基准传导到尺寸页」的旧流程已移除；resizeBase 随裁剪收紧的
  // 逻辑由 editor_controller_test 的「裁剪后缩放基准改为选区尺寸」覆盖。

  testWidgets('M3：首页批量入口进入批量处理页，未选图时展示能力描述', (tester) async {
    await _bootHome(tester);
    // 批量入口是功能网格里的普通卡片，且自带选图，未导入单图也可进入。
    expect(find.text('批量处理（新）'), findsNothing);
    await tester.tap(find.text('批量处理'));
    await tester.pumpAndSettle();
    expect(find.text('批量处理'), findsWidgets);
    expect(find.text('选择图片'), findsWidgets);
    expect(find.text('统一配置'), findsNothing); // 未选图不显示配置
    expect(find.textContaining('多图一次配置'), findsOneWidget);
  });

  testWidgets('尺寸页：重新打开锁定后，当前尺寸立即对齐锁定比例', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(400, 300));
    await _enterFeature(tester, '尺寸与比例');
    await tester.pumpAndSettle();

    String fieldText(String label) =>
        tester.widget<TextField>(_field(label)).controller!.text;

    final widthField = _field('宽（px）');
    final lock = _resizeLockButton();

    // 解锁后把宽拉到 800，高留在 300（画面严重拉扁）
    await tester.tap(lock);
    await tester.pumpAndSettle();
    await tester.enterText(widthField, '800');
    await tester.pumpAndSettle();
    expect(fieldText('高（px）'), '300');

    // 重新打开锁定：应立刻按锁定比例把高补成 600，而不是等下次输入
    await tester.tap(lock);
    await tester.pumpAndSettle();
    expect(fieldText('高（px）'), '600');
  });

  testWidgets('标注页：切换工具、拖拽创建、撤销重做', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(128, 128));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('annotateCanvas')), findsOneWidget);
    for (final label in [
      '文字',
      '直线',
      '箭头',
      '矩形',
      '圆形',
      '椭圆',
      '涂抹打码',
      '头像块',
      '昵称条',
    ]) {
      expect(
        find.widgetWithText(ChoiceChip, label),
        findsOneWidget,
        reason: label,
      );
    }
    expect(
      find.widgetWithText(ChoiceChip, '选择'),
      findsNothing,
      reason: '选择按钮已移除，退出工具激活即为选择态',
    );
    expect(
      find.widgetWithText(ChoiceChip, '马赛克'),
      findsNothing,
      reason: '独立马赛克按钮已移除，涂抹打码内仍可选马赛克模式',
    );

    // 选矩形工具，在画布上拖出一个框
    await tester.tap(find.widgetWithText(ChoiceChip, '矩形'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    await tester.dragFrom(
      Offset(rect.left + 80, rect.top + 80),
      const Offset(120, 100),
    );
    await tester.pumpAndSettle();

    final undo = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == '上一步 (Ctrl+Z)',
    );
    expect(
      tester.widget<IconButton>(undo).onPressed,
      isNotNull,
      reason: '创建标注后应可撤销',
    );

    await tester.tap(undo);
    await tester.pumpAndSettle();
    final clear = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == '清空',
    );
    expect(
      tester.widget<IconButton>(clear).onPressed,
      isNull,
      reason: '撤销后无标注，清空应禁用',
    );

    final redo = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == '下一步 (Ctrl+Shift+Z)',
    );
    expect(tester.widget<IconButton>(redo).onPressed, isNotNull);
    await tester.tap(redo);
    await tester.pumpAndSettle();
    expect(
      tester.widget<IconButton>(clear).onPressed,
      isNotNull,
      reason: '重做后应有标注',
    );
  });

  testWidgets('标注页：工具点一次激活，再点一次取消高亮回到选择态', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(128, 128));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    ChoiceChip chip(String label) =>
        tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label));
    Finder activeTools() =>
        find.byWidgetPredicate((w) => w is ChoiceChip && w.selected);

    expect(
      find.widgetWithText(ChoiceChip, '选择'),
      findsNothing,
      reason: '选择按钮已移除',
    );
    expect(activeTools(), findsNothing, reason: '进入页面无工具高亮');

    await tester.tap(find.widgetWithText(ChoiceChip, '矩形'));
    await tester.pumpAndSettle();
    expect(chip('矩形').selected, isTrue, reason: '点未激活工具应激活');

    await tester.tap(find.widgetWithText(ChoiceChip, '矩形'));
    await tester.pumpAndSettle();
    expect(chip('矩形').selected, isFalse, reason: '再点已激活工具应退出');
    expect(activeTools(), findsNothing, reason: '退出后无工具高亮（选择态）');
  });

  testWidgets('标注页：删除选中标注按钮随选中态启用并删除', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(128, 128));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    List<Annotation> anns() => container
        .read(editorControllerProvider(EditorFeature.annotate))
        .annotations;
    Finder deleteFinder() =>
        find.byWidgetPredicate((w) => w is IconButton && w.tooltip == '删除');

    expect(
      tester.widget<IconButton>(deleteFinder()).onPressed,
      isNull,
      reason: '无标注时删除按钮禁用',
    );

    await tester.tap(find.widgetWithText(ChoiceChip, '矩形'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    await tester.dragFrom(
      Offset(rect.left + 20, rect.top + 20),
      const Offset(60, 60),
    );
    await tester.pumpAndSettle();
    expect(anns().length, 1);
    expect(
      tester.widget<IconButton>(deleteFinder()).onPressed,
      isNotNull,
      reason: '创建后自动选中，删除按钮可用',
    );

    await tester.tap(deleteFinder());
    await tester.pumpAndSettle();
    expect(anns(), isEmpty, reason: '点删除按钮应移除选中标注');
    expect(
      tester.widget<IconButton>(deleteFinder()).onPressed,
      isNull,
      reason: '删完无选中，按钮禁用',
    );
  });

  testWidgets('标注页：涂抹打码工具可拖拽创建并进入属性条', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(128, 128));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, '涂抹打码'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    await tester.dragFrom(
      Offset(rect.left + 40, rect.top + 60),
      const Offset(60, 0),
    );
    await tester.pumpAndSettle();

    // 创建后自动选中，属性条只有笔刷半径滑块（模式固定马赛克，无切换项）
    expect(find.text('笔刷'), findsOneWidget);
    expect(find.text('模糊'), findsNothing);
    expect(find.text('马赛克'), findsNothing);
  });

  testWidgets('标注页：整图模糊滑块可调且数值实时反映', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(128, 128));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    expect(find.text('整图模糊'), findsOneWidget);
    final slider = find.byType(Slider);
    expect(slider, findsOneWidget, reason: '无选中标注时只有整图模糊一个滑块');
    // 拖到最右 → 显示 100（滑块满宽，按实际宽度算拖拽量）
    final rect = tester.getRect(slider);
    await tester.drag(slider, Offset(rect.width / 2 + 20, 0));
    await tester.pumpAndSettle();
    expect(find.text('100'), findsWidgets);
  });

  testWidgets('标注页：长图默认按宽度铺满，可切换回适应视图', (tester) async {
    // 高/宽 = 6，属于长图：默认 width 模式（顶对齐、可上下拖）
    await _bootHome(tester, size: const ImageDimensions(200, 1200));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('annotateCanvas')), findsOneWidget);
    expect(find.text('上下拖动查看'), findsOneWidget, reason: '长图应默认按宽度铺满');
    expect(find.text('双指/滚轮缩放'), findsNothing);

    // 视图条点击「适应」→ 整图塞进视口
    await tester.tap(find.text('适应'));
    await tester.pumpAndSettle();
    expect(find.text('双指/滚轮缩放'), findsOneWidget);
    expect(find.text('上下拖动查看'), findsNothing);
  });

  testWidgets('标注页：点按放码头像块/昵称条生成预设尺寸马赛克，命中已有块不再新建', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(512, 512));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    List<Annotation> anns() => container
        .read(editorControllerProvider(EditorFeature.annotate))
        .annotations;
    var center = tester.getCenter(find.byKey(const ValueKey('annotateCanvas')));

    // 头像块：单击落一个正方形马赛克。尺寸按屏幕像素反算到原图，
    // 故断言正方形 + 正方形比例，而非写死原图像素（分辨率无关）。
    await _tapAnnotateChip(tester, '头像块');
    await tester.pumpAndSettle();
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(anns().length, 1);
    final avatar = anns().last;
    expect(avatar.type, AnnotationType.mosaic, reason: '点按放码落到普通马赛克标注');
    expect(avatar.x2 - avatar.x1, avatar.y2 - avatar.y1, reason: '头像块应为正方形');

    // 落块后属性条出现、画布高度变化；方形图居中，块心仍是画布中心
    center = tester.getCenter(find.byKey(const ValueKey('annotateCanvas')));

    // 关键修复：命中优先——再点同一处命中已有块本体，只移动不新建。
    // 头像块工具保持激活，但点已有块也不再生成第二个块。
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(anns().length, 1, reason: '命中已有块应进入移动，不应新建');

    // 昵称条：单击落一个横向宽条马赛克（宽显著大于高）。
    // 落点避开上面的头像块，否则命中优先会改为移动头像块。
    await _tapAnnotateChip(tester, '昵称条');
    await tester.pumpAndSettle();
    center = tester.getCenter(find.byKey(const ValueKey('annotateCanvas')));
    await tester.tapAt(center + const Offset(70, 0));
    await tester.pumpAndSettle();
    expect(anns().length, 2);
    final bar = anns().last;
    expect(bar.type, AnnotationType.mosaic);
    expect(bar.x2 - bar.x1, greaterThan(bar.y2 - bar.y1), reason: '昵称条应为横向宽条');

    // 复用现有管线：落块即选中，属性条出现马赛克「块」滑块；撤销可用
    expect(find.text('像素块'), findsOneWidget);
    final undo = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == '上一步 (Ctrl+Z)',
    );
    expect(tester.widget<IconButton>(undo).onPressed, isNotNull);
  });

  testWidgets('标注页：像素块滑块只有小中大三级，尾部显示档位且不与标签重叠', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(512, 512));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    List<Annotation> anns() => container
        .read(editorControllerProvider(EditorFeature.annotate))
        .annotations;

    await _tapAnnotateChip(tester, '头像块');
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('annotateCanvas'))),
    );
    await tester.pumpAndSettle();

    // 512 宽原图：6 / 10 / 16（360 屏宽基准）→ 9 / 14 / 23 原图像素
    expect(anns().single.mosaicBlock, 14, reason: '默认落在中挡');
    expect(find.text('中'), findsOneWidget, reason: '尾部显示当前档位');
    final blockSlider = find.byWidgetPredicate(
      (w) => w is Slider && w.divisions == 2,
    );
    expect(blockSlider, findsOneWidget);
    final slider = tester.widget<Slider>(blockSlider);
    expect(slider.min, 0);
    expect(slider.max, 2);
    // 整图模糊行去掉左侧图标后，像素块滑块比模糊滑块短 24（像素块标签列更宽）
    final blurSlider = find.byWidgetPredicate(
      (w) => w is Slider && w.divisions == null,
    );
    expect(blurSlider, findsOneWidget);
    expect(
      tester.getRect(blockSlider).width,
      closeTo(tester.getRect(blurSlider).width - 24, 2),
    );

    // 标签与滑块之间留出间距，thumb 在最左时不再压住「块」字
    final gap =
        tester.getRect(blockSlider).left -
        tester.getRect(find.text('像素块')).right;
    expect(gap, greaterThanOrEqualTo(12));

    final rect = tester.getRect(blockSlider);
    await tester.dragFrom(rect.center, Offset(-rect.width, 0));
    await tester.pumpAndSettle();
    expect(anns().single.mosaicBlock, 9, reason: '拖到最左为小挡');
    expect(find.text('小'), findsOneWidget);

    await tester.dragFrom(rect.center, Offset(rect.width, 0));
    await tester.pumpAndSettle();
    expect(anns().single.mosaicBlock, 23, reason: '拖到最右为大挡');
    expect(find.text('大'), findsOneWidget);
  });

  testWidgets('标注页：选中标注后拖动右下手柄可改变尺寸', (tester) async {
    await _bootHome(
      tester,
      size: const ImageDimensions(512, 512),
      viewSize: const Size(720, 1400),
    );
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    List<Annotation> anns() => container
        .read(editorControllerProvider(EditorFeature.annotate))
        .annotations;

    // 矩形工具拖出一个框，落块后自动选中
    await tester.tap(find.widgetWithText(ChoiceChip, '矩形'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    final fit = rect.width < rect.height ? rect.width : rect.height;
    final origin = Offset((rect.width - fit) / 2, (rect.height - fit) / 2);
    final start = Offset(rect.left + origin.dx + 80, rect.top + origin.dy + 80);
    const dragDelta = Offset(120, 100);
    await tester.dragFrom(start, dragDelta);
    await tester.pumpAndSettle();
    expect(anns().length, 1);
    final before = anns().last;
    expect(
      container
          .read(editorControllerProvider(EditorFeature.annotate))
          .selectedAnnotation,
      0,
    );

    // 再点一次矩形退出激活（无「选择」按钮后靠此回到选择态），
    // 命中优先逻辑应保证退出后仍能拖已有标注的手柄
    await tester.tap(find.widgetWithText(ChoiceChip, '矩形'));
    await tester.pumpAndSettle();

    // 右下手柄位于框的右下角。选中后属性条出现、画布高度变化，
    // 需按当前画布重新换算标注坐标到屏幕坐标。
    final dragRect = tester.getRect(
      find.byKey(const ValueKey('annotateCanvas')),
    );
    final dragFit = dragRect.width < dragRect.height
        ? dragRect.width
        : dragRect.height;
    final dragOrigin = Offset(
      (dragRect.width - dragFit) / 2,
      (dragRect.height - dragFit) / 2,
    );
    Offset screen(double x, double y) => Offset(
      dragRect.left + dragOrigin.dx + x * dragFit / 512,
      dragRect.top + dragOrigin.dy + y * dragFit / 512,
    );
    await tester.dragFrom(
      screen(before.x2.toDouble(), before.y2.toDouble()),
      const Offset(50, 40),
    );
    await tester.pumpAndSettle();
    final after = anns().last;
    expect(after.x2, greaterThan(before.x2), reason: '拖动右下手柄应放大宽度');
    expect(after.y2, greaterThan(before.y2), reason: '拖动右下手柄应放大高度');
  });

  testWidgets('标注页：圆的手柄落在右极点，拖动等比放大且保持正圆', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(512, 512));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    List<Annotation> anns() => container
        .read(editorControllerProvider(EditorFeature.annotate))
        .annotations;

    await tester.tap(find.widgetWithText(ChoiceChip, '圆形'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    // contain 模式：方形图按视口短边铺满再居中。把原图坐标正向换算成屏幕坐标，
    // 在图片中央创建圆，放大后不越界，才能验证纯缩放而非 clamp 平移。
    const aspect = 512 / 512;
    final boxAspect = rect.width / rect.height;
    final fitW = aspect > boxAspect ? rect.width : rect.height * aspect;
    final fitH = aspect > boxAspect ? rect.width / aspect : rect.height;
    final originX = rect.left + (rect.width - fitW) / 2;
    final originY = rect.top + (rect.height - fitH) / 2;
    Offset screen(double x, double y) =>
        Offset(originX + x * fitW / 512, originY + y * fitH / 512);

    // 在中央从原图 (156,156) 拖到 (356,356)，得到边长 200 的正方形。
    // dragFrom 第二参数是位移，必须是两个屏幕坐标之差。
    await tester.dragFrom(
      screen(156, 156),
      screen(356, 356) - screen(156, 156),
    );
    await tester.pumpAndSettle();
    final before = anns().last;
    expect(before.x2 - before.x1, before.y2 - before.y1, reason: '创建时为正方形');
    final cx = (before.x1 + before.x2) / 2;
    final cy = (before.y1 + before.y2) / 2;

    // 创建后属性条出现、画布高度变化，按当前画布重算屏幕坐标
    final dragRect = tester.getRect(
      find.byKey(const ValueKey('annotateCanvas')),
    );
    final dragBoxAspect = dragRect.width / dragRect.height;
    final dragFitW = aspect > dragBoxAspect
        ? dragRect.width
        : dragRect.height * aspect;
    final dragFitH = aspect > dragBoxAspect
        ? dragRect.width / aspect
        : dragRect.height;
    final dragOriginX = dragRect.left + (dragRect.width - dragFitW) / 2;
    final dragOriginY = dragRect.top + (dragRect.height - dragFitH) / 2;
    Offset dragScreen(double x, double y) => Offset(
      dragOriginX + x * dragFitW / 512,
      dragOriginY + y * dragFitH / 512,
    );

    // 右极点 = (x2, 圆心 y)，向外拖 60 屏幕像素应等比放大
    await tester.dragFrom(
      dragScreen(before.x2.toDouble(), cy),
      const Offset(60, 0),
    );
    await tester.pumpAndSettle();
    final after = anns().last;
    final w = after.x2 - after.x1;
    final h = after.y2 - after.y1;
    expect(w, greaterThan(before.x2 - before.x1), reason: '拖右极点应放大');
    expect(w, h, reason: '圆必须保持正圆，不能拉成长方形');
    expect((after.x1 + after.x2) / 2, closeTo(cx, 2), reason: '圆心横向不动');
    expect((after.y1 + after.y2) / 2, closeTo(cy, 2), reason: '圆心纵向不动');
  });

  testWidgets('标注页：按住空格拖动只平移视图，不新建标注', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(200, 1200));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    // 选矩形工具（不带空格时会创建），再按住空格拖动画布
    await tester.tap(find.widgetWithText(ChoiceChip, '矩形'));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    final rect = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    await tester.dragFrom(
      Offset(rect.left + rect.width / 2, rect.top + rect.height / 2),
      const Offset(0, -60),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);

    // 空格拖动只平移，撤销应始终保持禁用
    final undo = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == '上一步 (Ctrl+Z)',
    );
    expect(
      tester.widget<IconButton>(undo).onPressed,
      isNull,
      reason: '空格拖动不应创建标注',
    );
  });

  testWidgets('标注页：文字工具弹窗输入文案后放置，可再次编辑', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(256, 256));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    List<Annotation> anns() => container
        .read(editorControllerProvider(EditorFeature.annotate))
        .annotations;

    await tester.tap(find.widgetWithText(ChoiceChip, '文字'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    await tester.tapAt(Offset(rect.left + 60, rect.top + 60));
    await tester.pumpAndSettle();

    // 弹出输入框，未确认前不创建标注
    expect(find.text('添加文字标注'), findsOneWidget);
    expect(anns().isEmpty, isTrue, reason: '弹窗确认前不应凭空出现文字');

    await tester.enterText(find.byType(TextField).first, '你好世界');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pumpAndSettle();

    expect(anns().length, 1);
    expect(anns().last.type, AnnotationType.text);
    expect(anns().last.text, '你好世界');
    final placed = anns().last;
    expect(
      placed.x2 - placed.x1,
      CjkText.measureWidth('你好世界', placed.fontSize),
      reason: '框宽应与导出点阵字形等宽',
    );
    expect(
      placed.y2 - placed.y1,
      CjkText.measureInkHeight('你好世界', placed.fontSize),
      reason: '框高应与导出点阵占位等高',
    );

    // 文案只在放置弹窗里输入；字号改由画布四角手柄等比缩放，
    // 弹窗和属性条都不再出现字号滑块。
    expect(find.byKey(const ValueKey('annotationTextEdit')), findsNothing);
    expect(find.text('字号'), findsNothing);
  });

  testWidgets('标注页：滑块连续拖动只产生一次撤销', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(256, 256));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    List<Annotation> anns() => container
        .read(editorControllerProvider(EditorFeature.annotate))
        .annotations;

    // 先画一个矩形并选中
    await tester.tap(find.widgetWithText(ChoiceChip, '矩形'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    await tester.dragFrom(
      Offset(rect.left + 60, rect.top + 60),
      const Offset(80, 60),
    );
    await tester.pumpAndSettle();
    final initialWidth = anns().last.strokeWidth;

    // 拖动"线宽"滑块多次改变值（模拟连续手势）
    final lineWidthSlider = find.byWidgetPredicate(
      (w) => w is Slider && w.max == 20 && w.min == 1,
    );
    expect(lineWidthSlider, findsOneWidget);
    await tester.drag(lineWidthSlider, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(anns().last.strokeWidth, isNot(initialWidth), reason: '线宽应已改变');

    // 一次撤销即回到调整前的线宽（而非逐帧回退）
    final undo = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == '上一步 (Ctrl+Z)',
    );
    await tester.tap(undo);
    await tester.pumpAndSettle();
    expect(anns().last.strokeWidth, initialWidth, reason: '连续拖动应合并为一次撤销');
  });

  testWidgets('标注页：轻点文字本体弹编辑窗可改内容，拖动只定位不弹窗', (tester) async {
    await _bootHome(
      tester,
      size: const ImageDimensions(256, 256),
      viewSize: const Size(720, 1400),
    );
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    List<Annotation> anns() => container
        .read(editorControllerProvider(EditorFeature.annotate))
        .annotations;

    // 文字工具创建一条文字（工具保持为文字，不切回选择）
    await tester.tap(find.widgetWithText(ChoiceChip, '文字'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    final fitAtCreate = rect.width < rect.height ? rect.width : rect.height;
    final originAtCreate = Offset(
      (rect.width - fitAtCreate) / 2,
      (rect.height - fitAtCreate) / 2,
    );
    await tester.tapAt(
      Offset(
        rect.left + originAtCreate.dx + 80,
        rect.top + originAtCreate.dy + 80,
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '昵称');
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pumpAndSettle();
    expect(anns().length, 1);
    final textRect = tester.getRect(
      find.byKey(const ValueKey('annotateCanvas')),
    );
    final textBox = textRect.size;
    final textFit = textBox.width < textBox.height
        ? textBox.width
        : textBox.height;
    final textOrigin = Offset(
      (textBox.width - textFit) / 2,
      (textBox.height - textFit) / 2,
    );
    Offset textCenter(Annotation a) => Offset(
      textRect.left + textOrigin.dx + (a.x1 + a.x2) / 2 * textFit / 256,
      textRect.top + textOrigin.dy + (a.y1 + a.y2) / 2 * textFit / 256,
    );

    // 轻点文字本体中心（避开四角手柄）：命中优先 → 选中并弹编辑窗
    await tester.tapAt(textCenter(anns().first));
    await tester.pumpAndSettle();
    expect(find.text('编辑文字标注'), findsOneWidget, reason: '轻点文字应弹编辑窗');
    expect(
      container
          .read(editorControllerProvider(EditorFeature.annotate))
          .selectedAnnotation,
      0,
      reason: '点文字本体应选中它',
    );

    // 改内容并保存
    await tester.enterText(find.byType(TextField).first, '改名');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await tester.pumpAndSettle();
    expect(anns().first.text, '改名', reason: '编辑应更新文字内容');
    expect(anns().length, 1, reason: '编辑不应新增标注');
    expect(
      find.byWidgetPredicate((w) => w is IconButton && w.tooltip == '颜色'),
      findsNothing,
      reason: '文字颜色在编辑弹窗里改，属性条不显示颜色按钮',
    );

    // 拖动文字本体可改变位置（x1 增大），且不弹编辑窗
    final before = anns().first.x1;
    await tester.dragFrom(textCenter(anns().first), const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(anns().first.x1, greaterThan(before), reason: '文字应可整体拖动定位');
    expect(find.text('编辑文字标注'), findsNothing, reason: '拖动不应弹编辑窗');
  });

  testWidgets('标注页：文字四角手柄等比缩放，字号随框同步变化', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(256, 256));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    List<Annotation> anns() => container
        .read(editorControllerProvider(EditorFeature.annotate))
        .annotations;

    await tester.tap(find.widgetWithText(ChoiceChip, '文字'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    await tester.tapAt(Offset(rect.left + 60, rect.top + 60));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '你好');
    await tester.tap(find.widgetWithText(FilledButton, '添加'));
    await tester.pumpAndSettle();
    expect(anns().length, 1);

    // 方形图按 contain 适配：屏幕坐标 = 画布左上角 + origin + 原图坐标 * fit/source
    final box = tester
        .getRect(find.byKey(const ValueKey('annotateCanvas')))
        .size;
    final fit = box.width < box.height ? box.width : box.height;
    final origin = Offset((box.width - fit) / 2, (box.height - fit) / 2);
    Offset screen(double x, double y) => Offset(
      rect.left + origin.dx + x * fit / 256,
      rect.top + origin.dy + y * fit / 256,
    );

    final before = anns().first;
    // 拖右下角手柄向外：字号变大、框变大，宽高比不变、对角（左上角）不动。
    await tester.dragFrom(
      screen(before.x2.toDouble(), before.y2.toDouble()),
      const Offset(40, 16),
    );
    await tester.pumpAndSettle();
    final after = anns().first;
    expect(after.fontSize, greaterThan(before.fontSize), reason: '拖角应放大字号');
    expect(after.x1, before.x1, reason: '拖右下角时左上角应保持不动');
    expect(after.y1, before.y1, reason: '拖右下角时左上角应保持不动');
    expect(after.x2 - after.x1, greaterThan(before.x2 - before.x1));
    expect(
      (after.x2 - after.x1) / (after.y2 - after.y1),
      closeTo((before.x2 - before.x1) / (before.y2 - before.y1), 0.15),
      reason: '整体缩放应保持宽高比不变',
    );
  });

  testWidgets('标注页：昵称条预设宽高比为 70:28', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(512, 512));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    List<Annotation> anns() => container
        .read(editorControllerProvider(EditorFeature.annotate))
        .annotations;

    await _tapAnnotateChip(tester, '昵称条');
    await tester.pumpAndSettle();
    final center = tester.getCenter(
      find.byKey(const ValueKey('annotateCanvas')),
    );
    await tester.tapAt(center);
    await tester.pumpAndSettle();

    final bar = anns().single;
    // 屏幕 70×28 按视图缩放反算到原图，宽高各自取整会带来少量比例误差，
    // 只要接近 2.5 且显著横向即可（小尺寸下取整偏差可达 ~0.15）。
    expect(
      (bar.x2 - bar.x1) / (bar.y2 - bar.y1),
      closeTo(70 / 28, 0.2),
      reason: '昵称条宽高比应接近 70:28',
    );
  });

  testWidgets('标注页：底部导出按钮进入导出面板', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(256, 256));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    final export = find.text('导出');
    expect(export, findsOneWidget);
    await tester.tap(export);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, '导出 PNG'), findsOneWidget);
  });

  testWidgets('标注页：属性条颜色弹窗用色块而不是十六进制串', (tester) async {
    await _bootHome(tester, size: const ImageDimensions(256, 256));
    await _enterFeature(tester, '标注与打码');
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    List<Annotation> anns() => container
        .read(editorControllerProvider(EditorFeature.annotate))
        .annotations;

    await tester.tap(find.widgetWithText(ChoiceChip, '矩形'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(const ValueKey('annotateCanvas')));
    await tester.dragFrom(
      Offset(rect.left + 60, rect.top + 60),
      const Offset(80, 60),
    );
    await tester.pumpAndSettle();

    final colorButton = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == '颜色',
    );
    expect(colorButton, findsOneWidget);
    await tester.tap(colorButton);
    await tester.pumpAndSettle();

    expect(find.text('标注颜色'), findsOneWidget);
    expect(find.text('ffff0000'), findsNothing, reason: '不再显示十六进制串');
    final swatches = find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).shape == BoxShape.circle,
    );
    expect(swatches, findsNWidgets(6), reason: '颜色应以 6 个色块展示');
    await tester.tap(swatches.at(2));
    await tester.pumpAndSettle();
    expect(anns().last.colorArgb, 0xFF2962FF, reason: '点色块应改标注颜色');
  });

  testWidgets('导出面板：GIF 动图开关仅对动图源显示并透传到编码', (tester) async {
    final encode = _RecordingEncodeService();
    await _bootHome(
      tester,
      importService: _FakeImportService(
        animated: true,
        format: ImageFormat.gif,
      ),
      encodeService: encode,
    );
    await _enterFeature(tester, '格式转换');
    await tester.pumpAndSettle();

    final toggle = _switchInRow('导出为动图');
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '导出 GIF'));
    await tester.pumpAndSettle();

    expect(encode.lastRequest, isNotNull);
    expect(encode.lastRequest!.format, ImageFormat.gif);
    expect(encode.lastRequest!.exportAnimation, isTrue, reason: '开关应透传到编码请求');
  });

  testWidgets('导出面板：静态源不显示 GIF 动图开关', (tester) async {
    await _bootHome(tester);
    await _enterFeature(tester, '格式转换');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppSwitchRow, '导出为动图'), findsNothing);
  });

  testWidgets('导出页空态：导出按钮 icon 与文案整体居中', (tester) async {
    await _bootHome(tester);
    await tester.tap(find.text('格式转换'));
    await tester.pumpAndSettle();

    final button = find.ancestor(
      of: find.text('导出 JPEG'),
      matching: find.byType(FilledButton),
    );
    expect(button, findsOneWidget);
    final icon = find.descendant(
      of: button,
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && w.size == const Size(18, 18),
      ),
    );
    expect(icon, findsOneWidget);
    final btnRect = tester.getRect(button);
    final iconRect = tester.getRect(icon);
    final labelRect = tester.getRect(find.text('导出 JPEG'));
    expect(
      (iconRect.left + labelRect.right) / 2,
      closeTo((btnRect.left + btnRect.right) / 2, 1),
    );
  });
}
