import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/shortcuts.dart';
import '../../core/error/app_error.dart';
import '../../core/image/crop_selection.dart';
import '../../core/image/image_header_probe.dart';
import '../../ui/app_tokens.dart';
import '../../ui/components.dart';
import '../../ui/line_icon.dart';
import '../../ui/responsive.dart';
import '../editor/editor_controller.dart';
import '../editor/editor_state.dart';

/// 裁剪页（对应 PRD「二、裁剪功能」）。
///
/// 选区定义在**原图坐标系**（PRD 二.5），视图缩放/平移只影响显示；
/// 导出时把整数选区交给编码服务，在全分辨率位图上直接拷贝像素。
class CropPage extends ConsumerWidget {
  const CropPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorControllerProvider(EditorFeature.crop));
    void onPick() => ref
        .read(editorControllerProvider(EditorFeature.crop).notifier)
        .pickAndLoad();
    return Scaffold(
      appBar: AppAppBar(
        title: '裁剪',
        height: appBarHeightOf(context),
        leading: AppBackButton(onPressed: context.pop),
      ),
      body: AppScreen(
        padding: EdgeInsets.zero,
        child: switch (state.stage) {
          EditorStage.empty => _EmptyView(onPick: onPick),
          EditorStage.detecting ||
          EditorStage.decoding => _BusyView(state: state),
          EditorStage.editable => _CropEditor(state: state),
          _ => _FailureView(state: state, onPick: onPick),
        },
      ),
    );
  }
}

/// 画布上的手势归属。
enum _DragMode {
  /// 无（手势未落在任何可拖区域）。
  none,

  /// 视图缩放/平移：框固定，框内与框外拖动都移动图片。
  view,

  /// 拖拽手柄：调整固定框大小。
  resize,
}

/// 可编辑态：画布 + 参数面板。
class _CropEditor extends ConsumerStatefulWidget {
  const _CropEditor({required this.state});

  final EditorState state;

  @override
  ConsumerState<_CropEditor> createState() => _CropEditorState();
}

class _CropEditorState extends ConsumerState<_CropEditor> {
  static const _maxScale = 8.0;

  /// 手柄命中半径（屏幕像素），触控与鼠标取同一值。
  static const _handleHitRadius = 16.0;

  /// 画布四周留白：图片不贴边，边缘手柄也更容易点到。
  static const _canvasPadding = AppTokens.spaceLg;

  /// 视图缩放与平移。
  double _scale = 1;
  Offset _offset = Offset.zero;

  /// 固定裁剪框在画布坐标系里的尺寸；始终居中，不随图片缩放。
  Size _frameSize = Size.zero;
  bool _frameInitialized = false;

  /// 最近一次布局得到的画布尺寸，供手势/键盘换算使用。
  Size _box = Size.zero;
  Size _lastLayoutBox = Size.zero;

  /// 图片显示框上限（设计稿 .image-frame，按形态区分）；未知时暂不限制。
  Size _frameLimit = Size.infinite;

  _DragMode _mode = _DragMode.none;
  CropHandle? _handle;
  Offset _startLocal = Offset.zero;
  double _startScale = 1;
  Offset _startOffset = Offset.zero;

  /// 拖拽开始时的框尺寸：resize 每帧都基于它加上「从起点起的累计位移」，
  /// 不能在已经变过的 _frameSize 上继续叠加，否则框会越拖越快地暴涨。
  Size _startFrameSize = Size.zero;
  Offset? _zoomAnchor;

  final _widthCtrl = TextEditingController();
  final _heightCtrl = TextEditingController();
  final _widthFocus = FocusNode();
  final _heightFocus = FocusNode();

  /// 画布焦点：Tab 可移入，移入后方向键微调选区（PRD 九.6）。
  final _canvasFocus = FocusNode(debugLabel: 'cropCanvas');

  EditorController get _controller =>
      ref.read(editorControllerProvider(EditorFeature.crop).notifier);

  ImageDimensions get _sourceSize => widget.state.decoded!.sourceSize;

  /// 当前生效的比例：圆形强制 1:1（PRD 二.2）。
  double? get _lockedRatio => widget.state.cropShape == CropShape.circle
      ? 1.0
      : widget.state.cropAspect.ratio;

  @override
  void initState() {
    super.initState();
    final selection = widget.state.crop;
    if (selection != null) _syncSizeFields(selection);
  }

  @override
  void dispose() {
    _widthCtrl.dispose();
    _heightCtrl.dispose();
    _widthFocus.dispose();
    _heightFocus.dispose();
    _canvasFocus.dispose();
    super.dispose();
  }

  /// 把选区尺寸同步到输入框；正在编辑的框不覆盖，避免光标被夺。
  void _syncSizeFields(CropSelection selection) {
    final area = selection.toArea();
    if (!_widthFocus.hasFocus && _widthCtrl.text != '${area.width}') {
      _widthCtrl.text = '${area.width}';
    }
    if (!_heightFocus.hasFocus && _heightCtrl.text != '${area.height}') {
      _heightCtrl.text = '${area.height}';
    }
  }

  /// 读取并钳制输入框：1 ~ 原图对应边，空值按 1 处理。
  /// 同时把钳制结果写回文本，避免界面留着不可能生效的超限值。
  int _clampedField(TextEditingController controller, int max) {
    final value = (int.tryParse(controller.text) ?? 1).clamp(1, max);
    final text = '$value';
    if (controller.text != text) controller.text = text;
    return value;
  }

  /// 当前缩放下，固定框最多能覆盖多少原图像素。
  int get _maxSourceWidth => math.max(1, (_sourceSize.width / _scale).round());

  int get _maxSourceHeight =>
      math.max(1, (_sourceSize.height / _scale).round());

  /// 提交目标尺寸：输入的是原图像素，换算成固定框在画布上的尺寸。
  void _applyTargetSize() {
    if (_box.isEmpty) return;
    final w = _clampedField(_widthCtrl, _maxSourceWidth);
    final h = _clampedField(_heightCtrl, _maxSourceHeight);
    final area = widget.state.crop?.toArea();
    if (area != null && area.width == w && area.height == h) return;
    final fit = _fitSize(_sourceSize, _box);
    _frameSize = Size(
      (w * fit.width / _sourceSize.width * _scale).clamp(12.0, fit.width),
      (h * fit.height / _sourceSize.height * _scale).clamp(12.0, fit.height),
    );
    _commitFrame(_box);
    setState(() {});
  }

  /// 比例锁定时宽高联动，只改文本，固定框在提交时统一应用。
  void _onWidthChanged(String value) {
    final ratio = _lockedRatio;
    final parsed = int.tryParse(value);
    if (ratio == null || parsed == null || parsed <= 0) return;
    final w = parsed.clamp(1, _maxSourceWidth);
    _heightCtrl.text = '${(w / ratio).round().clamp(1, _maxSourceHeight)}';
  }

  void _onHeightChanged(String value) {
    final ratio = _lockedRatio;
    final parsed = int.tryParse(value);
    if (ratio == null || parsed == null || parsed <= 0) return;
    final h = parsed.clamp(1, _maxSourceHeight);
    _widthCtrl.text = '${(h * ratio).round().clamp(1, _maxSourceWidth)}';
  }

  // ---------- 视图变换 ----------

  /// 围绕容器中心缩放、再整体平移的变换矩阵。
  Matrix4 _viewMatrix(Size box) {
    final center = Offset(box.width / 2, box.height / 2);
    return Matrix4.translationValues(_offset.dx, _offset.dy, 0)
      ..multiply(Matrix4.translationValues(center.dx, center.dy, 0))
      ..multiply(Matrix4.diagonal3Values(_scale, _scale, 1))
      ..multiply(Matrix4.translationValues(-center.dx, -center.dy, 0));
  }

  /// 屏幕坐标 → 画布坐标（未应用视图变换的坐标系）。
  Offset _toCanvas(Offset local, Size box) =>
      MatrixUtils.transformPoint(Matrix4.inverted(_viewMatrix(box)), local);

  /// 图片可用区域：外层容器扣掉四周留白，并限制在形态图片框内。
  Size _imageBox(Size outer) {
    final w = math.min(outer.width - 2 * _canvasPadding, _frameLimit.width);
    final h = math.min(outer.height - 2 * _canvasPadding, _frameLimit.height);
    return Size(w > 0 ? w : 0, h > 0 ? h : 0);
  }

  /// 图片可用区域相对外层容器的偏移（正常即 padding）。
  Offset _imageOrigin(Size outer) => Offset(
    (outer.width - _imageBox(outer).width) / 2,
    (outer.height - _imageBox(outer).height) / 2,
  );

  /// 图片按 contain 适配「扣除留白后的区域」后的显示尺寸。
  Size _fitSize(ImageDimensions source, Size outer) {
    final box = _imageBox(outer);
    if (box.isEmpty) return Size.zero;
    final imageAspect = source.width / source.height;
    final boxAspect = box.width / box.height;
    if (imageAspect > boxAspect) {
      return Size(box.width, box.width / imageAspect);
    }
    return Size(box.height * imageAspect, box.height);
  }

  /// 图片以 contain 放在内缩区域里时的左上角。
  Offset _imageDisplayOrigin(Size outer) {
    final imageBox = _imageBox(outer);
    final fit = _fitSize(_sourceSize, outer);
    final origin = _imageOrigin(outer);
    return Offset(
      origin.dx + (imageBox.width - fit.width) / 2,
      origin.dy + (imageBox.height - fit.height) / 2,
    );
  }

  /// 钳制视图平移：固定框内始终有图，不会出现空白边。
  ///
  /// 固定框模型下不需要让图片盖满整个画布，只要盖住框即可：
  /// - 未缩放且框等于图片可视范围时，偏移只能是 0；
  /// - 缩小框或放大图片后，图片可在框允许的范围内自由平移。
  Offset _clampOffset(Size outer, double scale, Offset value) {
    final fit = _fitSize(_sourceSize, outer);
    if (fit.isEmpty) return Offset.zero;
    final frame = _frameRect(outer);
    final displayOrigin = _imageDisplayOrigin(outer);
    final center = Offset(outer.width / 2, outer.height / 2);
    final scaledLeft = center.dx + (displayOrigin.dx - center.dx) * scale;
    final scaledRight =
        center.dx + (displayOrigin.dx + fit.width - center.dx) * scale;
    final scaledTop = center.dy + (displayOrigin.dy - center.dy) * scale;
    final scaledBottom =
        center.dy + (displayOrigin.dy + fit.height - center.dy) * scale;
    // 图片右/下边界不能退到框右/下以内，左/上边界不能越进框左/上以内。
    final minDx = frame.right - scaledRight;
    final maxDx = frame.left - scaledLeft;
    final minDy = frame.bottom - scaledBottom;
    final maxDy = frame.top - scaledTop;
    return Offset(
      minDx <= maxDx ? value.dx.clamp(minDx, maxDx) : (minDx + maxDx) / 2,
      minDy <= maxDy ? value.dy.clamp(minDy, maxDy) : (minDy + maxDy) / 2,
    );
  }

  /// 固定框最大不能超过 scale=1 时图片的可视范围，保证任何缩放下都有图可裁。
  Size _maxFrameSize(Size box) => _fitSize(_sourceSize, box);

  /// 固定框在画布坐标系中的矩形：始终居中于内缩区域。
  Rect _frameRect(Size box) {
    final fit = _maxFrameSize(box);
    final w = _frameSize.width.clamp(12.0, fit.width);
    final h = _frameSize.height.clamp(12.0, fit.height);
    final center = Offset(box.width / 2, box.height / 2);
    return Rect.fromCenter(center: center, width: w, height: h);
  }

  /// 用固定框反推原图选区：框不动，图片在其下方缩放/平移。
  CropSelection _cropFromFrame(Size box) {
    final source = _sourceSize;
    final fit = _fitSize(source, box);
    if (fit.isEmpty) return CropSelection.full(source);
    final frame = _frameRect(box);
    final inverse = Matrix4.inverted(_viewMatrix(box));
    final topLeft = MatrixUtils.transformPoint(inverse, frame.topLeft);
    final bottomRight = MatrixUtils.transformPoint(inverse, frame.bottomRight);
    final origin = _imageDisplayOrigin(box);
    final left = (topLeft.dx - origin.dx) * source.width / fit.width;
    final top = (topLeft.dy - origin.dy) * source.height / fit.height;
    final right = (bottomRight.dx - origin.dx) * source.width / fit.width;
    final bottom = (bottomRight.dy - origin.dy) * source.height / fit.height;
    final l = left.clamp(0.0, source.width.toDouble());
    final t = top.clamp(0.0, source.height.toDouble());
    final r = right.clamp(l, source.width.toDouble());
    final b = bottom.clamp(t, source.height.toDouble());
    return CropSelection(
      left: l,
      top: t,
      width: math.max(1.0, r - l),
      height: math.max(1.0, b - t),
    );
  }

  /// 把固定框反推出的选区写回全局状态，导出/尺寸页沿用同一份数据。
  void _commitFrame(Size box) {
    if (box.isEmpty) return;
    final next = _cropFromFrame(box);
    if (next != widget.state.crop) _controller.updateCrop(next);
  }

  /// 切换比例/形状时，保持框面积不变并适配新比例。
  void _applyFrameRatio(double? ratio, Size box) {
    if (ratio == null || box.isEmpty) return;
    final fit = _maxFrameSize(box);
    final area = _frameSize.width * _frameSize.height;
    var w = math.sqrt(area * ratio);
    var h = w / ratio;
    final shrink = math.min(fit.width / w, fit.height / h);
    if (shrink < 1) {
      w *= shrink;
      h *= shrink;
    }
    _frameSize = Size(math.max(12.0, w), math.max(12.0, h));
    _commitFrame(box);
    setState(() {});
  }

  /// 还原：框回到图片可视范围（比例锁定时按比例取最大内接尺寸，圆形保持正圆），
  /// 视图复位为适配。
  void _resetCropAndFrame() {
    _scale = 1;
    _offset = Offset.zero;
    if (!_box.isEmpty) {
      final fit = _maxFrameSize(_box);
      final ratio = _lockedRatio;
      if (ratio != null) {
        final w = math.min(fit.width, fit.height * ratio);
        _frameSize = Size(w, w / ratio);
      } else {
        _frameSize = fit;
      }
      _commitFrame(_box);
    }
    setState(() {});
  }

  /// 拖拽手柄调整固定框尺寸；框中心始终不动。
  ///
  /// delta 是「当前手指位置 - 起始手指位置」的累计位移，必须基于
  /// 起始框尺寸计算；若基于已被上一帧改写的 _frameSize，位移会被
  /// 每帧重复累加，表现为框暴涨、完全不跟手。
  void _resizeFrame(CropHandle handle, Offset delta, Size box) {
    final fit = _maxFrameSize(box);
    var w = _startFrameSize.width + 2 * handle.dx * delta.dx;
    var h = _startFrameSize.height + 2 * handle.dy * delta.dy;
    final ratio = _lockedRatio;
    if (ratio != null) {
      if (handle.dx != 0) {
        h = w / ratio;
      } else {
        w = h * ratio;
      }
    }
    w = math.max(12.0, w);
    h = math.max(12.0, h);
    final shrink = math.min(fit.width / w, fit.height / h);
    if (shrink < 1) {
      w *= shrink;
      h *= shrink;
    }
    _frameSize = Size(w, h);
    _commitFrame(box);
    setState(() {});
  }

  /// 命中测试：只有手柄会改框；框内与框外拖动都平移图片。
  ({_DragMode mode, CropHandle? handle}) _hitTest(Offset local, Size box) {
    final rect = _frameRect(box);
    for (final entry in _handlePositions(
      rect,
      widget.state.cropShape,
    ).entries) {
      if ((local - entry.value).distance <= _handleHitRadius) {
        return (mode: _DragMode.resize, handle: entry.key);
      }
    }
    return (mode: _DragMode.view, handle: null);
  }

  // ---------- 手势 ----------

  void _onScaleStart(ScaleStartDetails d, Size box) {
    // 点一下画布就把键盘焦点收回来，否则改过尺寸输入框后方向键会失灵
    if (!_canvasFocus.hasFocus) _canvasFocus.requestFocus();
    _startScale = _scale;
    _startOffset = _offset;
    _startLocal = d.localFocalPoint;
    _startFrameSize = _frameSize;
    if (d.pointerCount >= 2) {
      _mode = _DragMode.view;
      _zoomAnchor = _toCanvas(d.localFocalPoint, box);
      return;
    }
    // 双指抬起变单指时手势会重新 start，必须清掉旧锚点，
    // 否则后续单指拖动会用过期锚点算出一次跳变
    _zoomAnchor = null;
    final hit = _hitTest(d.localFocalPoint, box);
    _mode = hit.mode;
    _handle = hit.handle;
  }

  void _onScaleUpdate(ScaleUpdateDetails d, Size box) {
    if (d.pointerCount >= 2 && _zoomAnchor != null) {
      _applyZoom(d, box);
      return;
    }
    switch (_mode) {
      case _DragMode.resize:
        final handle = _handle;
        if (handle == null) return;
        _resizeFrame(handle, d.localFocalPoint - _startLocal, box);
      case _DragMode.view:
        if (_zoomAnchor != null) {
          _applyZoom(d, box);
        } else {
          setState(() {
            _offset = _clampOffset(
              box,
              _scale,
              _startOffset + (d.localFocalPoint - _startLocal),
            );
          });
          _commitFrame(box);
        }
      case _DragMode.none:
        break;
    }
  }

  /// 以双指/滚轮落点为锚点缩放，保证锚点下的画布内容不漂移。
  void _applyZoom(ScaleUpdateDetails d, Size box) {
    final anchor = _zoomAnchor;
    if (anchor == null) return;
    final newScale = (_startScale * d.scale).clamp(1.0, _maxScale);
    final center = Offset(box.width / 2, box.height / 2);
    final local = d.localFocalPoint;
    setState(() {
      _scale = newScale;
      _offset = _clampOffset(
        box,
        newScale,
        Offset(
          local.dx - center.dx - (anchor.dx - center.dx) * newScale,
          local.dy - center.dy - (anchor.dy - center.dy) * newScale,
        ),
      );
    });
    _commitFrame(box);
  }

  void _onScaleEnd(ScaleEndDetails d) {
    _mode = _DragMode.none;
    _handle = null;
    _zoomAnchor = null;
  }

  /// 滚轮缩放（桌面端），以指针位置为锚点。
  void _onPointerSignal(PointerSignalEvent event, Size box) {
    if (event is! PointerScrollEvent) return;
    final factor = event.scrollDelta.dy > 0 ? 0.9 : 1.1;
    final newScale = (_scale * factor).clamp(1.0, _maxScale);
    final anchor = _toCanvas(event.localPosition, box);
    final center = Offset(box.width / 2, box.height / 2);
    final local = event.localPosition;
    setState(() {
      _scale = newScale;
      _offset = _clampOffset(
        box,
        newScale,
        Offset(
          local.dx - center.dx - (anchor.dx - center.dx) * newScale,
          local.dy - center.dy - (anchor.dy - center.dy) * newScale,
        ),
      );
    });
    _commitFrame(box);
  }

  void _resetView() {
    _scale = 1;
    _offset = Offset.zero;
    if (!_box.isEmpty) _commitFrame(_box);
    setState(() {});
  }

  /// 画布键盘操作（PRD 九.6）：
  /// 方向键把图片在固定框下移动 1 原图像素，Shift 为 10px；
  /// Ctrl/Cmd+0 缩放至适配。框本身不随方向键移动。
  KeyEventResult _onCanvasKey(FocusNode node, KeyEvent event) {
    if (!isKeyPress(event)) return KeyEventResult.ignored;
    // 尺寸输入框聚焦时方向键归输入框（光标移动），不抢
    if (_widthFocus.hasFocus || _heightFocus.hasFocus) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (isCommandPressed &&
        (key == LogicalKeyboardKey.digit0 ||
            key == LogicalKeyboardKey.numpad0)) {
      _resetView();
      return KeyEventResult.handled;
    }
    final selection = widget.state.crop;
    if (selection == null) return KeyEventResult.ignored;
    final step = HardwareKeyboard.instance.isShiftPressed ? 10.0 : 1.0;
    final double dx;
    final double dy;
    if (key == LogicalKeyboardKey.arrowLeft) {
      dx = -step;
      dy = 0;
    } else if (key == LogicalKeyboardKey.arrowRight) {
      dx = step;
      dy = 0;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      dx = 0;
      dy = -step;
    } else if (key == LogicalKeyboardKey.arrowDown) {
      dx = 0;
      dy = step;
    } else {
      return KeyEventResult.ignored;
    }
    final fit = _fitSize(_sourceSize, _box);
    if (fit.isEmpty) return KeyEventResult.handled;
    // 框固定，方向键等价于反向移动图片；换算回原图 1px 对应的画布距离。
    final pan = Offset(
      -dx * fit.width / _sourceSize.width * _scale,
      -dy * fit.height / _sourceSize.height * _scale,
    );
    setState(() {
      _offset = _clampOffset(_box, _scale, _offset + pan);
    });
    _commitFrame(_box);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final selection = widget.state.crop;
    if (selection == null) return const SizedBox.shrink();

    // 选区被外部（输入框、比例切换）改动后同步尺寸输入框。
    // Riverpod 3 要求监听必须在 build 中注册，框架会随 element 自动清理。
    ref.listen(editorControllerProvider(EditorFeature.crop), (previous, next) {
      final crop = next.crop;
      if (crop != null) _syncSizeFields(crop);
    });

    // 设计稿（crop.html 状态 B）：画布全宽 + 白色工具面板 + 页底色页脚；
    // 折叠展开 / 宽屏改为左右分栏
    return AppEditorLayout(
      canvas: _buildCanvas(selection),
      panel: _buildPanel(selection),
      footer: _buildFooter(selection),
    );
  }

  Widget _buildCanvas(CropSelection selection) {
    final source = _sourceSize;
    return LayoutBuilder(
      builder: (context, constraints) {
        final box = Size(constraints.maxWidth, constraints.maxHeight);
        if (box.isEmpty) return const SizedBox.shrink();
        final theme = Theme.of(context);
        _frameLimit = resizePreviewMaxSize(context);
        _box = box;
        final fit = _fitSize(source, box);
        final imageBox = _imageBox(box);
        final origin = _imageDisplayOrigin(box);
        final area = selection.toArea();
        if (!fit.isEmpty) {
          if (!_frameInitialized) {
            _frameSize = fit;
            _frameInitialized = true;
          } else if (_lastLayoutBox != Size.zero &&
              (_lastLayoutBox.width - box.width).abs() > 24) {
            // 折叠态切换导致画布尺寸变化：按已保存的原图选区重算固定框，
            // 保持选区语义与编辑状态，视图复位。
            _scale = 1;
            _offset = Offset.zero;
            _frameSize = Size(
              (selection.width * fit.width / source.width).clamp(
                12.0,
                fit.width,
              ),
              (selection.height * fit.height / source.height).clamp(
                12.0,
                fit.height,
              ),
            );
          }
          _lastLayoutBox = box;
        }
        final frame = _frameRect(box);
        // 压暗只作用于图片自身（选区外的图片部分），画布背景保持纯白
        final imageRect = MatrixUtils.transformRect(
          _viewMatrix(box),
          Rect.fromLTWH(origin.dx, origin.dy, fit.width, fit.height),
        );
        return Focus(
          key: const ValueKey('cropCanvas'),
          focusNode: _canvasFocus,
          autofocus: true,
          onKeyEvent: _onCanvasKey,
          // 无障碍：画布本身无文字，靠 label / value 让读屏用户知道当前选区
          child: Semantics(
            container: true,
            label: '裁剪画布',
            value:
                '选区左上角 x ${area.x}, y ${area.y}，宽 ${area.width}，高 ${area.height}',
            hint: '方向键在固定框下移动图片，按住 Shift 每次 10 像素',
            child: Listener(
              onPointerSignal: (e) => _onPointerSignal(e, box),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: (d) => _onScaleStart(d, box),
                onScaleUpdate: (d) => _onScaleUpdate(d, box),
                onScaleEnd: _onScaleEnd,
                child: ClipRect(
                  // 只裁到内缩区域：留白保持干净，放大后的图片不会盖住留白。
                  // 用 ClipRect 而非 ClipPath，避免拖拽时每帧额外创建裁剪图层。
                  clipper: _InnerRectClipper(
                    Rect.fromLTWH(
                      origin.dx,
                      origin.dy,
                      imageBox.width,
                      imageBox.height,
                    ),
                  ),
                  child: Stack(
                    children: [
                      Transform(
                        transform: _viewMatrix(box),
                        child: Stack(
                          children: [
                            Positioned(
                              left: origin.dx,
                              top: origin.dy,
                              width: fit.width,
                              height: fit.height,
                              child: Image.memory(
                                widget.state.decoded!.previewPng,
                                fit: BoxFit.fill,
                                filterQuality: FilterQuality.medium,
                                gaplessPlayback: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // 固定框不参与图片变换，所以只会保持屏幕尺寸。
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _SelectionPainter(
                              frame: frame,
                              imageRect: imageRect,
                              shape: widget.state.cropShape,
                            ),
                          ),
                        ),
                      ),
                      if (_scale > 1.01)
                        Positioned(
                          // 离开画布边缘，避免手指贴边误触，也不压住角落手柄。
                          right: AppTokens.spaceXl,
                          bottom: AppTokens.spaceXl,
                          child: Tooltip(
                            message: '还原视图（Ctrl+0）',
                            child: Semantics(
                              button: true,
                              label: '还原',
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: const Color(0x4DFFFFFF),
                                  borderRadius: BorderRadius.circular(
                                    AppTokens.radiusPill,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppTokens.radiusPill,
                                  ),
                                  child: BackdropFilter(
                                    filter: ui.ImageFilter.blur(
                                      sigmaX: 12,
                                      sigmaY: 12,
                                    ),
                                    child: Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        onTap: _resetView,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: AppTokens.spaceMd,
                                            vertical: AppTokens.spaceSm,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.fit_screen_outlined,
                                                size: 16,
                                                color: AppTokens.brandPrimary,
                                              ),
                                              const SizedBox(
                                                width: AppTokens.spaceXs,
                                              ),
                                              Text(
                                                '还原',
                                                style: theme
                                                    .textTheme
                                                    .labelMedium
                                                    ?.copyWith(
                                                      color: AppTokens
                                                          .brandPrimary,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 工具面板（设计稿 .stack-panel / .panel-scroll）：形状 seg + 比例 chips + 选区输入行。
  Widget _buildPanel(CropSelection selection) {
    final state = widget.state;
    final wide = isWideEditorLayout(context);

    return AppPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: wide ? double.infinity : 150,
            child: AppSegmented<CropShape>(
              segments: [
                for (final shape in CropShape.values)
                  (value: shape, label: shape.label),
              ],
              selected: state.cropShape,
              dense: true,
              onChanged: (shape) {
                _controller.updateCropShape(shape);
                _applyFrameRatio(
                  shape == CropShape.circle ? 1.0 : state.cropAspect.ratio,
                  _box,
                );
              },
              bordered: true,
            ),
          ),
          const SizedBox(height: 11),
          _AspectChips(
            selected: state.cropAspect,
            isEnabled: (aspect) => aspect.allowedFor(state.cropShape),
            onSelected: (aspect) {
              _controller.updateCropAspect(aspect);
              _applyFrameRatio(aspect.ratio, _box);
            },
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AppTextField(
                  label: '选区宽度',
                  labelOutside: true,
                  controller: _widthCtrl,
                  focusNode: _widthFocus,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: _onWidthChanged,
                  onSubmitted: (_) => _applyTargetSize(),
                  onUnfocused: _applyTargetSize,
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
                  label: '选区高度',
                  labelOutside: true,
                  controller: _heightCtrl,
                  focusNode: _heightFocus,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: _onHeightChanged,
                  onSubmitted: (_) => _applyTargetSize(),
                  onUnfocused: _applyTargetSize,
                ),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              Tooltip(
                message: '还原为整图',
                child: IconButton(
                  onPressed: _resetCropAndFrame,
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
        ],
      ),
    );
  }

  /// 页脚（设计稿 .shot-footer）：重选 + 导出，重选有二次确认。
  Widget _buildFooter(CropSelection selection) {
    return AppFooterBar(
      onReselect: () => _confirmReselect(),
      onExport: () => context.push('${AppRoutes.exportPanel}?from=crop'),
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

/// 比例 chips：阔直板单行横向滑动，宽屏分栏改为换行全展示（设计稿 .chips）。
class _AspectChips extends StatelessWidget {
  const _AspectChips({
    required this.selected,
    required this.onSelected,
    this.isEnabled,
  });

  final CropAspect selected;
  final ValueChanged<CropAspect> onSelected;
  final bool Function(CropAspect)? isEnabled;

  @override
  Widget build(BuildContext context) {
    final wide = isWideEditorLayout(context);
    Widget chip(CropAspect aspect) => _AspectChip(
      aspect: aspect,
      selected: selected == aspect,
      enabled: isEnabled?.call(aspect) ?? true,
      onTap: () => onSelected(aspect),
    );
    if (wide) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final a in CropAspect.values) chip(a)],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.hardEdge,
        padding: const EdgeInsets.only(top: 2, right: 7, bottom: 7),
        child: Row(
          children: [
            for (final a in CropAspect.values)
              Padding(padding: const EdgeInsets.only(right: 7), child: chip(a)),
          ],
        ),
      ),
    );
  }
}

/// 比例预设按钮；圆形下非 1:1 置灰（PRD 二.2 合法性矩阵）。
class _AspectChip extends StatelessWidget {
  const _AspectChip({
    required this.aspect,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final CropAspect aspect;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final chip = AppChoiceChip(
      label: aspect.label,
      dense: true,
      selected: selected,
      onSelected: enabled ? (_) => onTap() : null,
    );
    return enabled ? chip : Tooltip(message: '圆形选区仅支持 1:1', child: chip);
  }
}

/// 手柄在原图区域的落点；圆形只保留四角（不能单独拉边）。
Map<CropHandle, Offset> _handlePositions(Rect rect, CropShape shape) {
  if (shape == CropShape.circle) {
    return {
      CropHandle.topLeft: rect.topLeft,
      CropHandle.topRight: rect.topRight,
      CropHandle.bottomRight: rect.bottomRight,
      CropHandle.bottomLeft: rect.bottomLeft,
    };
  }
  return {
    CropHandle.topLeft: rect.topLeft,
    CropHandle.top: Offset(rect.center.dx, rect.top),
    CropHandle.topRight: rect.topRight,
    CropHandle.right: Offset(rect.right, rect.center.dy),
    CropHandle.bottomRight: rect.bottomRight,
    CropHandle.bottom: Offset(rect.center.dx, rect.bottom),
    CropHandle.bottomLeft: rect.bottomLeft,
    CropHandle.left: Offset(rect.left, rect.center.dy),
  };
}

/// 把变换后的图片裁到内缩区域，避免越界盖住四周留白。
/// 用矩形裁剪器即可，比 ClipPath 少一层 offscreen layer。
class _InnerRectClipper extends CustomClipper<Rect> {
  const _InnerRectClipper(this.rect);

  final Rect rect;

  @override
  Rect getClip(Size size) => rect;

  @override
  bool shouldReclip(_InnerRectClipper oldClipper) => oldClipper.rect != rect;
}

/// 固定框绘制：图片区域内、选区外压暗（画布背景不压暗）、边框、8 个手柄。
/// 框在画布坐标系里，不随图片变换，因此线宽与手柄半径恒定。
class _SelectionPainter extends CustomPainter {
  const _SelectionPainter({
    required this.frame,
    required this.imageRect,
    required this.shape,
  });

  final Rect frame;

  /// 图片当前显示矩形（已含视图变换），压暗只画在它上面。
  final Rect imageRect;

  final CropShape shape;

  @override
  void paint(Canvas canvas, Size size) {
    final shapePath = shape == CropShape.circle
        ? (Path()..addOval(frame))
        : (Path()..addRect(frame));
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(imageRect),
      shapePath,
    );
    canvas.drawPath(outside, Paint()..color = const Color(0x42000000));

    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.95);
    if (shape == CropShape.circle) {
      canvas.drawOval(frame, border);
    } else {
      canvas.drawRect(frame, border);
    }

    // 手柄：白底 + 3px 品牌青描边圆点（设计稿 .crop-handle 14px）
    const radius = 7.0;
    final fill = Paint()..color = Colors.white;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = AppTokens.brandCyan;
    for (final point in _handlePositions(frame, shape).values) {
      canvas.drawCircle(point, radius, fill);
      canvas.drawCircle(point, radius, edge);
    }
  }

  @override
  bool shouldRepaint(_SelectionPainter old) =>
      old.frame != frame || old.imageRect != imageRect || old.shape != shape;
}

/// 空态（设计稿 crop.html 状态 A）：画布居中正方形虚线选图框 + 参数面板 + 导出。
/// 面板控件一律按正常样式渲染（无禁用态），未选图时点按统一 toast 拦截。
class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.onPick});

  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return AppEditorLayout(
      canvas: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceLg),
        child: AppPickEmpty(message: '选择一张图片开始裁剪', onTap: onPick),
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
    final wide = isWideEditorLayout(context);
    return AppPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: wide ? double.infinity : 150,
            child: AppSegmented<CropShape>(
              segments: [
                for (final shape in CropShape.values)
                  (value: shape, label: shape.label),
              ],
              selected: CropShape.rectangle,
              bordered: true,
              dense: true,
            ),
          ),
          const SizedBox(height: 11),
          _AspectChips(selected: CropAspect.free, onSelected: (_) {}),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Expanded(
                child: AppTextField(
                  label: '选区宽度',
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
                  label: '选区高度',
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

/// 「中」态：探测/解码进度（PRD 九.3 三段进度）。
class _BusyView extends StatelessWidget {
  const _BusyView({required this.state});

  final EditorState state;

  @override
  Widget build(BuildContext context) => AppBusyState(label: state.phase.label);
}

/// 失败态：错误码 + 文案 + 重新选择（PRD 九.2）。
class _FailureView extends StatelessWidget {
  const _FailureView({required this.state, required this.onPick});

  final EditorState state;
  final VoidCallback onPick;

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
            GradientButton(
              onPressed: onPick,
              expanded: false,
              child: Text(isExportError ? '返回' : '重新选择'),
            ),
          ],
        ),
      ),
    );
  }
}
