import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;

import '../../app/router.dart';
import '../../core/di/providers.dart';
import '../../core/error/app_error.dart';
import '../../core/image/annotation.dart';
import '../../core/log/app_logger.dart';
import '../../core/image/crop_selection.dart';
import '../../core/image/encode_service.dart';
import '../../core/image/ico_packer.dart';
import '../../core/image/image_format.dart';
import '../../core/image/image_header_probe.dart';
import '../../core/image/resize_apply.dart';
import '../../core/image/resize_geometry.dart';
import '../../services/file/export_service.dart';
import '../../ui/app_tokens.dart';
import '../../ui/components.dart';
import '../../ui/responsive.dart';
import '../../ui/line_icon.dart';
import '../editor/editor_controller.dart';
import '../editor/editor_state.dart';
import 'export_params.dart';

/// 导出面板（对应 PRD「四、格式转换」「五、图片压缩」）。
///
/// 格式与压缩参数同屏、一次编码生效（PRD 五.6），因此不按功能拆 Tab。
///
/// [source] 指定延续哪个功能的编辑会话：从裁剪 / 尺寸 / 标注页进入时带
/// `?from=<feature>`，标题显示「导出」，顶部卡片展示**编辑后的输出内容**
/// （不提供「还原」入口，还原请回到对应功能页）；从首页直进（格式转换 /
/// 图片压缩入口）时为 null，使用独立的导出会话（数据隔离，设计规范 08 节），
/// 顶部卡片展示原图信息与裁剪/尺寸告知卡。
class ExportPage extends ConsumerStatefulWidget {
  const ExportPage({super.key, this.source, this.title = '格式转换'});

  /// 来源功能；null 表示独立导出会话。
  final EditorFeature? source;

  /// 页面标题：跟随入口文案（首页「图片压缩」进入时显示「图片压缩」）。
  final String title;

  @override
  ConsumerState<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends ConsumerState<ExportPage> {
  static const _tag = 'ExportPage';

  /// 本面板绑定的编辑会话。
  EditorFeature get _feature => widget.source ?? EditorFeature.export;

  EditorController get _controller =>
      ref.read(editorControllerProvider(_feature).notifier);

  /// 编辑后输出的缩略图（子 Isolate 合成）；生成前暂用整图预览兜底。
  Uint8List? _editedThumb;

  /// 上次生成缩略图时的依赖标识，避免每次 build 重复合成。
  String? _thumbKey;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorControllerProvider(_feature));
    // 功能页导出：顶部缩略图要反映编辑效果，依赖未变时不重算
    _buildThumb(state);
    return Scaffold(
      appBar: AppAppBar(
        title: widget.title,
        height: appBarHeightOf(context),
        leading: const AppBackButton(),
      ),
      body: AppScreen(
        padding: EdgeInsets.zero,
        child: switch (state.stage) {
          EditorStage.empty => _EmptyView(
            onPick: () => _controller.pickAndLoad(),
          ),
          EditorStage.detecting ||
          EditorStage.decoding ||
          EditorStage.exporting => _BusyView(state: state),
          EditorStage.editable => _buildPanel(state),
          EditorStage.done => ExportDoneView(
            savedPath: state.exportedPath,
            onContinue: () => _controller.continueEditing(),
            onFinish: () {
              // 结束本次会话：清空状态后一律回首页。
              // 从功能页 push 进来时若 pop 回去，会看到一个已清空的编辑页。
              _controller.reset();
              context.go(AppRoutes.home);
            },
          ),
          _ => ExportFailureView(
            state: state,
            onRetryImport: () => _controller.pickAndLoad(),
            onBackToPanel: () => _controller.continueEditing(),
            onRetryExport: () =>
                ref.read(exportParamsProvider(_feature).notifier).startExport(),
          ),
        },
      ),
    );
  }

  Widget _fileTile(EditorState state) {
    final imported = state.imported!;
    final sourceFormat = imported.format;
    final size = state.decoded!.sourceSize;
    if (widget.source != null) {
      final output = outputSize(state);
      return _ExportFileTile(
        previewPng: _editedThumb ?? state.decoded!.previewPng,
        title: imported.fileName,
        subtitle:
            '${output.width} × ${output.height} · '
            '${sourceFormat?.displayName ?? '未知格式'}',
        onRemove: _controller.reset,
      );
    }
    return _ExportFileTile(
      previewPng: state.decoded!.previewPng,
      title: imported.fileName,
      subtitle:
          '${sourceFormat?.displayName ?? '未知格式'} · '
          '${size.width}×${size.height} · ${imported.sizeDisplay}',
      // 设计稿 .export-file .del：关闭图标，清空会话回空态
      onRemove: _controller.reset,
    );
  }

  Widget _buildPanel(EditorState state) {
    final cropArea = state.crop?.toArea();
    final wide = exportPreviewFrameSize(context) != null;

    // 宽屏：左大预览 / 右参数面板；顶部文件卡始终在参数面板滚动区首部
    if (wide) {
      return ExportParamsSection(
        feature: _feature,
        leading: [_fileTile(state)],
        preview: _ExportPreview(
          previewPng: _editedThumb ?? state.decoded!.previewPng,
          fit: widget.source != null ? BoxFit.contain : BoxFit.cover,
        ),
      );
    }

    // 独立导出会话（格式转换/图片压缩）：原图卡片 + 裁剪/尺寸告知卡；
    // 功能页导出只展示编辑后的输出卡片
    return ExportParamsSection(
      feature: _feature,
      leading: [
        _fileTile(state),
        // 裁剪状态必须显式告知：从首页直接进导出时，用户未必记得图已被裁过
        if (widget.source == null && state.hasCrop && cropArea != null)
          AppCard(
            margin: const EdgeInsets.only(bottom: 14),
            child: AppListTile(
              lineIcon: state.cropShape == CropShape.circle
                  ? LineIcon.circle
                  : LineIcon.crop,
              title:
                  '已裁剪 ${cropArea.width} × ${cropArea.height}'
                  '${state.cropShape == CropShape.circle ? '（圆形）' : ''}',
              subtitle: '导出内容为选区范围，非整图',
              trailing: TextButton(
                onPressed: _controller.resetCrop,
                child: const Text('还原整图'),
              ),
            ),
          ),
        // 尺寸变更同样要显式告知：用户可能先调尺寸再去裁剪，回来时已忘记
        if (widget.source == null && state.hasResize)
          AppCard(
            margin: const EdgeInsets.only(bottom: 14),
            child: AppListTile(
              lineIcon: LineIcon.resize,
              title:
                  '已调整为 ${state.resize!.width} × ${state.resize!.height}'
                  '（${state.resize!.mode.label}）',
              subtitle: '导出内容按目标尺寸缩放，非原图分辨率',
              trailing: TextButton(
                onPressed: _controller.resetResize,
                child: const Text('还原原始尺寸'),
              ),
            ),
          ),
      ],
    );
  }

  /// 从预览图合成「编辑后输出」的缩略图（子 Isolate）。
  /// 依赖（导入文件 + 裁剪 + 形状 + 缩放 + 标注数）未变时不重算。
  Future<void> _buildThumb(EditorState state) async {
    if (widget.source == null) return;
    final decoded = state.decoded;
    if (decoded == null) return;
    final key =
        '${identityHashCode(state.imported)}|'
        '${state.crop}|${state.cropShape}|${state.resize}|'
        '${state.annotations.length}';
    if (_thumbKey == key) return;
    _thumbKey = key;

    final bytes = decoded.previewPng;
    final sourceSize = decoded.sourceSize;
    final cropArea = state.hasCrop ? state.crop?.toArea() : null;
    final circle = state.hasCrop && state.cropShape == CropShape.circle;
    final resize = state.hasResize ? state.resize : null;
    final annotations = state.annotations;
    Uint8List? thumb;
    try {
      thumb = await _thumbInIsolate(
        bytes,
        cropArea,
        circle,
        resize,
        sourceSize,
        annotations,
      );
    } catch (e, st) {
      // 隔离边界兜底：合成失败回退整图预览并落日志，不阻断导出流程
      AppLogger.warn('导出缩略图合成失败', name: _tag, error: e, stackTrace: st);
    }
    if (mounted && thumb != null) setState(() => _editedThumb = thumb);
  }

  /// Isolate 调用必须收在 static 方法里：async 实例方法内的闭包会经
  /// Dart 上下文链连带捕获 `this`（State 引用整棵 widget 树），
  /// 跨 Isolate 发送时报 object is unsendable。
  static Future<Uint8List?> _thumbInIsolate(
    Uint8List bytes,
    CropArea? cropArea,
    bool circle,
    ResizeTarget? resize,
    ImageDimensions sourceSize,
    List<Annotation> annotations,
  ) {
    return Isolate.run(
      () => editedThumbIsolate(
        bytes,
        cropArea,
        circle,
        resize,
        sourceSize,
        annotations,
      ),
    );
  }
}

/// 子 Isolate 入口：按导出编码管线同序合成缩略图（裁剪 → 缩放 → 标注，
/// PRD 一.7）。水印/调色/模糊不影响几何观感，缩略图从简不叠。
/// 预览图与原图同比例，以宽比做统一换算。
Uint8List? editedThumbIsolate(
  Uint8List previewPng,
  CropArea? crop,
  bool circle,
  ResizeTarget? resize,
  ImageDimensions sourceSize,
  List<Annotation> annotations,
) {
  final decoded = img.decodeImage(previewPng);
  if (decoded == null) return null;
  final factor = decoded.width / sourceSize.width;
  var image = decoded;

  // 1. 裁剪（原图坐标 → 预览坐标），圆形选区把圆外像素抹成透明
  if (crop != null) {
    final x = (crop.x * factor).round().clamp(0, decoded.width - 1);
    final y = (crop.y * factor).round().clamp(0, decoded.height - 1);
    final w = math.max(
      1,
      math.min((crop.width * factor).round(), decoded.width - x),
    );
    final h = math.max(
      1,
      math.min((crop.height * factor).round(), decoded.height - y),
    );
    image = img.copyCrop(decoded, x: x, y: y, width: w, height: h);
    if (circle) {
      // 无 alpha 通道（JPEG 源预览为 3 通道）或调色板图上逐像素抹透明
      // 是静默 no-op（image 包 PixelUint8.set a 的行为），先统一转 RGBA
      if (image.numChannels < 4 || image.palette != null) {
        image = image.convert(numChannels: 4);
      }
      final rx = image.width / 2;
      final ry = image.height / 2;
      for (final pixel in image) {
        final dx = (pixel.x + 0.5 - rx) / rx;
        final dy = (pixel.y + 0.5 - ry) / ry;
        if (dx * dx + dy * dy > 1) pixel.a = 0;
      }
    }
  }

  // 2. 缩放：复用编码端 applyResize，目标尺寸按预览比例缩放后效果一致
  if (resize != null) {
    image = applyResize(
      image,
      resize.copyWith(
        width: math.max(1, (resize.width * factor).round()),
        height: math.max(1, (resize.height * factor).round()),
      ),
    );
  }

  // 3. 标注：原图坐标 → 输出坐标（与编码共用 transformAnnotations），
  //    再按缩略图/输出比例缩小线宽与字号后叠加
  final transformed = transformAnnotations(
    annotations,
    cropX: crop?.x ?? 0,
    cropY: crop?.y ?? 0,
    cropW: crop?.width ?? sourceSize.width,
    cropH: crop?.height ?? sourceSize.height,
    resize: resize,
  );
  if (transformed.isNotEmpty) {
    final outW = resize?.width ?? (crop?.width ?? sourceSize.width);
    final scale = image.width / outW;
    image = applyAnnotations(image, [
      for (final a in transformed)
        a.copyWith(
          x1: (a.x1 * scale).round(),
          y1: (a.y1 * scale).round(),
          x2: (a.x2 * scale).round(),
          y2: (a.y2 * scale).round(),
          strokeWidth: math.max(1, (a.strokeWidth * scale).round()),
          fontSize: math.max(4, (a.fontSize * scale).round()),
          mosaicBlock: math.max(1, (a.mosaicBlock * scale).round()),
          brushRadius: math.max(1, (a.brushRadius * scale).round()),
          points: [
            for (var i = 0; i < a.points.length; i += 2) ...[
              (a.points[i] * scale).round(),
              (a.points[i + 1] * scale).round(),
            ],
          ],
        ),
    ]);
  }
  return img.encodePng(image);
}

/// 导出参数区（PRD 四 / 五）：输出格式 chips、按格式参数卡、提示条、
/// 体积预估与导出按钮。
///
/// 导出页与裁剪导出页共用同一套交互；参数与预估结果存于
/// exportParamsProvider，导出失败后的「重试」可复用同一份参数再次导出。
class ExportParamsSection extends ConsumerStatefulWidget {
  const ExportParamsSection({
    super.key,
    required this.feature,
    this.leading = const [],
    this.preview,
  });

  /// 绑定的编辑会话。
  final EditorFeature feature;

  /// 随参数一起滚动的顶部内容（导出页顶部图片卡等）。
  final List<Widget> leading;

  /// 宽屏分栏时左侧预览画布；单栏形态不传。
  final Widget? preview;

  @override
  ConsumerState<ExportParamsSection> createState() =>
      _ExportParamsSectionState();
}

class _ExportParamsSectionState extends ConsumerState<ExportParamsSection> {
  /// 首次渲染后立即预估一次；之后的参数变化走 300ms debounce（PRD 四.7）。
  bool _estimateRequested = false;

  @override
  Widget build(BuildContext context) {
    if (!_estimateRequested) {
      _estimateRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(exportParamsProvider(widget.feature).notifier).runEstimate();
      });
    }
    final notifier = ref.read(exportParamsProvider(widget.feature).notifier);
    final params = ref.watch(exportParamsProvider(widget.feature));
    final editor = ref.watch(editorControllerProvider(widget.feature));
    final allowed = EncodeService.exportableFormats
        .where(ref.watch(capabilitiesProvider).canExport)
        .toList();
    final target = effectiveExportFormat(params, editor, allowed);
    final imported = editor.imported!;
    final sourceFormat = imported.format;
    final size = editor.decoded!.sourceSize;
    final icoSelected = target == ImageFormat.ico
        ? effectiveIcoSizes(size.width, size.height, params.icoSizes)
        : const <int>{};
    final hasSemiTransparent = editor.decoded!.hasSemiTransparent;

    final hints = <String>[
      if (sourceFormat == ImageFormat.webp &&
          target != ImageFormat.webp &&
          params.chosenFormat == null)
        '本端暂不支持导出 WebP，已改为 ${target.displayName}（体积可能增大）',
      if (!target.supportsAlpha && (sourceFormat?.supportsAlpha ?? false))
        '${target.displayName} 不支持透明通道，透明区域将填充为白色',
      if (editor.hasCrop &&
          editor.cropShape == CropShape.circle &&
          !target.supportsAlpha)
        '圆形遮罩的圆外区域在 ${target.displayName} 中会填充为白色',
      // 导出必然重编码，源图的 HDR 增益图（HDR Vivid 等）不会被写回
      if (imported.hasHdrGainMap) 'HDR Vivid 不会保留',
    ];

    final submit = GradientButton.icon(
      // 无可生成尺寸时禁用：否则会以「缩小尺寸」的错误文案失败
      onPressed: target == ImageFormat.ico && icoSelected.isEmpty
          ? null
          : notifier.startExport,
      icon: const LineDraw(LineIcon.download, size: 18, color: Colors.white),
      label: Text(
        target == ImageFormat.ico
            ? '导出 ICO（${icoSelected.length} 个尺寸）'
            : '导出 ${target.displayName}',
      ),
    );

    final wide = isWideEditorLayout(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...widget.leading,
        const SectionLabel('输出格式'),
        AppChipGroup<ImageFormat>(
          values: allowed,
          labelOf: (format) => format.displayName,
          selected: target,
          dense: wide,
          onSelected: (format) {
            // ChoiceChip 再点已选项仍会回调；生效格式没变就不重复编码体积。
            if (format == target) return;
            notifier.setFormat(format);
          },
        ),
        if (target == ImageFormat.jpeg) ...[
          const SizedBox(height: AppTokens.spaceLg),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _qualityControl(params, notifier),
                const Padding(
                  padding: EdgeInsets.only(top: 10, bottom: 7),
                  child: AppFieldLabel('色度抽样'),
                ),
                AppSegmented<JpegChromaOption>(
                  segments: [
                    for (final option in JpegChromaOption.values)
                      (
                        value: option,
                        label: option == JpegChromaOption.yuv420
                            ? '体积优先'
                            : '保留色彩',
                      ),
                  ],
                  selected: params.jpegChroma,
                  dense: wide,
                  onChanged: notifier.setJpegChroma,
                ),
                const SizedBox(height: AppTokens.spaceXs),
                Text(
                  '${params.jpegChroma.label} · ${params.jpegChroma.description}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
        if (target == ImageFormat.webp) ...[
          const SizedBox(height: AppTokens.spaceLg),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _qualityControl(params, notifier),
                const SizedBox(height: AppTokens.spaceXs),
                Text(
                  'WebP 质量参数与 JPEG 一致：1 体积最小，100 画质最好；'
                  '支持透明通道，同画质下通常比 JPEG 小',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
        if (target == ImageFormat.png) ...[
          const SizedBox(height: AppTokens.spaceLg),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppSliderField(
                  label: '压缩级别',
                  value: params.pngLevel.toDouble(),
                  min: 0,
                  max: 9,
                  divisions: 9,
                  onChanged: (value) => notifier.setPngLevel(value.round()),
                  onChangeEnd: (_) => notifier.scheduleEstimate(),
                ),
                Text(
                  '0 = 不压缩最快，9 = 最高压缩最慢；无损，不影响画质',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: AppTokens.spaceSm),
                AppSwitchRow(
                  title: '调色板压缩（PNG8）',
                  subtitle: hasSemiTransparent
                      ? '源图含半透明像素，PNG8 会把半透明压成硬边，已禁用'
                      : '最多 256 色，有损，体积显著减小',
                  value: params.pngPalette && !hasSemiTransparent,
                  onChanged: hasSemiTransparent
                      ? null
                      : (value) => notifier.setPngPalette(value),
                ),
              ],
            ),
          ),
        ],
        if (target == ImageFormat.ico) ...[
          const SizedBox(height: AppTokens.spaceLg),
          _IcoSizeSection(
            width: size.width,
            height: size.height,
            selected: icoSelected,
            onToggle: (option, on) =>
                notifier.toggleIcoSize(option, on, icoSelected),
          ),
        ],
        if (target == ImageFormat.gif &&
            imported.isAnimated &&
            ref.read(capabilitiesProvider).animatedReencode) ...[
          const SizedBox(height: AppTokens.spaceLg),
          AppCard(
            child: AppSwitchRow(
              title: '导出为动图',
              subtitle: '保留源 GIF 的帧序与延时；关闭则只导出首帧',
              value: params.exportAnimation,
              onChanged: (value) => notifier.setExportAnimation(value),
            ),
          ),
        ],
        for (final hint in hints) ...[
          const SizedBox(height: AppTokens.spaceMd),
          AppHintBar(text: hint),
        ],
        const SizedBox(height: AppTokens.spaceLg),
        EstimateBar(
          estimate: params.estimate,
          estimating: params.estimating,
          sourceBytes: imported.bytes.length,
        ),
      ],
    );
    final Widget body;
    if (wide) {
      body = AppEditorLayout(
        canvas: widget.preview ?? const SizedBox.shrink(),
        panel: AppPanel(child: content),
        footer: AppPanelFooter(child: submit),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              key: const PageStorageKey<String>('export-params-scroll'),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 13),
              child: content,
            ),
          ),
          AppPanelFooter(child: submit),
        ],
      );
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            notifier.startExport,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true):
            notifier.startExport,
      },
      child: Focus(autofocus: true, child: body),
    );
  }

  /// 质量滑块：JPEG 与 WebP 共用同一套参数语义（1–100）。
  /// 拖动中只更新状态，松手（onChangeEnd）才触发体积预估，避免拖动连算。
  Widget _qualityControl(
    ExportParamsState params,
    ExportParamsController notifier,
  ) {
    return AppSliderField(
      label: '质量',
      value: params.quality.toDouble(),
      min: 1,
      max: 100,
      divisions: 99,
      onChanged: (value) => notifier.setQuality(value.round()),
      onChangeEnd: (_) => notifier.scheduleEstimate(),
    );
  }
}

/// 体积预估条（PRD 四.7）：按 512px 采样外推，小体积时误差偏大，需标注。
/// 数值变化做滚动动画、估算中做流光效果——动画范围仅限本块内部。
class EstimateBar extends StatefulWidget {
  const EstimateBar({
    super.key,
    required this.estimate,
    required this.estimating,
    required this.sourceBytes,
  });

  final int? estimate;
  final bool estimating;
  final int sourceBytes;

  @override
  State<EstimateBar> createState() => _EstimateBarState();
}

class _EstimateBarState extends State<EstimateBar> {
  /// 上一次已显示的预估值：数值滚动动画的起点（估算结束后从旧值滚到新值）
  int? _prev;

  /// 骨架光带最短显示时长：估算很快完成时也至少展示这么久，避免一闪而过
  static const _minSkeletonDuration = Duration(milliseconds: 800);

  DateTime? _skeletonSince;
  Timer? _skeletonTimer;

  bool get _skeletonActive {
    if (widget.estimating) return true;
    final since = _skeletonSince;
    if (since == null) return false;
    return DateTime.now().difference(since) < _minSkeletonDuration;
  }

  @override
  void didUpdateWidget(EstimateBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.estimating) {
      // 光带开始展示：记录起点（已在展示中则保持原起点）
      _skeletonSince ??= DateTime.now();
      _skeletonTimer?.cancel();
      _skeletonTimer = null;
      return;
    }
    if (_skeletonSince == null) return;
    // 估算结束：不足最短时长则补足，到点后收回光带
    final remain =
        _minSkeletonDuration - DateTime.now().difference(_skeletonSince!);
    if (remain <= Duration.zero) {
      _skeletonSince = null;
    } else {
      _skeletonTimer?.cancel();
      _skeletonTimer = Timer(remain, () {
        if (mounted) setState(() => _skeletonSince = null);
      });
    }
  }

  @override
  void dispose() {
    _skeletonTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final estimating = widget.estimating;
    final estimate = widget.estimate;
    // 展示层的「估算中」：含最短时长补足期
    final skeleton = _skeletonActive;

    // 始终渲染固定两行：估算中 / 未算出（ICO、估算失败）/ 已算出三种状态
    // 高度一致，避免预估条在出现与消失之间反复跳动
    final String detail;
    if (estimate == null) {
      // 设计稿 export.html 状态 A：选图后显示预估结果
      detail = '选图后显示预估结果';
    } else {
      final value = estimate;
      final String ratio;
      if (widget.sourceBytes > 0) {
        final delta = (value - widget.sourceBytes) / widget.sourceBytes;
        final percent = (delta.abs() * 100).round();
        ratio = delta <= 0 ? '压缩 $percent%' : '增大 $percent%';
      } else {
        ratio = '';
      }
      detail = [
        '源文件 ${formatBytes(widget.sourceBytes)}',
        if (ratio.isNotEmpty) ratio,
        // 采样外推在高压缩比的小图上误差最大，按 PRD 四.7 加注
        if (value < 50 * 1024) '小体积误差较大',
      ].join(' · ');
    }

    Widget valueText;
    if (skeleton || estimate == null) {
      // 估算中（含最短时长补足期）用骨架光带占位，避免闪烁
      valueText = skeleton
          ? const _EstimateSkeleton(width: 72, height: 16)
          : const Text(
              '—',
              style: TextStyle(
                color: AppTokens.ink3,
                fontWeight: FontWeight.w700,
              ),
            );
    } else {
      final to = estimate.toDouble();
      // TweenAnimationBuilder 在 end 变化时会从当前值续滚到新值；
      // begin 只在首次出现时生效（无旧值则不滚，直接落定）
      valueText = TweenAnimationBuilder<double>(
        tween: Tween(begin: (_prev ?? estimate).toDouble(), end: to),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => Text(
          '约 ${formatBytes(v.round())}',
          style: const TextStyle(
            fontSize: 15,
            color: AppTokens.brandDeep,
            fontWeight: FontWeight(730),
            fontFamily: AppTokens.monoFontFamily,
            fontFamilyFallback: AppTokens.monoFontFallback,
          ),
        ),
      );
    }
    if (!estimating && estimate != null) {
      _prev = estimate;
    }

    return DecoratedBox(
      decoration: _estimateDecoration,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Text(
                  '预估体积',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight(660),
                    color: AppTokens.ink1,
                  ),
                ),
                const Spacer(),
                // 固定高度：光带与文字行高不一致时避免切换期高度跳动
                SizedBox(height: 22, child: Center(child: valueText)),
              ],
            ),
            const SizedBox(height: AppTokens.spaceXs),
            // 详情行：光带直接盖在原位置上（纯淡入淡出，不做位移），
            // 离开时逐渐透明消失，避免上下滚动的观感
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, animation) =>
                  FadeTransition(opacity: animation, child: child),
              child: skeleton
                  ? const SizedBox(
                      height: 20,
                      width: double.infinity,
                      child: Center(
                        child: _EstimateSkeleton(
                          key: ValueKey('skeleton'),
                          width: double.infinity,
                          height: 14,
                        ),
                      ),
                    )
                  : SizedBox(
                      height: 20,
                      width: double.infinity,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          detail,
                          key: ValueKey(detail),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 文字流光扫过效果：高亮渐变横向循环滑动（骨架光带的实现基础）。
class _EstimateShimmer extends StatefulWidget {
  const _EstimateShimmer({required this.child});

  final Widget child;

  @override
  State<_EstimateShimmer> createState() => _EstimateShimmerState();
}

class _EstimateShimmerState extends State<_EstimateShimmer>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    if (!WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1200),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return widget.child;
    return AnimatedBuilder(
      animation: controller,
      child: widget.child,
      builder: (context, child) {
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            final dx = bounds.width * (controller.value * 2 - 1);
            return const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Colors.transparent, Colors.white, Colors.transparent],
              stops: [0.0, 0.5, 1.0],
            ).createShader(bounds.shift(Offset(dx, 0)));
          },
          child: child,
        );
      },
    );
  }
}

/// 骨架光带：估算中的占位条（浅色圆角条 + 流光扫过）。
class _EstimateSkeleton extends StatelessWidget {
  const _EstimateSkeleton({
    super.key,
    required this.width,
    required this.height,
  });

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return _EstimateShimmer(
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppTokens.ink3.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(height / 2),
        ),
      ),
    );
  }
}

/// 字节数的人类可读格式。
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

/// ICO 尺寸勾选区（PRD 一.4）：默认全选，超过原图较短边的尺寸置灰。
class _IcoSizeSection extends StatelessWidget {
  const _IcoSizeSection({
    required this.width,
    required this.height,
    required this.selected,
    required this.onToggle,
  });

  final int width;
  final int height;
  final Set<int> selected;
  final void Function(int option, bool on) onToggle;

  @override
  Widget build(BuildContext context) {
    final shortEdge = math.min(width, height);
    final available = defaultIcoSizes(width: width, height: height);
    final String note;
    if (available.isEmpty) {
      note = '原图较短边 $shortEdge px，小于最小图标尺寸 16px，无法生成';
    } else if (available.length < icoSizeOptions.length) {
      note = '原图较短边 $shortEdge px，大于该值的尺寸无法生成（已置灰）';
    } else {
      note = '每个尺寸独立重采样，打包为单个 .ico 文件';
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('图标尺寸', bottom: AppTokens.spaceSm),
          Wrap(
            spacing: AppTokens.spaceSm,
            runSpacing: AppTokens.spaceSm,
            children: [
              for (final option in icoSizeOptions)
                Tooltip(
                  message:
                      canRenderIcoSize(option, width: width, height: height)
                      ? '$option×$option'
                      : '原图小于该尺寸，无法生成',
                  child: AppChoiceChip(
                    label: '$option',
                    selected: selected.contains(option),
                    onSelected:
                        canRenderIcoSize(option, width: width, height: height)
                        ? (on) => onToggle(option, on)
                        : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppTokens.spaceSm),
          Text(note, style: Theme.of(context).textTheme.bodySmall),
          // 多尺寸 ICO 用看图软件打开通常只显示一张——那是查看器的行为，
          // 文件里确实写入了全部尺寸。不说明清楚会被当成导出失败。
          if (selected.isNotEmpty) ...[
            const SizedBox(height: AppTokens.spaceXs),
            Text(
              '看图软件打开 .ico 通常只显示其中一张，这是查看器的行为；'
              '文件内已写入 ${selected.length} 个尺寸。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// 导出文件卡（设计稿 .export-file）：44px 缩略图 + 文件名/格式尺寸体积 + 移除。
class _ExportFileTile extends StatelessWidget {
  const _ExportFileTile({
    required this.previewPng,
    required this.title,
    required this.subtitle,
    this.onRemove,
  });

  final Uint8List? previewPng;
  final String title;
  final String subtitle;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFDFEFE), Color(0xFFF1F5F7)],
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTokens.line),
        boxShadow: AppTokens.shadows,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppTokens.surface2,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                border: Border.all(color: const Color(0x3D2B8794)),
              ),
              child: previewPng == null
                  ? const LineDraw(
                      LineIcon.image,
                      size: 20,
                      color: AppTokens.ink4,
                    )
                  : Image.memory(
                      previewPng!,
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.medium,
                      gaplessPlayback: true,
                    ),
            ),
          ),
          const SizedBox(width: 10),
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
                    fontSize: 12.5,
                    fontWeight: FontWeight(620),
                    color: AppTokens.ink1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppTokens.ink3,
                    fontFamily: AppTokens.monoFontFamily,
                    fontFamilyFallback: AppTokens.monoFontFallback,
                  ),
                ),
              ],
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 8),
            IconButton(
              tooltip: '移除图片',
              onPressed: onRemove,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              icon: const LineDraw(
                LineIcon.close,
                size: 17,
                color: AppTokens.ink3,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 宽屏导出页左侧预览（设计稿 .pane-canvas .image-frame.preview）。
class _ExportPreview extends StatelessWidget {
  const _ExportPreview({required this.previewPng, required this.fit});

  final Uint8List previewPng;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final frame = exportPreviewFrameSize(context) ?? const Size(440, 587);
    return LayoutBuilder(
      builder: (context, constraints) {
        final aspect = frame.width / frame.height;
        final maxW = math.min(frame.width, constraints.maxWidth - 32);
        final maxH = math.min(frame.height, constraints.maxHeight - 32);
        if (maxW <= 0 || maxH <= 0) return const SizedBox.shrink();
        var w = maxW;
        var h = w / aspect;
        if (h > maxH) {
          h = maxH;
          w = h * aspect;
        }
        return Center(
          child: SizedBox(
            width: w,
            height: h,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppTokens.bgDeep,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x331E3C48),
                    blurRadius: 36,
                    offset: Offset(0, 16),
                  ),
                  BoxShadow(color: Color(0x2E2B6474), spreadRadius: 1),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                child: Image.memory(
                  previewPng,
                  fit: fit,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.onPick});

  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    // 设计稿：选图区 + 格式 chips + 参数卡 + 占位预估 + 导出按钮；
    // 控件一律按正常样式渲染（无禁用态），未选图时点按统一 toast 拦截。
    final wide = exportPreviewFrameSize(context) != null;
    final panelContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('输出格式'),
        PickBlockTap(
          child: AppChipGroup<String>(
            values: const ['JPEG', 'PNG', 'BMP', 'WebP', 'ICO', 'TIFF', 'GIF'],
            labelOf: (name) => name,
            selected: 'JPEG',
            dense: wide,
            onSelected: (_) {},
          ),
        ),
        const SizedBox(height: 13),
        // 参数卡（质量滑条 / 色度胶囊）未选图时统一 toast 拦截
        PickBlockTap(child: _EmptyParamsCard(dense: wide)),
        const SizedBox(height: 13),
        const _EstimatePlaceholder(),
      ],
    );
    final submit = PickBlockTap(
      child: GradientButton.icon(
        onPressed: () {},
        icon: const LineDraw(LineIcon.download, size: 18, color: Colors.white),
        label: const Text('导出 JPEG'),
      ),
    );
    if (wide) {
      return AppEditorLayout(
        canvas: Padding(
          padding: const EdgeInsets.all(AppTokens.spaceLg),
          child: AppPickEmpty(message: '选择一张图片转换格式', onTap: onPick),
        ),
        panel: AppPanel(child: panelContent),
        footer: AppPanelFooter(child: submit),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: const PageStorageKey<String>('export-empty-scroll'),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: AppPickEmpty(
                    message: '选择一张图片转换格式',
                    height: 104,
                    bordered: false,
                    onTap: onPick,
                  ),
                ),
                const SizedBox(height: 14),
                panelContent,
              ],
            ),
          ),
        ),
        AppPanelFooter(child: submit),
      ],
    );
  }
}

/// 空态参数卡：展示 JPEG 默认参数（质量 85 / 色度抽样 4:2:0），
/// 按正常样式渲染，点按由外层 PickBlockTap 统一 toast 拦截。
class _EmptyParamsCard extends StatelessWidget {
  const _EmptyParamsCard({this.dense = false});

  final bool dense;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppSliderField(
            label: '质量',
            value: 85,
            min: 1,
            max: 100,
            divisions: 99,
            valueText: '85',
          ),
          const Padding(
            padding: EdgeInsets.only(top: 10, bottom: 7),
            child: AppFieldLabel('色度抽样'),
          ),
          AppSegmented<String>(
            segments: const [
              (value: 'yuv420', label: '体积优先'),
              (value: 'yuv444', label: '保留色彩'),
            ],
            selected: 'yuv420',
            dense: dense,
          ),
          const SizedBox(height: AppTokens.spaceXs),
          const Text(
            '4:2:0 · 体积更小，网页与照片常用',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.55,
              color: AppTokens.ink3,
            ),
          ),
        ],
      ),
    );
  }
}

/// 空态预估占位（设计稿 .estimate：「—」+ 选图后显示预估结果）。
class _EstimatePlaceholder extends StatelessWidget {
  const _EstimatePlaceholder();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: _estimateDecoration,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '预估体积',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight(660),
                    color: AppTokens.ink1,
                  ),
                ),
                Spacer(),
                Text(
                  '—',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight(730),
                    color: AppTokens.brandDeep,
                    fontFamily: AppTokens.monoFontFamily,
                    fontFamilyFallback: AppTokens.monoFontFallback,
                  ),
                ),
              ],
            ),
            SizedBox(height: 5),
            Text(
              '选图后显示预估结果',
              style: TextStyle(
                fontSize: 11.5,
                color: AppTokens.ink3,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 预估卡样式（设计稿 .estimate：青→琥珀半透明渐变 + 青描边），空态与编辑态共用。
const Decoration _estimateDecoration = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x172B8794), Color(0x14D3902F)],
  ),
  borderRadius: BorderRadius.all(Radius.circular(AppTokens.radiusMd)),
  border: Border.fromBorderSide(BorderSide(color: Color(0x472B8794))),
);

class _BusyView extends StatelessWidget {
  const _BusyView({required this.state});

  final EditorState state;

  @override
  Widget build(BuildContext context) => AppBusyState(label: state.phase.label);
}

/// 导出完成态（导出页与裁剪导出页共用）。
class ExportDoneView extends StatelessWidget {
  const ExportDoneView({
    super.key,
    required this.savedPath,
    required this.onContinue,
    required this.onFinish,
  });

  final String? savedPath;
  final VoidCallback onContinue;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceXxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle_outline,
              size: 56,
              color: AppTokens.success,
            ),
            const SizedBox(height: AppTokens.spaceLg),
            const Text('导出完成'),
            if (savedPath != null) ...[
              const SizedBox(height: AppTokens.spaceSm),
              Text(
                displaySavedPath(savedPath),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: AppTokens.spaceXxl),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(
                  onPressed: onContinue,
                  child: const Text('继续编辑'),
                ),
                const SizedBox(width: AppTokens.spaceMd),
                GradientButton(
                  onPressed: onFinish,
                  expanded: false,
                  child: const Text('完成'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 导出失败态（PRD 九.2；导出页与裁剪导出页共用）。
class ExportFailureView extends StatelessWidget {
  const ExportFailureView({
    super.key,
    required this.state,
    required this.onRetryImport,
    required this.onRetryExport,
    required this.onBackToPanel,
  });

  final EditorState state;
  final VoidCallback onRetryImport;
  final VoidCallback onRetryExport;
  final VoidCallback onBackToPanel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final failure = state.failure;
    final isExportError = failure?.code.isExportError ?? false;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceXxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: scheme.error),
            const SizedBox(height: AppTokens.spaceLg),
            Text(
              failure?.code.code ?? AppErrorCode.corruptedFile.code,
              style: TextStyle(color: scheme.error),
            ),
            const SizedBox(height: AppTokens.spaceSm),
            Text(
              failure?.message ?? AppErrorCode.corruptedFile.userMessage,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppTokens.spaceXxl),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(
                  onPressed: isExportError ? onBackToPanel : onRetryImport,
                  child: Text(isExportError ? '返回修改' : '重新选择'),
                ),
                if (isExportError) ...[
                  const SizedBox(width: AppTokens.spaceMd),
                  GradientButton(
                    onPressed: onRetryExport,
                    expanded: false,
                    child: const Text('重试'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
