import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../core/image/encode_service.dart';
import '../../core/image/ico_packer.dart';
import '../../core/image/image_format.dart';
import '../../core/image/image_header_probe.dart';
import '../editor/editor_controller.dart';
import '../editor/editor_state.dart';

/// 导出参数状态（PRD 九.4）。
///
/// 按 [EditorFeature] 隔离存于 [exportParamsProvider]，面板与失败态
/// 「重试」共享同一份，页面卸载后参数保留（与编辑会话生命周期一致）。
class ExportParamsState {
  const ExportParamsState({
    this.chosenFormat,
    this.quality = 85,
    this.jpegChroma = JpegChromaOption.yuv420,
    this.pngLevel = 6,
    this.pngPalette = false,
    this.exportAnimation = false,
    this.icoSizes = const {},
    this.estimate,
    this.estimating = false,
  });

  /// 用户显式选择的格式；null 表示跟随源格式（PRD 九.4）。
  final ImageFormat? chosenFormat;

  /// JPG 质量，默认 85（PRD 九.4）；WebP 共用同一语义。
  final int quality;

  /// JPG 色度抽样，默认 4:2:0（PRD 五.1）。
  final JpegChromaOption jpegChroma;

  /// PNG 压缩级别，默认 6（PRD 九.4）。
  final int pngLevel;

  /// PNG 调色板压缩（PNG8），默认关（PRD 五.2）。
  final bool pngPalette;

  /// GIF 动图导出：仅动图源 + GIF 目标时显示，默认关（保持静态首帧行为）。
  final bool exportAnimation;

  /// ICO 勾选的尺寸；空集表示尚未选择，按全部可用尺寸处理。
  final Set<int> icoSizes;

  /// 预估输出体积（字节）；null 表示未算出或该格式不预估（ICO）。
  final int? estimate;
  final bool estimating;

  ExportParamsState copyWith({
    ImageFormat? chosenFormat,
    int? quality,
    JpegChromaOption? jpegChroma,
    int? pngLevel,
    bool? pngPalette,
    bool? exportAnimation,
    Set<int>? icoSizes,
    int? estimate,
    bool? estimating,
    bool clearEstimate = false,
  }) {
    return ExportParamsState(
      chosenFormat: chosenFormat ?? this.chosenFormat,
      quality: quality ?? this.quality,
      jpegChroma: jpegChroma ?? this.jpegChroma,
      pngLevel: pngLevel ?? this.pngLevel,
      pngPalette: pngPalette ?? this.pngPalette,
      exportAnimation: exportAnimation ?? this.exportAnimation,
      icoSizes: icoSizes ?? this.icoSizes,
      estimate: clearEstimate ? null : (estimate ?? this.estimate),
      estimating: estimating ?? this.estimating,
    );
  }
}

/// 导出参数控制器：格式 / 质量 / 预估 / 导出动作的唯一出口。
///
/// 参数独立于编辑会话存储，导出失败进入失败态后「重试」仍能拿到
/// 用户此前调好的参数（面板此刻已卸载）。
class ExportParamsController extends Notifier<ExportParamsState> {
  ExportParamsController(this.feature);

  /// 绑定的编辑会话。
  final EditorFeature feature;

  Timer? _estimateTimer;

  @override
  ExportParamsState build() {
    ref.onDispose(() => _estimateTimer?.cancel());
    return const ExportParamsState();
  }

  void setFormat(ImageFormat format) {
    state = state.copyWith(chosenFormat: format);
    scheduleEstimate();
  }

  // 拖动中只更新状态；预估由 onChangeEnd 触发（scheduleEstimate），避免拖动连算
  void setQuality(int quality) {
    state = state.copyWith(quality: quality.clamp(1, 100));
  }

  void setJpegChroma(JpegChromaOption value) {
    state = state.copyWith(jpegChroma: value);
    scheduleEstimate();
  }

  void setPngLevel(int level) {
    state = state.copyWith(pngLevel: level.clamp(0, 9));
  }

  void setPngPalette(bool value) {
    state = state.copyWith(pngPalette: value);
    scheduleEstimate();
  }

  void setExportAnimation(bool value) {
    state = state.copyWith(exportAnimation: value);
  }

  void toggleIcoSize(int size, bool on, Set<int> effective) {
    // 至少保留一个尺寸（PRD 一.4）
    if (!on && effective.length <= 1) return;
    final next = {...effective};
    if (on) {
      next.add(size);
    } else {
      next.remove(size);
    }
    state = state.copyWith(icoSizes: next);
  }

  /// 参数变化后延迟 300ms 再算，避免拖动滑块时连续编码（PRD 四.7）。
  void scheduleEstimate() {
    _estimateTimer?.cancel();
    _estimateTimer = Timer(const Duration(milliseconds: 300), runEstimate);
  }

  Future<void> runEstimate() async {
    final editor = ref.read(editorControllerProvider(feature));
    final decoded = editor.decoded;
    if (decoded == null) return;
    final target = effectiveExportFormat(state, editor, _allowed);
    if (target == ImageFormat.ico) {
      state = state.copyWith(clearEstimate: true, estimating: false);
      return;
    }
    state = state.copyWith(estimating: true);
    try {
      final bytes = await ref
          .read(encodeServiceProvider)
          .estimate(
            EstimateRequest(
              previewPng: decoded.previewPng,
              outputSize: outputSize(editor),
              format: target,
              quality: state.quality,
              jpegChroma: state.jpegChroma,
              pngLevel: state.pngLevel,
              pngPalette: state.pngPalette,
              blur: editor.blur,
            ),
          );
      state = state.copyWith(estimate: bytes, estimating: false);
    } catch (_) {
      // 预估失败不影响导出，静默隐藏即可
      state = state.copyWith(estimating: false);
    }
  }

  /// 按当前参数发起导出；无可生成尺寸的 ICO 直接忽略（PRD 一.4）。
  void startExport() {
    final editor = ref.read(editorControllerProvider(feature));
    final decoded = editor.decoded;
    final target = effectiveExportFormat(state, editor, _allowed);
    final icoSizes = target == ImageFormat.ico && decoded != null
        ? (effectiveIcoSizes(
            decoded.sourceSize.width,
            decoded.sourceSize.height,
            state.icoSizes,
          ).toList()..sort())
        : const <int>[];
    if (target == ImageFormat.ico && icoSizes.isEmpty) return;
    ref
        .read(editorControllerProvider(feature).notifier)
        .export(
          format: target,
          quality: state.quality,
          icoSizes: icoSizes,
          jpegChroma: state.jpegChroma,
          pngLevel: state.pngLevel,
          pngPalette: state.pngPalette,
          exportAnimation: state.exportAnimation,
        );
  }

  /// 本端可导出的格式：端能力矩阵 ∩ 编码服务实际支持。
  List<ImageFormat> get _allowed =>
      EncodeService.exportableFormats
          .where(ref.read(capabilitiesProvider).canExport)
          .toList();
}

/// 导出参数会话：按功能页隔离，同一功能页跨页保留（与会话生命周期一致）。
final exportParamsProvider =
    NotifierProvider.family<ExportParamsController, ExportParamsState,
        EditorFeature>((feature) => ExportParamsController(feature));

/// 生效格式：用户选择 > 源格式 > PNG 回退（PRD 九.4）。
ImageFormat effectiveExportFormat(
  ExportParamsState params,
  EditorState editor,
  List<ImageFormat> allowed,
) {
  final chosen = params.chosenFormat;
  if (chosen != null && allowed.contains(chosen)) return chosen;
  final source = editor.imported?.format;
  if (source != null && allowed.contains(source)) return source;
  return ImageFormat.png;
}

/// 最终输出的像素尺寸：缩放优先，其次裁剪，最后原图（PRD 四.7）。
ImageDimensions outputSize(EditorState state) {
  final decoded = state.decoded;
  if (decoded == null) return const ImageDimensions(0, 0);
  if (state.hasResize) {
    return ImageDimensions(state.resize!.width, state.resize!.height);
  }
  if (state.hasCrop) {
    final area = state.crop!.toArea();
    return ImageDimensions(area.width, area.height);
  }
  return decoded.sourceSize;
}

/// ICO 当前生效的尺寸：可用尺寸 ∩ 用户勾选。
///
/// 交集为空有两种情况：首次进入（未勾选）、换源后原图变小使原有勾选全部
/// 失效。两者都回落到全部可用尺寸，避免导出 0 个图标。
Set<int> effectiveIcoSizes(int width, int height, Set<int> selected) {
  final available = defaultIcoSizes(width: width, height: height);
  final picked = available.where(selected.contains).toSet();
  return picked.isEmpty ? available.toSet() : picked;
}
