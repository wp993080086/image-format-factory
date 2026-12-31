import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/error/app_error.dart';
import '../../core/image/image_header_probe.dart';
import '../../core/image/resize_geometry.dart';
import '../../ui/app_tokens.dart';
import '../../ui/components.dart';
import '../../ui/line_icon.dart';
import '../../ui/responsive.dart';
import '../editor/editor_controller.dart';
import '../editor/editor_state.dart';

/// 尺寸与比例变换页（对应 PRD「三、尺寸与比例变换」）。
///
/// 宽高以**原图像素**输入，超出双上限时由模型钳制并提示（PRD 三.1）；
/// 预览按目标宽高比渲染，用 `BoxFit` 直接表达三种填充模式。
class ResizePage extends ConsumerWidget {
  const ResizePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorControllerProvider(EditorFeature.resize));
    void onPick() => ref
        .read(editorControllerProvider(EditorFeature.resize).notifier)
        .pickAndLoad();
    return Scaffold(
      appBar: AppAppBar(
        title: '尺寸与比例',
        height: appBarHeightOf(context),
        leading: const AppBackButton(),
      ),
      body: AppScreen(
        padding: EdgeInsets.zero,
        child: switch (state.stage) {
          EditorStage.empty => _EmptyView(onPick: onPick),
          EditorStage.detecting ||
          EditorStage.decoding => _BusyView(state: state),
          EditorStage.editable => _ResizeEditor(state: state),
          _ => _FailureView(state: state, onPick: onPick),
        },
      ),
    );
  }
}

class _ResizeEditor extends ConsumerStatefulWidget {
  const _ResizeEditor({required this.state});

  final EditorState state;

  @override
  ConsumerState<_ResizeEditor> createState() => _ResizeEditorState();
}

class _ResizeEditorState extends ConsumerState<_ResizeEditor> {
  final _widthCtrl = TextEditingController();
  final _heightCtrl = TextEditingController();
  final _widthFocus = FocusNode();
  final _heightFocus = FocusNode();

  /// 锁定原图宽高比：改一边自动算另一边。
  bool _lockRatio = true;

  /// 锁定用的宽高比，恒为原图比（裁剪不改变缩放基准，见导出「先裁后缩」）。
  double _ratio = 1;

  late ResizeMode _mode;
  late int _background;

  EditorController get _controller =>
      ref.read(editorControllerProvider(EditorFeature.resize).notifier);

  /// 缩放基准：裁剪生效后是选区尺寸，否则是原图尺寸。
  ///
  /// 导出管线「先裁后缩」，缩放作用在裁剪结果上，因此锁定比例、目标默认值
  /// 与放大上限都取这个尺寸，而不是导入时的原图尺寸。
  ImageDimensions get _baseSize => widget.state.resizeBase;

  /// 当前目标：优先取已生效的变换，否则与基准尺寸一致。
  ResizeTarget get _target =>
      widget.state.resize ??
      ResizeTarget(width: _baseSize.width, height: _baseSize.height);

  @override
  void initState() {
    super.initState();
    final size = _baseSize;
    _ratio = size.height == 0 ? 1 : size.width / size.height;
    _mode = widget.state.resize?.mode ?? ResizeMode.stretch;
    _background =
        widget.state.resize?.backgroundArgb ??
        ResizeTarget.transparentBackground;
    _syncFields(_target.width, _target.height);
  }

  @override
  void dispose() {
    _widthCtrl.dispose();
    _heightCtrl.dispose();
    _widthFocus.dispose();
    _heightFocus.dispose();
    super.dispose();
  }

  /// 同步输入框；[force] 用于提交后修正被钳制的值（此时焦点可能仍在框内）。
  void _syncFields(int width, int height, {bool force = false}) {
    if (force || !_widthFocus.hasFocus) _widthCtrl.text = '$width';
    if (force || !_heightFocus.hasFocus) _heightCtrl.text = '$height';
  }

  /// 提交输入：钳制后写回状态，并把输入框修正为实际生效值。
  void _apply() {
    final w = int.tryParse(_widthCtrl.text);
    final h = int.tryParse(_heightCtrl.text);
    if (w == null || h == null || w <= 0 || h <= 0) {
      final target = _target;
      _syncFields(target.width, target.height, force: true);
      return;
    }
    final clamp = _controller.updateResize(
      width: w,
      height: h,
      mode: _mode,
      backgroundArgb: _background,
    );
    if (clamp == null) return;
    // 钳制后立刻把输入框改成实际生效值，避免界面显示一个不会生效的数字
    _syncFields(clamp.width, clamp.height, force: true);
  }

  /// 改宽时按锁定比例联动高度；只在文本层联动，失焦时统一提交。
  void _onWidthChanged(String value) {
    final w = int.tryParse(value);
    if (!_lockRatio || w == null || w <= 0) return;
    final maxHeight = _baseSize.height * maxResizeUpscale;
    _heightCtrl.text = '${(w / _ratio).round().clamp(1, maxHeight)}';
  }

  void _onHeightChanged(String value) {
    final h = int.tryParse(value);
    if (!_lockRatio || h == null || h <= 0) return;
    final maxWidth = _baseSize.width * maxResizeUpscale;
    _widthCtrl.text = '${(h * _ratio).round().clamp(1, maxWidth)}';
  }

  void _toggleLock() {
    final next = !_lockRatio;
    setState(() => _lockRatio = next);
    // 打开锁定必须立刻把尺寸对齐到比例，否则输入框与预览都没有变化，
    // 用户会认为开关没生效（曾经的实现只在下次输入时才联动）。
    if (next) _alignToLockedRatio();
  }

  /// 以宽度为基准，把高度补成锁定比例并提交。
  void _alignToLockedRatio() {
    final w = int.tryParse(_widthCtrl.text);
    if (w == null || w <= 0) return;
    final maxHeight = _baseSize.height * maxResizeUpscale;
    _heightCtrl.text = '${(w / _ratio).round().clamp(1, maxHeight)}';
    _apply();
  }

  void _setMode(ResizeMode mode) {
    setState(() => _mode = mode);
    _apply();
  }

  void _setBackground(int argb) {
    setState(() => _background = argb);
    _apply();
  }

  void _goExport() {
    // 点按钮前可能仍有未提交的输入（移动端尤其如此）
    _apply();
    context.push('${AppRoutes.exportPanel}?from=resize');
  }

  @override
  Widget build(BuildContext context) {
    final target = _target;
    // 设计稿（resize.html 状态 B）：画布 + 工具面板 + 页脚；宽屏左右分栏
    return AppEditorLayout(
      canvas: _buildPreview(target),
      panel: _buildPanel(target),
      footer: _buildFooter(),
    );
  }

  Widget _buildPreview(ResizeTarget target) {
    final aspect = (target.width / target.height).clamp(0.05, 20.0);
    final maxBox = resizePreviewMaxSize(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // 设计稿 .image-frame：按形态限定最大预览框，目标比例在其中 contain 居中
        final maxW = math.min(maxBox.width, constraints.maxWidth - 32);
        final maxH = math.min(maxBox.height, constraints.maxHeight - 32);
        if (maxW <= 0 || maxH <= 0) return const SizedBox.shrink();
        var width = maxW;
        if (width / aspect > maxH) width = maxH * aspect;
        if (width > maxW) width = maxW;
        return Center(
          child: SizedBox(
            width: math.max(0, width),
            height: math.max(0, width / aspect),
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (target.isTransparent)
                    const CustomPaint(painter: _CheckerboardPainter())
                  else
                    ColoredBox(color: Color(target.backgroundArgb)),
                  _buildPreviewImage(target),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// 预览按裁剪后的画面渲染。
  ///
  /// 导出管线是「先裁后缩」：直接把整图塞进目标框，裁剪后看到的是被拉伸的
  /// 全图，画面与目标框比例对不上。这里先在目标框里排布「裁剪结果」，
  /// 再把整图相对它放大平移，几何与 `applyResize` 一致。
  Widget _buildPreviewImage(ResizeTarget target) {
    final bytes = widget.state.decoded!.previewPng;
    final crop = widget.state.hasCrop ? widget.state.crop?.toArea() : null;
    if (crop == null || crop.isEmpty) {
      return Image.memory(
        bytes,
        fit: switch (target.mode) {
          ResizeMode.stretch => BoxFit.fill,
          ResizeMode.cover => BoxFit.cover,
          ResizeMode.contain => BoxFit.contain,
        },
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
      );
    }
    final source = widget.state.decoded!.sourceSize;
    return LayoutBuilder(
      builder: (context, constraints) {
        final boxW = constraints.maxWidth;
        final boxH = constraints.maxHeight;
        // 裁剪结果铺进目标框的缩放系数：拉伸按两轴分别算，另两种等比。
        final uniform = target.mode == ResizeMode.cover
            ? math.max(boxW / crop.width, boxH / crop.height)
            : math.min(boxW / crop.width, boxH / crop.height);
        final scaleX = target.mode == ResizeMode.stretch
            ? boxW / crop.width
            : uniform;
        final scaleY = target.mode == ResizeMode.stretch
            ? boxH / crop.height
            : uniform;
        final contentW = crop.width * scaleX;
        final contentH = crop.height * scaleY;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: (boxW - contentW) / 2,
              top: (boxH - contentH) / 2,
              width: contentW,
              height: contentH,
              child: ClipRect(
                child: Stack(
                  children: [
                    Positioned(
                      left: -crop.x * scaleX,
                      top: -crop.y * scaleY,
                      width: source.width * scaleX,
                      height: source.height * scaleY,
                      child: Image.memory(
                        bytes,
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.medium,
                        gaplessPlayback: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildPanel(ResizeTarget target) {
    final base = _baseSize;
    final cropped = widget.state.hasCrop;
    // 提示按「当前目标是否触顶」推导，而不是记录一次钳制事件：
    // 提交会被失焦与回车各触发一次，事件式的提示会在第二次合法提交时被清掉。
    final atEdgeLimit =
        target.width >= base.width * maxResizeUpscale ||
        target.height >= base.height * maxResizeUpscale;
    final atPixelLimit = target.width * target.height >= maxResizePixels;
    final hints = <String>[
      if (atEdgeLimit) '已达单边放大上限（$maxResizeUpscale 倍）',
      if (atPixelLimit) '已达总像素上限（${maxResizePixels ~/ 10000} 万）',
      if (target.width > base.width || target.height > base.height)
        '目标尺寸大于${cropped ? '裁剪尺寸' : '原图'}，属于放大，画质会变软',
    ];

    return AppPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSegmented<ResizeMode>(
            segments: [
              for (final mode in ResizeMode.values)
                (value: mode, label: mode.label),
            ],
            selected: _mode,
            onChanged: _setMode,
            bordered: true,
            dense: true,
          ),
          const SizedBox(height: 11),
          Text(
            _mode.description,
            style: const TextStyle(
              fontSize: 11.5,
              height: 1.5,
              color: AppTokens.ink3,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AppTextField(
                  label: '宽（px）',
                  labelOutside: true,
                  controller: _widthCtrl,
                  focusNode: _widthFocus,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: _onWidthChanged,
                  onSubmitted: (_) => _apply(),
                  onUnfocused: _apply,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppTokens.spaceSm),
                child: Text(
                  '×',
                  style: TextStyle(fontSize: 13, color: AppTokens.ink4),
                ),
              ),
              Expanded(
                child: AppTextField(
                  label: '高（px）',
                  labelOutside: true,
                  controller: _heightCtrl,
                  focusNode: _heightFocus,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: _onHeightChanged,
                  onSubmitted: (_) => _apply(),
                  onUnfocused: _apply,
                ),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              Tooltip(
                message: _lockRatio ? '已锁定宽高比' : '锁定宽高比',
                child: IconButton(
                  onPressed: _toggleLock,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 34,
                    height: 34,
                  ),
                  icon: LineDraw(
                    LineIcon.link,
                    size: 22,
                    color: _lockRatio ? AppTokens.brandPrimary : AppTokens.ink2,
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              Tooltip(
                message: cropped ? '还原为裁剪尺寸' : '还原原始尺寸',
                child: IconButton(
                  onPressed: () {
                    _controller.resetResize();
                    _syncFields(base.width, base.height, force: true);
                  },
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 34,
                    height: 34,
                  ),
                  icon: const LineDraw(
                    LineIcon.reset,
                    size: 22,
                    color: AppTokens.ink2,
                  ),
                ),
              ),
            ],
          ),
          if (_mode == ResizeMode.contain) ...[
            const SizedBox(height: AppTokens.spaceSm),
            Wrap(
              spacing: AppTokens.spaceSm,
              runSpacing: AppTokens.spaceSm,
              children: [
                for (final entry in resizeBackgrounds.entries)
                  AppChoiceChip(
                    label: entry.key,
                    selected:
                        _background ==
                        (entry.value ?? ResizeTarget.transparentBackground),
                    onSelected: (_) => _setBackground(
                      entry.value ?? ResizeTarget.transparentBackground,
                    ),
                  ),
              ],
            ),
          ],
          for (final hint in hints)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.spaceXs),
              child: Text(
                hint,
                style: const TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: AppTokens.danger,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 页脚（设计稿 .shot-footer）：重选 + 导出，重选有二次确认。
  Widget _buildFooter() {
    return AppFooterBar(
      onReselect: () => _confirmReselect(),
      onExport: _goExport,
    );
  }

  /// 重选二次确认（设计稿 confirm-dialog）：确认后清空当前会话回到空态。
  Future<void> _confirmReselect() async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '重新选择图片？',
      message: '当前已选图片与编辑内容将被清除',
      confirmLabel: '确定重选',
    );
    if (confirmed && mounted) _controller.reset();
  }
}

/// 透明区域的棋盘格底，避免用户误以为是白色留白。
class _CheckerboardPainter extends CustomPainter {
  const _CheckerboardPainter();

  static const _cell = 10.0;
  static const _light = AppTokens.surface1;
  static const _dark = AppTokens.surface3;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _light);
    final paint = Paint()..color = _dark;
    final cols = (size.width / _cell).ceil();
    final rows = (size.height / _cell).ceil();
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        if ((x + y).isEven) continue;
        canvas.drawRect(
          Rect.fromLTWH(x * _cell, y * _cell, _cell, _cell),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerboardPainter old) => false;
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.onPick});

  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    // 设计稿（resize.html 状态 A）：画布居中正方形虚线选图框 + 参数面板 + 导出。
    // 面板控件一律按正常样式渲染（无禁用态），未选图时点按统一 toast 拦截。
    return AppEditorLayout(
      canvas: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceLg),
        child: AppPickEmpty(message: '选择一张图片调整尺寸', onTap: onPick),
      ),
      panel: const PickBlockTap(child: _DisabledPanel()),
      footer: PickBlockTap(child: AppFooterBar(onExport: () {})),
    );
  }
}

/// 空态面板：控件按正常样式渲染，点按由外层 PickBlockTap 统一 toast 拦截。
class _DisabledPanel extends StatelessWidget {
  const _DisabledPanel();

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSegmented<ResizeMode>(
            segments: [
              for (final mode in ResizeMode.values)
                (value: mode, label: mode.label),
            ],
            selected: ResizeMode.stretch,
            bordered: true,
            dense: true,
          ),
          const SizedBox(height: 11),
          const Text(
            '不保持比例，强制拉伸填满目标尺寸',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.5,
              color: AppTokens.ink3,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Expanded(
                child: AppTextField(
                  label: '宽（px）',
                  labelOutside: true,
                  initialValue: '0',
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppTokens.spaceSm),
                child: Text(
                  '×',
                  style: TextStyle(fontSize: 13, color: AppTokens.ink4),
                ),
              ),
              const Expanded(
                child: AppTextField(
                  label: '高（px）',
                  labelOutside: true,
                  initialValue: '0',
                ),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              IconButton(
                onPressed: () {},
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 34,
                  height: 34,
                ),
                icon: const LineDraw(
                  LineIcon.link,
                  size: 22,
                  color: AppTokens.ink2,
                ),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              IconButton(
                onPressed: () {},
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 34,
                  height: 34,
                ),
                icon: const LineDraw(
                  LineIcon.reset,
                  size: 22,
                  color: AppTokens.ink2,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BusyView extends StatelessWidget {
  const _BusyView({required this.state});

  final EditorState state;

  @override
  Widget build(BuildContext context) => AppBusyState(label: state.phase.label);
}

class _FailureView extends StatelessWidget {
  const _FailureView({required this.state, required this.onPick});

  final EditorState state;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final failure = state.failure;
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
            GradientButton(
              onPressed: onPick,
              expanded: false,
              child: const Text('重新选择'),
            ),
          ],
        ),
      ),
    );
  }
}
