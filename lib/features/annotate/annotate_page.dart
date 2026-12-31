import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;

import '../../app/router.dart';
import '../../core/image/annotation.dart';
import '../../core/image/cjk_text.dart';
import '../../core/image/image_header_probe.dart';
import '../../ui/app_tokens.dart';
import '../../ui/components.dart';
import '../../ui/line_icon.dart';
import '../../ui/responsive.dart';
import '../editor/editor_controller.dart';
import '../editor/editor_state.dart';

/// 标注页专用编辑会话（数据隔离，设计规范 08 节）。
EditorFeature get _annotateFeature => EditorFeature.annotate;

/// 马赛克格子三挡（小 / 中 / 大）：以 360 逻辑像素屏宽为基准折算到原图像素，
/// 保证不同分辨率图片上看到的格子大小一致；中挡即落块默认值。
const _mosaicCellScreens = <double>[6, 10, 16];
const _mosaicRefWidth = 360.0;

List<int> _mosaicBlockLevels(int sourceWidth) => [
  for (final cell in _mosaicCellScreens)
    math.max(2, (sourceWidth * cell / _mosaicRefWidth).round()),
];

int _nearestMosaicLevel(int block, List<int> levels) {
  var best = 0;
  for (var i = 1; i < levels.length; i++) {
    if ((levels[i] - block).abs() < (levels[best] - block).abs()) best = i;
  }
  return best;
}

/// 标注页（PRD v0.6 / M3）：在图片上叠加八类标注，支持拖动定位与手柄调整。
///
/// 标注存**原图坐标系**（与裁剪一致），视图缩放/平移只影响显示；
/// 导出时由 [EditorController] 映射到裁剪+缩放后的输出坐标再合成。
class AnnotatePage extends ConsumerWidget {
  const AnnotatePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorControllerProvider(_annotateFeature));
    void onPick() => ref
        .read(editorControllerProvider(_annotateFeature).notifier)
        .pickAndLoad();
    return Scaffold(
      // 键盘弹出时不压缩画布，否则图片会跟着重新适配、比例位置全变；
      // 文字编辑弹窗自身会按 viewInsets 上移，不受这里影响。
      resizeToAvoidBottomInset: false,
      appBar: AppAppBar(
        title: '标注',
        height: appBarHeightOf(context),
        leading: AppBackButton(onPressed: context.pop),
        actions: [
          AppBarActionButton(
            tooltip: '上一步 (Ctrl+Z)',
            icon: LineIcon.undo,
            onPressed:
                ref
                    .read(editorControllerProvider(_annotateFeature).notifier)
                    .canUndo
                ? ref
                      .read(editorControllerProvider(_annotateFeature).notifier)
                      .undo
                : null,
          ),
          AppBarActionButton(
            tooltip: '下一步 (Ctrl+Shift+Z)',
            icon: LineIcon.redo,
            onPressed:
                ref
                    .read(editorControllerProvider(_annotateFeature).notifier)
                    .canRedo
                ? ref
                      .read(editorControllerProvider(_annotateFeature).notifier)
                      .redo
                : null,
          ),
          AppBarActionButton(
            tooltip: '删除',
            icon: LineIcon.trash,
            onPressed: state.selectedAnnotation == null
                ? null
                : () => ref
                      .read(editorControllerProvider(_annotateFeature).notifier)
                      .removeAnnotation(state.selectedAnnotation!),
          ),
          AppBarActionButton(
            tooltip: '清空',
            icon: LineIcon.clear,
            onPressed: state.annotations.isEmpty
                ? null
                : () => ref
                      .read(editorControllerProvider(_annotateFeature).notifier)
                      .clearAnnotations(),
          ),
        ],
      ),
      body: AppScreen(
        padding: EdgeInsets.zero,
        child: switch (state.stage) {
          EditorStage.empty => _EmptyView(onPick: onPick),
          EditorStage.detecting ||
          EditorStage.decoding => AppBusyState(label: state.phase.label),
          EditorStage.editable => _AnnotateEditor(
            key: ValueKey(
              'anno-${state.decoded!.sourceSize.width}x${state.decoded!.sourceSize.height}',
            ),
            state: state,
          ),
          _ => Center(child: Text(state.failure?.message ?? '出错了，请重新选图')),
        },
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({required this.onPick});
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    // 设计稿（annotate.html 状态 A）：画布居中正方形虚线选图框 + 工具面板 + 导出。
    // 面板控件一律按正常样式渲染（无禁用态），未选图时点按统一 toast 拦截。
    return AppEditorLayout(
      canvas: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceLg),
        child: AppPickEmpty(message: '选择一张图片开始标注', onTap: onPick),
      ),
      panel: const PickBlockTap(child: _DisabledPanel()),
      footer: PickBlockTap(child: AppFooterBar(onExport: () {})),
    );
  }
}

/// 标注工具 chips：阔直板单行横向滑动，宽屏分栏换行全展示（设计稿 .chips）。
class _AnnotateToolChips extends StatelessWidget {
  const _AnnotateToolChips({required this.selected, required this.onSelected});

  final _Tool? selected;
  final void Function(_Tool tool, bool selected) onSelected;

  @override
  Widget build(BuildContext context) {
    final wide = isWideEditorLayout(context);
    Widget chip(_Tool tool) => AppChoiceChip(
      label: tool.label,
      icon: tool.icon,
      dense: true,
      selected: selected == tool,
      onSelected: (on) => onSelected(tool, on),
    );
    final tools = _Tool.values.where((t) => t != _Tool.select).toList();
    if (wide) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final tool in tools) chip(tool)],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.hardEdge,
        padding: const EdgeInsets.only(top: 2, right: 6, bottom: 7),
        child: Row(
          children: [
            for (final tool in tools)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: chip(tool),
              ),
          ],
        ),
      ),
    );
  }
}

/// 视图适配条（设计稿 .annotate-tools）：
/// 宽屏缩放提示在上方、分段占满面板内容宽；阔直板单行横向排布。
class _AnnotateViewBar extends StatelessWidget {
  const _AnnotateViewBar({
    required this.selected,
    required this.hint,
    this.onChanged,
  });

  final _FitMode selected;
  final String hint;
  final ValueChanged<_FitMode>? onChanged;

  static const _label = Text(
    '视图',
    style: TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight(580),
      color: AppTokens.ink2,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final wide = isWideEditorLayout(context);
    final segmented = AppSegmented<_FitMode>(
      segments: [for (final m in _FitMode.values) (value: m, label: m.label)],
      selected: selected,
      onChanged: onChanged,
      dense: true,
    );
    if (wide) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              hint,
              style: const TextStyle(
                fontSize: 11,
                height: 1.4,
                color: AppTokens.ink4,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                _label,
                const SizedBox(width: 9),
                Expanded(child: segmented),
              ],
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          _label,
          const SizedBox(width: 9),
          SizedBox(width: 118, child: segmented),
          const Spacer(),
          Text(
            hint,
            style: const TextStyle(fontSize: 11, color: AppTokens.ink4),
          ),
        ],
      ),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AnnotateToolChips(selected: null, onSelected: (_, _) {}),
          const _AnnotateViewBar(selected: _FitMode.contain, hint: '双指/滚轮缩放'),
          const SizedBox(height: 10),
          Row(
            children: [
              const LineDraw(
                LineIcon.mosaicDots,
                size: 16,
                color: AppTokens.ink2,
              ),
              const SizedBox(width: AppTokens.spaceSm),
              const Text(
                '整图模糊',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight(580),
                  color: AppTokens.ink2,
                ),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              Expanded(
                child: AppInlineSlider(
                  value: 0,
                  min: 0,
                  max: 100,
                  onChanged: (_) {},
                ),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              const SizedBox(
                width: 24,
                child: Text(
                  '关',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTokens.brandCyan,
                    fontFamily: AppTokens.monoFontFamily,
                    fontFamilyFallback: AppTokens.monoFontFallback,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 工具类型：select 为选择/调整，其余为新建标注。
enum _Tool {
  select(LineIcon.rectangle, '选择'),
  text(LineIcon.text, '文字'),
  line(LineIcon.line, '直线'),
  arrow(LineIcon.arrow, '箭头'),
  rectangle(LineIcon.rectangle, '矩形'),
  circle(LineIcon.circle, '圆形'),
  ellipse(LineIcon.ellipse, '椭圆'),
  brush(LineIcon.mosaicDots, '涂抹打码'),
  // v0.7 点按放码：两个预设马赛克块，单击即放（纯手动，不做任何识别）。
  avatarBlock(LineIcon.avatar, '头像块'),
  nicknameBar(LineIcon.nickname, '昵称条');

  const _Tool(this.icon, this.label);
  final LineIcon icon;
  final String label;

  AnnotationType? get annotationType => switch (this) {
    _Tool.text => AnnotationType.text,
    _Tool.line => AnnotationType.line,
    _Tool.arrow => AnnotationType.arrow,
    _Tool.rectangle => AnnotationType.rectangle,
    _Tool.circle => AnnotationType.circle,
    _Tool.ellipse => AnnotationType.ellipse,
    _Tool.brush => AnnotationType.brush,
    // 点按放码落到普通马赛克标注，完全复用选中/手柄/撤销/导出/批量管线
    _Tool.avatarBlock => AnnotationType.mosaic,
    _Tool.nicknameBar => AnnotationType.mosaic,
    _Tool.select => null,
  };

  /// 点按放码的默认块尺寸（**屏幕逻辑像素**，非原图像素）。
  /// 落块时按当前视图缩放反算成原图坐标，保证屏幕上看到的始终是这么大——
  /// 高分辨率图片缩到屏幕后，若按原图像素放块会小到只剩几个像素（真机反馈）。
  Size? get tapPresetSize => switch (this) {
    _Tool.avatarBlock => const Size(48, 48),
    _Tool.nicknameBar => const Size(70, 28),
    _ => null,
  };
}

/// 拖拽模式。
enum _Mode { none, view, move, handle, create }

/// 文字输入对话框的返回值。
/// 字号不在这里选：放置后由四角手柄等比缩放（拖角同时改字号，避免两套尺寸）。
class _TextInput {
  const _TextInput(this.text, this.colorArgb);
  final String text;
  final int colorArgb;
}

/// 可选标注颜色：文字弹窗与属性条共用，避免两处列表漂移。
const _kAnnotationColors = <int>[
  0xFFFF0000,
  0xFF00C853,
  0xFF2962FF,
  0xFFFFC400,
  0xFFFFFFFF,
  0xFF000000,
];

/// 颜色色块：选中项用主题色描边，白色块也有浅边框才看得见。
class _ColorSwatches extends StatelessWidget {
  const _ColorSwatches({required this.selected, required this.onChanged});

  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppTokens.spaceMd,
      runSpacing: AppTokens.spaceMd,
      children: [
        for (final argb in _kAnnotationColors)
          GestureDetector(
            onTap: () => onChanged(argb),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: Color(argb),
                shape: BoxShape.circle,
                border: Border.all(
                  color: argb == selected
                      ? AppTokens.brandCyan
                      : AppTokens.line,
                  width: argb == selected ? 3 : 1,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 视图适配模式（长图关键：contain 会把长图缩成一条，改按宽度铺满后可上下拖动）。
enum _FitMode {
  contain(Icons.aspect_ratio, '适应'),
  width(Icons.height, '宽');

  const _FitMode(this.icon, this.label);
  final IconData icon;
  final String label;
}

/// 手柄方位（框类 4 角、线类 2 端、圆/椭圆 4 极点）。
enum _Handle { tl, tr, bl, br, start, end, top, bottom, left, right }

class _AnnotateEditor extends ConsumerStatefulWidget {
  const _AnnotateEditor({super.key, required this.state});

  final EditorState state;

  @override
  ConsumerState<_AnnotateEditor> createState() => _AnnotateEditorState();
}

class _AnnotateEditorState extends ConsumerState<_AnnotateEditor> {
  static const _maxScale = 8.0;
  static const _handleHitRadius = 18.0;

  _Tool _tool = _Tool.select;
  _Mode _mode = _Mode.none;
  _Handle? _handle;

  /// 轻点文字候选：命中文字本体时记录，出现真实位移即清除。
  /// 用来在 end 时区分"轻点改内容"与"拖动定位"，同时避免空撤销。
  int? _textTapCandidate;

  double _scale = 1;
  Offset _offset = Offset.zero;
  Offset _startLocal = Offset.zero;
  Offset? _zoomAnchor;
  double _startScale = 1;
  Offset _startOffset = Offset.zero;

  /// 视图适配：长图（高/宽 ≥ 1.5）默认按宽度铺满，否则整体适应。
  /// 切换会重置缩放与平移，避免旧视图参数把新图拖到视口外。
  late _FitMode _fitMode;

  /// 预览图像素：马赛克预览按块中心取色，保证取色来自真实底图。
  img.Image? _previewPixels;

  @override
  void initState() {
    super.initState();
    final s = widget.state.decoded!.sourceSize;
    _fitMode = s.height >= s.width * 1.5 ? _FitMode.width : _FitMode.contain;
    final bytes = widget.state.decoded?.previewPng;
    if (bytes != null) _previewPixels = img.decodeImage(bytes);
  }

  void _setFitMode(_FitMode mode) => setState(() {
    _fitMode = mode;
    _scale = 1;
    _offset = Offset.zero;
  });

  /// 拖拽期间的原图坐标快照。
  Offset _startOrigin = Offset.zero;
  Annotation? _startAnnotation;
  int? _draftIndex;

  /// 新建标注草稿（原图坐标）。
  Annotation? _draft;

  final _canvasFocus = FocusNode(debugLabel: 'annotateCanvas');

  EditorController get _controller =>
      ref.read(editorControllerProvider(_annotateFeature).notifier);

  ImageDimensions get _source => widget.state.decoded!.sourceSize;
  List<Annotation> get _annotations => widget.state.annotations;
  int? get _selected => widget.state.selectedAnnotation;

  @override
  void dispose() {
    _canvasFocus.dispose();
    super.dispose();
  }

  // ---------- 坐标换算（复用 crop_page 模式） ----------

  Matrix4 _viewMatrix(Size box) {
    final c = Offset(box.width / 2, box.height / 2);
    return Matrix4.translationValues(_offset.dx, _offset.dy, 0)
      ..multiply(Matrix4.translationValues(c.dx, c.dy, 0))
      ..multiply(Matrix4.diagonal3Values(_scale, _scale, 1))
      ..multiply(Matrix4.translationValues(-c.dx, -c.dy, 0));
  }

  Offset _toCanvas(Offset local, Size box) =>
      MatrixUtils.transformPoint(Matrix4.inverted(_viewMatrix(box)), local);

  /// 适应模式下的图片显示尺寸。
  /// - contain：整图塞进视口（普通图默认，长图会缩成细条）。
  /// - width：按视口宽度铺满，高度按比例放大后可超出视口，上下拖动查看（长图默认）。
  Size _fitSize(Size box) {
    final ia = _source.width / _source.height;
    final ba = box.width / box.height;
    if (_fitMode == _FitMode.width) {
      return Size(box.width, box.width / ia);
    }
    return ia > ba
        ? Size(box.width, box.width / ia)
        : Size(box.height * ia, box.height);
  }

  /// 图片左上角在画布坐标系的位置。
  /// 宽度模式下图比视口高，顶边对齐（dy=0）而非居中，保证从顶部开始看长图。
  Offset _origin(Size box) {
    final fit = _fitSize(box);
    final dx = (box.width - fit.width) / 2;
    final dy = fit.height > box.height ? 0.0 : (box.height - fit.height) / 2;
    return Offset(dx, dy);
  }

  Offset _toOrigin(Offset local, Size box) {
    final canvas = _toCanvas(local, box);
    final fit = _fitSize(box);
    final org = _origin(box);
    return Offset(
      (canvas.dx - org.dx) * _source.width / fit.width,
      (canvas.dy - org.dy) * _source.height / fit.height,
    );
  }

  /// 把原图坐标钳进图片范围：落笔/拖动时端点就留在图内，
  /// 而不是画完再靠 clampToBounds 整体平移（视觉上像被截断）。
  Offset _boundOrigin(Offset p) => Offset(
    p.dx.round().clamp(0, _source.width).toDouble(),
    p.dy.round().clamp(0, _source.height).toDouble(),
  );

  Rect _originRect(Annotation a) {
    if (a.type == AnnotationType.brush && a.points.length >= 2) {
      var minX = a.points[0], maxX = a.points[0];
      var minY = a.points[1], maxY = a.points[1];
      for (var i = 2; i < a.points.length; i += 2) {
        minX = math.min(minX, a.points[i]);
        maxX = math.max(maxX, a.points[i]);
        minY = math.min(minY, a.points[i + 1]);
        maxY = math.max(maxY, a.points[i + 1]);
      }
      final r = a.brushRadius;
      return Rect.fromLTRB(
        (minX - r).toDouble(),
        (minY - r).toDouble(),
        (maxX + r).toDouble(),
        (maxY + r).toDouble(),
      );
    }
    return Rect.fromLTRB(
      math.min(a.x1, a.x2).toDouble(),
      math.min(a.y1, a.y2).toDouble(),
      math.max(a.x1, a.x2).toDouble(),
      math.max(a.y1, a.y2).toDouble(),
    );
  }

  Rect _screenRect(Annotation a, Size box) {
    final fit = _fitSize(box);
    final org = _origin(box);
    final r = _originRect(a);
    final sx = fit.width / _source.width;
    final sy = fit.height / _source.height;
    return Rect.fromLTWH(
      org.dx + r.left * sx,
      org.dy + r.top * sy,
      r.width * sx,
      r.height * sy,
    );
  }

  /// 原图坐标 → 画布坐标（视图 Transform 之前，与 [_toCanvas] 同一坐标系）。
  Offset _canvasPoint(double x, double y, Size box) {
    final fit = _fitSize(box);
    final org = _origin(box);
    return Offset(
      org.dx + x * fit.width / _source.width,
      org.dy + y * fit.height / _source.height,
    );
  }

  List<({_Handle key, Offset pos})> _handles(Annotation a) {
    final r = _originRect(a);
    if (a.type == AnnotationType.line || a.type == AnnotationType.arrow) {
      return [
        (key: _Handle.start, pos: Offset(a.x1.toDouble(), a.y1.toDouble())),
        (key: _Handle.end, pos: Offset(a.x2.toDouble(), a.y2.toDouble())),
      ];
    }
    // 涂抹逐点编辑超出当前交互范围，不给手柄；
    // 文字保留四角手柄，拖角时整体等比缩放（见 _resizeText）。
    if (a.type == AnnotationType.brush) {
      return const [];
    }
    // 圆/椭圆手柄落在上下左右四个极点（贴着图形边缘），拖极点等比缩放；
    // 不再用矩形四角——四角手柄会把圆拉成长方形，离边缘越拖越远。
    if (a.type == AnnotationType.circle || a.type == AnnotationType.ellipse) {
      final cx = (r.left + r.right) / 2;
      final cy = (r.top + r.bottom) / 2;
      return [
        (key: _Handle.top, pos: Offset(cx, r.top)),
        (key: _Handle.bottom, pos: Offset(cx, r.bottom)),
        (key: _Handle.left, pos: Offset(r.left, cy)),
        (key: _Handle.right, pos: Offset(r.right, cy)),
      ];
    }
    return [
      (key: _Handle.tl, pos: Offset(r.left, r.top)),
      (key: _Handle.tr, pos: Offset(r.right, r.top)),
      (key: _Handle.bl, pos: Offset(r.left, r.bottom)),
      (key: _Handle.br, pos: Offset(r.right, r.bottom)),
    ];
  }

  // ---------- 命中测试 ----------

  ({_Mode mode, _Handle? handle, int? index}) _hitTest(Offset local, Size box) {
    final canvas = _toCanvas(local, box);
    final threshold = _handleHitRadius / _scale;
    final selected = _selected;

    // 先测选中项的手柄；小字号文字框的命中半径需随框收小，
    // 否则四角手柄会罩住整个文字本体，轻点无法弹出编辑窗。
    double handleThreshold(Annotation a) {
      if (a.type != AnnotationType.text) return threshold;
      final r = _originRect(a);
      final adaptive = math.max(6.0, math.min(r.width, r.height) * 0.35);
      return math.min(_handleHitRadius, adaptive) / _scale;
    }

    if (selected != null && selected < _annotations.length) {
      final a = _annotations[selected];
      final limit = handleThreshold(a);
      for (final h in _handles(a)) {
        final hp = _canvasPoint(h.pos.dx, h.pos.dy, box);
        if ((canvas - hp).distance <= limit) {
          return (mode: _Mode.handle, handle: h.key, index: selected);
        }
      }
    }
    // 再测选中项本体（移动）
    if (selected != null && selected < _annotations.length) {
      final r = _screenRect(_annotations[selected], box);
      if (r.inflate(4 / _scale).contains(canvas)) {
        return (mode: _Mode.move, handle: null, index: selected);
      }
    }
    // 最后从后往前找可点中的标注
    for (var i = _annotations.length - 1; i >= 0; i--) {
      final r = _screenRect(_annotations[i], box);
      if (r.inflate(4 / _scale).contains(canvas)) {
        return (mode: _Mode.move, handle: null, index: i);
      }
    }
    return (mode: _Mode.view, handle: null, index: null);
  }

  // ---------- 手势 ----------

  void _onScaleStart(ScaleStartDetails d, Size box) {
    if (!_canvasFocus.hasFocus) _canvasFocus.requestFocus();
    _startScale = _scale;
    _startOffset = _offset;
    _startLocal = d.localFocalPoint;
    if (d.pointerCount >= 2) {
      _mode = _Mode.view;
      _zoomAnchor = _toCanvas(d.localFocalPoint, box);
      return;
    }
    _zoomAnchor = null;
    _startOrigin = _boundOrigin(_toOrigin(d.localFocalPoint, box));

    // 空格 + 拖动 = 强制平移视图（长图查看时不误触绘制工具）。
    // 与无工具激活时拖空白处一致，但任何工具下都生效。
    if (HardwareKeyboard.instance.logicalKeysPressed.contains(
      LogicalKeyboardKey.space,
    )) {
      _mode = _Mode.view;
      return;
    }

    // 命中优先：点到已有标注的手柄或本体就进入调整，只有点空白处才新建。
    // 这样线/形状手柄生效、头像块落块后可直接拖动，
    // 且头像块无需切回"选择"工具也能连续放置（真机反馈的三个问题同源）。
    final hit = _hitTest(d.localFocalPoint, box);
    if (hit.mode == _Mode.move || hit.mode == _Mode.handle) {
      _mode = hit.mode;
      _handle = hit.handle;
      _controller.selectAnnotation(hit.index);
      final target = _annotations[hit.index!];
      // 文字本体轻点留给 end 弹编辑窗；压历史推迟到确认真实拖动后，
      // 否则纯轻点会留一次"什么都没改"的空撤销。
      _textTapCandidate =
          hit.mode == _Mode.move && target.type == AnnotationType.text
          ? hit.index
          : null;
      if (_textTapCandidate == null) {
        // 一次拖动 = 一次撤销：手势期间不逐帧压历史
        _controller.beginAnnotationGesture();
      }
      _startAnnotation = target;
      _draftIndex = hit.index;
      return;
    }

    // 点在空白处：取消选中，按当前工具决定是否新建。
    _controller.selectAnnotation(null);
    final type = _tool.annotationType;
    if (type != null) {
      // 文字工具：落点弹输入框，确认后才创建（避免"点一下凭空出现文字"却无从编辑）。
      if (type == AnnotationType.text) {
        _mode = _Mode.none;
        _startTextAt(_startOrigin, box);
        return;
      }
      // 绘制工具：在落点新建标注草稿
      _mode = _Mode.create;
      final preset = _tool.tapPresetSize;
      late final int x1, y1, x2, y2;
      if (preset == null) {
        x1 = x2 = _startOrigin.dx.round();
        y1 = y2 = _startOrigin.dy.round();
      } else {
        // 点按放码：预设是屏幕逻辑像素，需按当前视图缩放反算成原图尺寸，
        // 这样不管图片分辨率多高、视图缩放到多少，屏幕上看到的块都固定大小。
        // sx/sy 与 _canvasPoint 的换算一致（含用户缩放 _scale）。
        final fit = _fitSize(box);
        final sx = fit.width * _scale / _source.width;
        final sy = fit.height * _scale / _source.height;
        final w = (preset.width / sx).round().clamp(1, _source.width);
        final h = (preset.height / sy).round().clamp(1, _source.height);
        x1 = (_startOrigin.dx - w / 2)
            .round()
            .clamp(0, _source.width - w)
            .toInt();
        y1 = (_startOrigin.dy - h / 2)
            .round()
            .clamp(0, _source.height - h)
            .toInt();
        x2 = x1 + w;
        y2 = y1 + h;
      }
      _draft = Annotation(
        type: type,
        x1: x1,
        y1: y1,
        x2: x2,
        y2: y2,
        colorArgb: 0xFFFF0000,
        strokeWidth: 3,
        text: type == AnnotationType.text ? '文字' : '',
        fontSize: 24,
        mosaicBlock: _defaultMosaicBlock,
        // 涂抹打码：起点作为轨迹第一个点，半径在属性条可调
        points: type == AnnotationType.brush
            ? [_startOrigin.dx.round(), _startOrigin.dy.round()]
            : const [],
        brushRadius: 24,
      );
      setState(() {});
      return;
    }

    // 无工具激活时点空白：平移视图
    _mode = _Mode.view;
  }

  /// 首次字号按屏幕逻辑像素反算到原图：高分辨率图缩到屏幕后，
  /// 固定的 24 原图像素会小到看不清（真机反馈）。
  static const _screenFontSize = 18.0;

  /// 字号上限按原图宽度给，高分辨率图不再卡在 200 原图像素。
  int get _maxFontSize =>
      math.min(CjkText.maxFontSize, math.max(200, _source.width));

  int _defaultFontSize(Size box) {
    final screenPerSource = _fitSize(box).width * _scale / _source.width;
    if (screenPerSource <= 0) return 24;
    return (_screenFontSize / screenPerSource).round().clamp(6, _maxFontSize);
  }

  /// 马赛克格子默认取三挡中的「中」，与属性条三挡滑块同基准。
  int get _defaultMosaicBlock => _mosaicBlockLevels(_source.width)[1];

  /// 文字弹窗：新建（[origin] 为落点）或编辑已有文字（[editing] 为索引）。
  /// 落点是文字框中心；颜色在这里一次设定，放置后用四角手柄等比缩放。
  /// 编辑时保留位置与已缩放的字号，只改内容/颜色并按新内容重算框。
  Future<void> _startTextAt(Offset origin, Size box, {int? editing}) async {
    final existing = editing != null && editing < _annotations.length
        ? _annotations[editing]
        : null;
    final controller = TextEditingController(text: existing?.text ?? '');
    var colorArgb = existing?.colorArgb ?? 0xFFFF0000;
    final isEdit = existing != null;
    final result = await showDialog<_TextInput>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isEdit ? '编辑文字标注' : '添加文字标注'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppTextField(
                  controller: controller,
                  label: '文字内容',
                  autofocus: true,
                  dense: false,
                  inputAction: TextInputAction.done,
                  onSubmitted: (v) => Navigator.pop(
                    dialogContext,
                    _TextInput(v.trim(), colorArgb),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('颜色'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ColorSwatches(
                        selected: colorArgb,
                        onChanged: (v) => setDialogState(() => colorArgb = v),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                _TextInput(controller.text.trim(), colorArgb),
              ),
              child: Text(isEdit ? '保存' : '添加'),
            ),
          ],
        ),
      ),
    );
    // controller 交给对话框持有，关闭后再由 Flutter 回收；
    // 这里不能提前 dispose——退出动画期间 TextField 仍会引用它。
    if (result == null || result.text.isEmpty || !mounted) return;

    // 编辑保留原位置与字号（用户拖角缩放过），新建按当前视图反算字号。
    final fontSize = existing?.fontSize ?? _defaultFontSize(box);
    // 框按导出端点阵字形的实际度量生成，预览与导出的边界一致；
    // 落点是框中心，靠边时整体平移进图片内，不裁掉文字。
    final w = math.max(CjkText.measureWidth(result.text, fontSize), 1);
    final h = math.max(
      CjkText.measureInkHeight(result.text, fontSize),
      fontSize,
    );
    final x1 =
        existing?.x1 ??
        (origin.dx - w / 2).round().clamp(0, math.max(0, _source.width - w));
    final y1 =
        existing?.y1 ??
        (origin.dy - h / 2).round().clamp(0, math.max(0, _source.height - h));
    final updated = Annotation(
      type: AnnotationType.text,
      x1: x1,
      y1: y1,
      x2: x1 + w,
      y2: y1 + h,
      colorArgb: result.colorArgb,
      strokeWidth: 3,
      text: result.text,
      fontSize: fontSize,
    );
    if (isEdit) {
      // 编辑是一次独立操作，不在手势内，updateAnnotation 会正常压一次历史
      _controller.updateAnnotation(editing!, updated);
    } else {
      _controller.addAnnotation(updated);
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails d, Size box) {
    if (d.pointerCount >= 2 && _zoomAnchor != null) {
      _applyZoom(d, box);
      return;
    }
    final rawNow = _toOrigin(d.localFocalPoint, box);
    switch (_mode) {
      case _Mode.create:
        // 绘制端点钳进图片，草稿本身就完整落在图内；
        // 文字缩放例外——允许拖到图外继续放大（见 _Mode.handle）。
        final now = _boundOrigin(rawNow);
        final base = _draft;
        if (base == null) return;
        // 点按放码：落块尺寸固定，拖动不拉伸（点一下即放好，之后拖手柄调整）
        if (_tool.tapPresetSize != null) return;
        var x2 = now.dx.round();
        var y2 = now.dy.round();
        if (base.type == AnnotationType.brush) {
          // 涂抹：连续采样轨迹点，间距至少 2px（原图坐标）以控制点数。
          // x1/y1/x2/y2 同步跟随末点，供命中测试/选中框使用。
          final pts = List<int>.from(base.points);
          final lastX = pts[pts.length - 2];
          final lastY = pts[pts.length - 1];
          if ((x2 - lastX).abs() >= 2 || (y2 - lastY).abs() >= 2) {
            pts
              ..add(x2)
              ..add(y2);
            setState(() {
              _draft = base.copyWith(points: pts, x2: x2, y2: y2);
            });
          }
          return;
        }
        if (_tool == _Tool.circle) {
          // 圆形强制正方形：取较长边
          final side = math.max((x2 - base.x1).abs(), (y2 - base.y1).abs());
          x2 = base.x1 + (x2 >= base.x1 ? side : -side);
          y2 = base.y1 + (y2 >= base.y1 ? side : -side);
        }
        setState(() {
          _draft = base.copyWith(x2: x2, y2: y2);
        });
      case _Mode.move:
        final base = _startAnnotation;
        final idx = _draftIndex;
        if (base == null || idx == null) return;
        // 拖动整体平移：保留溢出量，由 controller 的 clampToBounds 把整框推回图内，
        // 端点与手柄球都完整保留，不会只裁掉越界的半截。
        final now = _boundOrigin(rawNow);
        final dx = (now.dx - _startOrigin.dx).round();
        final dy = (now.dy - _startOrigin.dy).round();
        if (_textTapCandidate != null && (dx.abs() >= 2 || dy.abs() >= 2)) {
          // 确认是拖动而非轻点：此时才压历史，保证一次拖动一次撤销
          _controller.beginAnnotationGesture();
          _textTapCandidate = null;
        }
        final shifted =
            base.type == AnnotationType.brush && base.points.length >= 2
            ? [
                for (var i = 0; i < base.points.length; i += 2) ...[
                  base.points[i] + dx,
                  base.points[i + 1] + dy,
                ],
              ]
            : null;
        _controller.updateAnnotation(
          idx,
          base.copyWith(
            x1: base.x1 + dx,
            y1: base.y1 + dy,
            x2: base.x2 + dx,
            y2: base.y2 + dy,
            points: shifted ?? base.points,
          ),
        );
      case _Mode.handle:
        final base = _startAnnotation;
        final idx = _draftIndex;
        final h = _handle;
        if (base == null || idx == null || h == null) return;
        // 文字缩放允许拖到图外继续放大，其余手柄钳进图片。
        final now = base.type == AnnotationType.text
            ? rawNow
            : _boundOrigin(rawNow);
        _controller.updateAnnotation(idx, _resize(base, h, now));
      case _Mode.view:
        if (_zoomAnchor != null) {
          _applyZoom(d, box);
        } else {
          setState(() {
            _offset = _clampOffset(
              _startOffset + (d.localFocalPoint - _startLocal),
              box,
            );
          });
        }
      case _Mode.none:
        break;
    }
  }

  /// 文字等比缩放：拖任一角，对角保持不动，字号与框按同一比例变化。
  /// 只提供"整体放大/缩小"，不单独拉伸宽高，因此宽高比始终不变。
  Annotation _resizeText(Annotation base, _Handle h, Offset now) {
    final r = _originRect(base);
    if (r.width < 1 || r.height < 1) return base;
    final isLeft = h == _Handle.tl || h == _Handle.bl;
    final isTop = h == _Handle.tl || h == _Handle.tr;
    // 锚点是对角；拖动点与锚点的距离 / 原手柄与锚点的距离 = 缩放比例。
    final anchor = Offset(isLeft ? r.right : r.left, isTop ? r.bottom : r.top);
    final diagonal = math.sqrt(r.width * r.width + r.height * r.height);
    final factor = (now - anchor).distance / diagonal;
    final fontSize = (base.fontSize * factor).round().clamp(6, _maxFontSize);
    final w = math.max(CjkText.measureWidth(base.text, fontSize), 1).toDouble();
    final h2 = math
        .max(CjkText.measureInkHeight(base.text, fontSize), fontSize)
        .toDouble();
    return base.copyWith(
      x1: (isLeft ? anchor.dx - w : anchor.dx).round(),
      y1: (isTop ? anchor.dy - h2 : anchor.dy).round(),
      x2: (isLeft ? anchor.dx : anchor.dx + w).round(),
      y2: (isTop ? anchor.dy : anchor.dy + h2).round(),
      fontSize: fontSize,
    );
  }

  /// 圆/椭圆：拖上下左右极点，圆心固定、按同一比例缩放两轴（保持宽高比）；
  /// 圆额外约束为正方形。手柄贴在图形边缘，不会像四角那样越拖越脱节。
  Annotation _resizeEllipse(Annotation base, _Handle h, Offset now) {
    final r = _originRect(base);
    final cx = (r.left + r.right) / 2;
    final cy = (r.top + r.bottom) / 2;
    final rx = r.width / 2;
    final ry = r.height / 2;
    if (rx < 1 || ry < 1) return base;
    final factor = switch (h) {
      _Handle.top => (cy - now.dy) / ry,
      _Handle.bottom => (now.dy - cy) / ry,
      _Handle.left => (cx - now.dx) / rx,
      _Handle.right => (now.dx - cx) / rx,
      _ => 0.0,
    };
    if (factor <= 0) return base; // 拖过圆心不翻转
    var nextRx = rx * factor;
    var nextRy = ry * factor;
    if (base.type == AnnotationType.circle) {
      nextRx = nextRy = math.max(nextRx, nextRy);
    }
    return base.copyWith(
      x1: (cx - nextRx).round(),
      y1: (cy - nextRy).round(),
      x2: (cx + nextRx).round(),
      y2: (cy + nextRy).round(),
    );
  }

  Annotation _resize(Annotation base, _Handle h, Offset now) {
    if (base.type == AnnotationType.text) return _resizeText(base, h, now);
    if (base.type == AnnotationType.circle ||
        base.type == AnnotationType.ellipse) {
      return _resizeEllipse(base, h, now);
    }
    final x = now.dx.round();
    final y = now.dy.round();
    switch (h) {
      case _Handle.start:
        return base.copyWith(x1: x, y1: y);
      case _Handle.end:
        return base.copyWith(x2: x, y2: y);
      case _Handle.tl:
        return base.copyWith(x1: x, y1: y);
      case _Handle.tr:
        return base.copyWith(x2: x, y1: y);
      case _Handle.bl:
        return base.copyWith(x1: x, y2: y);
      case _Handle.br:
        return base.copyWith(x2: x, y2: y);
      case _Handle.top:
      case _Handle.bottom:
      case _Handle.left:
      case _Handle.right:
        return base;
    }
  }

  void _onScaleEnd(ScaleEndDetails d, Size box) {
    // 新建标注：落笔即提交一次（撤销粒度 = 一次绘制）
    final placedPreset = _mode == _Mode.create && _tool.tapPresetSize != null;
    if (_mode == _Mode.create && _draft != null) {
      final draft = _draft!;
      if (draft.type == AnnotationType.brush) {
        // 涂抹：一个点也有效（单击涂抹出一个圆点），轨迹至少 2 个数（1 个点）
        if (draft.points.length >= 2) {
          _controller.addAnnotation(draft);
        }
      } else {
        final r = _originRect(draft);
        // 预设块已有固定尺寸，不参与"太小视为误触"判定。
        if (placedPreset || r.width >= 3 || r.height >= 3) {
          _controller.addAnnotation(draft);
        } else if (draft.type == AnnotationType.text) {
          _controller.addAnnotation(
            draft.copyWith(x2: draft.x1 + 120, y2: draft.y1 + 30),
          );
        }
      }
    }
    final textTapIndex = _textTapCandidate;
    _controller.endAnnotationGesture();
    _mode = _Mode.none;
    _handle = null;
    _textTapCandidate = null;
    _startAnnotation = null;
    _draftIndex = null;
    _draft = null;
    _zoomAnchor = null;
    setState(() {});
    // 纯轻点已有文字：弹编辑窗改内容（拖动已在 update 阶段清掉候选）
    if (textTapIndex != null && mounted) {
      _startTextAt(Offset.zero, box, editing: textTapIndex);
    }
  }

  void _applyZoom(ScaleUpdateDetails d, Size box) {
    final anchor = _zoomAnchor;
    if (anchor == null) return;
    final newScale = (_startScale * d.scale).clamp(1.0, _maxScale);
    final c = Offset(box.width / 2, box.height / 2);
    final local = d.localFocalPoint;
    setState(() {
      _scale = newScale;
      _offset = _clampOffset(
        Offset(
          local.dx - c.dx - (anchor.dx - c.dx) * newScale,
          local.dy - c.dy - (anchor.dy - c.dy) * newScale,
        ),
        box,
      );
    });
  }

  /// 滚轮缩放（桌面端长图查看），以指针位置为锚点，逻辑与裁剪页一致。
  void _onPointerSignal(PointerSignalEvent event, Size box) {
    if (event is! PointerScrollEvent) return;
    final factor = event.scrollDelta.dy > 0 ? 0.9 : 1.1;
    final newScale = (_scale * factor).clamp(1.0, _maxScale);
    if (newScale == _scale) return;
    final anchor = _toCanvas(event.localPosition, box);
    final c = Offset(box.width / 2, box.height / 2);
    final local = event.localPosition;
    setState(() {
      _scale = newScale;
      _offset = _clampOffset(
        Offset(
          local.dx - c.dx - (anchor.dx - c.dx) * newScale,
          local.dy - c.dy - (anchor.dy - c.dy) * newScale,
        ),
        box,
      );
    });
  }

  /// 限制平移，保证图至少有一部分留在视口内，长图上下拖也不会把图整个拖丢。
  Offset _clampOffset(Offset value, Size box) {
    const keep = 48.0;
    final c = Offset(box.width / 2, box.height / 2);
    final fit = _fitSize(box);
    final org = _origin(box);
    final left0 = c.dx + (org.dx - c.dx) * _scale;
    final right0 = c.dx + (org.dx + fit.width - c.dx) * _scale;
    final top0 = c.dy + (org.dy - c.dy) * _scale;
    final bottom0 = c.dy + (org.dy + fit.height - c.dy) * _scale;
    double axis(double v, double lo, double hi) =>
        lo > hi ? (lo + hi) / 2 : v.clamp(lo, hi);
    return Offset(
      axis(value.dx, keep - right0, box.width - keep - left0),
      axis(value.dy, keep - bottom0, box.height - keep - top0),
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final ctrl =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (ctrl && event.logicalKey == LogicalKeyboardKey.keyZ) {
      final shift = HardwareKeyboard.instance.isShiftPressed;
      if (shift) {
        if (_controller.canRedo) _controller.redo();
      } else if (_controller.canUndo) {
        _controller.undo();
      }
      return KeyEventResult.handled;
    }
    // Delete 删除选中标注
    if ((event.logicalKey == LogicalKeyboardKey.delete ||
            event.logicalKey == LogicalKeyboardKey.backspace) &&
        _selected != null) {
      _controller.removeAnnotation(_selected!);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    // 设计稿（annotate.html 状态 B）：画布在上、工具面板居中、页脚重选+导出；
    // 折叠展开 / 宽屏改为左右分栏
    return AppEditorLayout(
      canvas: _buildCanvas(),
      panel: AppPanel(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildToolbar(),
            _buildViewBar(),
            const SizedBox(height: 10),
            _buildBlurBar(),
            const _PropertyBar(),
          ],
        ),
      ),
      footer: AppFooterBar(
        onReselect: () => _confirmReselect(),
        onExport: widget.state.canEdit
            ? () => context.push('${AppRoutes.exportPanel}?from=annotate')
            : null,
      ),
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

  /// 视图适配条（设计稿 .annotate-tools）：长图在「宽」模式下按视口宽度铺满、
  /// 可上下拖动；「适应」模式把整图塞进视口。切换即重置缩放/平移。
  Widget _buildViewBar() {
    return _AnnotateViewBar(
      selected: _fitMode,
      hint: _fitMode == _FitMode.width ? '上下拖动查看' : '双指/滚轮缩放',
      onChanged: (m) => _setFitMode(m),
    );
  }

  /// 整图模糊（毛玻璃）控制条（设计稿 .annotate-tools 下的模糊行）：
  /// 滑块实时改强度，画布用 ImageFiltered 预览。
  /// 0 表示关闭；导出时按同一强度做真实高斯模糊（见 blur.dart）。
  Widget _buildBlurBar() {
    final blur = widget.state.blur;
    return Row(
      children: [
        const LineDraw(LineIcon.mosaicDots, size: 16, color: AppTokens.ink2),
        const SizedBox(width: AppTokens.spaceSm),
        const Text(
          '整图模糊',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight(580),
            color: AppTokens.ink2,
          ),
        ),
        const SizedBox(width: AppTokens.spaceSm),
        Expanded(
          child: AppInlineSlider(
            value: blur.toDouble(),
            min: 0,
            max: 100,
            label: blur == 0 ? '关' : '$blur',
            onChanged: (v) => _controller.setBlur((v / 5).round() * 5),
          ),
        ),
        const SizedBox(width: AppTokens.spaceSm),
        SizedBox(
          width: 24,
          child: Text(
            blur == 0 ? '关' : '$blur',
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTokens.brandCyan,
              fontFamily: AppTokens.monoFontFamily,
              fontFamilyFallback: AppTokens.monoFontFallback,
            ),
          ),
        ),
      ],
    );
  }

  /// 底图预览：blur=0 直接显示原预览，>0 时套 ImageFiltered 做毛玻璃。
  ///
  /// sigma 按预览尺度近似（导出按全图短边算半径，见 blur.dart），只求观感一致。
  Widget _blurredPreview(int blur) {
    final image = Image.memory(
      widget.state.decoded!.previewPng,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );
    if (blur <= 0) return image;
    final sigma = (blur / 100 * 14).clamp(0.5, 14.0);
    return ImageFiltered(
      imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: image,
    );
  }

  Widget _buildToolbar() {
    // select 是「无工具激活」的内部态，不给独立按钮：
    // 再次点已激活工具即可退回，点到已有标注照样能选中/调整。
    return _AnnotateToolChips(
      selected: _tool,
      onSelected: (tool, on) =>
          setState(() => _tool = on ? tool : _Tool.select),
    );
  }

  Widget _buildCanvas() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final outer = Size(constraints.maxWidth, constraints.maxHeight);
        if (outer.isEmpty) return const SizedBox.shrink();
        // 画布视口限制在设计稿 .image-frame 尺寸内并居中
        final limit = resizePreviewMaxSize(context);
        final box = Size(
          math.min(outer.width, limit.width),
          math.min(outer.height, limit.height),
        );
        return Center(
          child: SizedBox(
            width: box.width,
            height: box.height,
            child: Focus(
              key: const ValueKey('annotateCanvas'),
              focusNode: _canvasFocus,
              autofocus: true,
              onKeyEvent: _onKey,
              child: Semantics(
                container: true,
                label: '标注画布',
                value: '${_annotations.length} 条标注，当前工具 ${_tool.label}',
                hint: '双指或滚轮缩放，按住空格拖动平移视图',
                child: Listener(
                  onPointerSignal: (e) => _onPointerSignal(e, box),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: (d) => _onScaleStart(d, box),
                    onScaleUpdate: (d) => _onScaleUpdate(d, box),
                    onScaleEnd: (d) => _onScaleEnd(d, box),
                    child: ClipRect(
                      child: Stack(
                        children: [
                          Transform(
                            transform: _viewMatrix(box),
                            child: Stack(
                              children: [
                                Positioned(
                                  left: _origin(box).dx,
                                  top: _origin(box).dy,
                                  width: _fitSize(box).width,
                                  height: _fitSize(box).height,
                                  // 整图模糊实时预览：仅糊底图，标注层在其上保持清晰，
                                  // 与导出时「先模糊后叠标注」的顺序一致。
                                  child: _blurredPreview(widget.state.blur),
                                ),
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: CustomPaint(
                                      painter: _AnnotationPainter(
                                        annotations: _annotations,
                                        draft: _draft,
                                        selected: _selected,
                                        source: _source,
                                        fit: _fitSize(box),
                                        origin: _origin(box),
                                        scale: _scale,
                                        previewPixels: _previewPixels,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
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
        );
      },
    );
  }
}

/// 属性条：编辑选中标注的颜色/线宽/马赛克块/涂抹方式。
class _PropertyBar extends ConsumerWidget {
  const _PropertyBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorControllerProvider(_annotateFeature));
    final idx = state.selectedAnnotation;
    if (idx == null || idx >= state.annotations.length) {
      return const SizedBox.shrink();
    }
    final a = state.annotations[idx];
    // 文字改色在编辑弹窗里完成。
    if (a.type == AnnotationType.text) return const SizedBox.shrink();
    final c = ref.read(editorControllerProvider(_annotateFeature).notifier);
    final color = Color(a.colorArgb);
    final levels = _mosaicBlockLevels(state.decoded?.sourceSize.width ?? 360);
    final level = _nearestMosaicLevel(a.mosaicBlock, levels);
    final levelLabel = const ['小', '中', '大'][level];
    return LayoutBuilder(
      builder: (context, constraints) {
        // 属性条宽度取当前面板内容宽度，让像素块行与上方整图模糊等宽
        final fullWidth = constraints.maxWidth;

        return Container(
          padding: const EdgeInsets.only(top: AppTokens.spaceSm),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 线/箭头/形状在属性条改色；文字改色在轻点编辑弹窗里一并完成；
                // 马赛克/涂抹的颜色是占位色，不给改
                if (a.type != AnnotationType.mosaic &&
                    a.type != AnnotationType.brush &&
                    a.type != AnnotationType.text)
                  IconButton(
                    tooltip: '颜色',
                    icon: Icon(Icons.palette, color: color),
                    onPressed: () => _pickColor(context, ref, a, idx),
                  ),
                if (a.type != AnnotationType.text &&
                    a.type != AnnotationType.mosaic &&
                    a.type != AnnotationType.brush)
                  SizedBox(
                    width: 170,
                    child: Row(
                      children: [
                        const Text(
                          '线宽',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight(550),
                            color: AppTokens.ink2,
                          ),
                        ),
                        Expanded(
                          child: AppInlineSlider(
                            value: a.strokeWidth.toDouble().clamp(1, 20),
                            min: 1,
                            max: 20,
                            onChangeStart: (_) => c.beginAnnotationGesture(),
                            onChangeEnd: (_) => c.endAnnotationGesture(),
                            onChanged: (v) => c.updateAnnotation(
                              idx,
                              a.copyWith(strokeWidth: v.round()),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                // 文案在放置弹窗里输入，字号由画布四角手柄等比缩放，
                // 属性条不再提供字号滑块（避免与手柄缩放两套尺寸互相打架）。
                if (a.type == AnnotationType.mosaic)
                  SizedBox(
                    width: fullWidth,
                    child: Row(
                      children: [
                        // 与上方「整图模糊」同宽标签列，两条滑动条左右端对齐
                        const SizedBox(
                          width: 50,
                          child: Text(
                            '像素块',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight(580),
                              color: AppTokens.ink2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 32),
                        Expanded(
                          child: AppInlineSlider(
                            value: level.toDouble(),
                            min: 0,
                            max: (levels.length - 1).toDouble(),
                            divisions: levels.length - 1,
                            label: levelLabel,
                            onChangeStart: (_) => c.beginAnnotationGesture(),
                            onChangeEnd: (_) => c.endAnnotationGesture(),
                            onChanged: (v) => c.updateAnnotation(
                              idx,
                              a.copyWith(mosaicBlock: levels[v.round()]),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 32,
                          child: Text(
                            levelLabel,
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTokens.brandPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (a.type == AnnotationType.brush) ...[
                  SizedBox(
                    width: 160,
                    child: Row(
                      children: [
                        const Text(
                          '笔刷',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight(550),
                            color: AppTokens.ink2,
                          ),
                        ),
                        Expanded(
                          child: AppInlineSlider(
                            value: a.brushRadius.toDouble().clamp(4, 60),
                            min: 4,
                            max: 60,
                            onChangeStart: (_) => c.beginAnnotationGesture(),
                            onChangeEnd: (_) => c.endAnnotationGesture(),
                            onChanged: (v) => c.updateAnnotation(
                              idx,
                              a.copyWith(brushRadius: v.round()),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickColor(
    BuildContext context,
    WidgetRef ref,
    Annotation a,
    int idx,
  ) async {
    final picked = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('标注颜色'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: _ColorSwatches(
              selected: a.colorArgb,
              onChanged: (v) => Navigator.pop(context, v),
            ),
          ),
        ],
      ),
    );
    if (picked != null && context.mounted) {
      ref
          .read(editorControllerProvider(_annotateFeature).notifier)
          .updateAnnotation(idx, a.copyWith(colorArgb: picked));
    }
  }
}

/// 画布绘制：七类标注 + 选中手柄。
class _AnnotationPainter extends CustomPainter {
  const _AnnotationPainter({
    required this.annotations,
    required this.draft,
    required this.selected,
    required this.source,
    required this.fit,
    required this.origin,
    required this.scale,
    required this.previewPixels,
  });

  final List<Annotation> annotations;
  final Annotation? draft;
  final int? selected;
  final ImageDimensions source;
  final Size fit;
  final Offset origin;
  final double scale;
  final img.Image? previewPixels;

  Offset _p(double x, double y) => Offset(
    origin.dx + x * fit.width / source.width,
    origin.dy + y * fit.height / source.height,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final all = draft == null ? annotations : [...annotations, draft!];
    // 标注本体裁剪到图片矩形，涂抹半径不越界；
    // 手柄球在裁剪区外绘制，贴边时仍能完整看到两端/四角的手柄。
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(origin.dx, origin.dy, fit.width, fit.height));
    for (var i = 0; i < all.length; i++) {
      final a = all[i];
      final isSelected = i == selected && draft == null;
      _drawOne(canvas, a, isSelected, draft != null && i == all.length - 1);
    }
    canvas.restore();

    if (selected != null && selected! < all.length && draft == null) {
      _drawHandles(canvas, all[selected!]);
    }
  }

  /// 选中标注的手柄球：在裁剪区外绘制，端点贴着图片边缘时也完整可见。
  void _drawHandles(Canvas canvas, Annotation a) {
    if (a.type == AnnotationType.brush) return;
    final p1 = _p(a.x1.toDouble(), a.y1.toDouble());
    final p2 = _p(a.x2.toDouble(), a.y2.toDouble());
    final rect = Rect.fromPoints(p1, p2);
    final hp = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final outline = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final handles =
        a.type == AnnotationType.line || a.type == AnnotationType.arrow
        ? [p1, p2]
        : a.type == AnnotationType.circle || a.type == AnnotationType.ellipse
        ? [
            // 上下左右极点，贴在图形边缘；与命中测试 _handles 一致。
            Offset(rect.center.dx, rect.top),
            Offset(rect.center.dx, rect.bottom),
            Offset(rect.left, rect.center.dy),
            Offset(rect.right, rect.center.dy),
          ]
        : [
            Offset(rect.left, rect.top),
            Offset(rect.right, rect.top),
            Offset(rect.left, rect.bottom),
            Offset(rect.right, rect.bottom),
          ];
    final r = 5.0 / scale;
    for (final h in handles) {
      canvas.drawCircle(h, r + 1, outline);
      canvas.drawCircle(h, r, hp);
    }
  }

  void _drawOne(Canvas canvas, Annotation a, bool isSelected, bool isDraft) {
    final color = Color(a.colorArgb);
    // painter 在已按 _scale 缩放的 Transform 内，这里只做原图→fit 的换算，
    // 让 Transform 统一承担视图缩放（与涂抹预览/雪花块一致，避免线宽被乘两次）。
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = a.strokeWidth * (fit.width / source.width) + 0.5;
    final p1 = _p(a.x1.toDouble(), a.y1.toDouble());
    final p2 = _p(a.x2.toDouble(), a.y2.toDouble());
    final rect = Rect.fromPoints(p1, p2);

    switch (a.type) {
      case AnnotationType.text:
        // 字号按原图→fit 换算，外层 Transform 统一承担视图缩放；
        // 系统字体与导出点阵字形度量不同，按实际排版尺寸在框内居中，
        // 避免右侧/顶部留白忽大忽小。
        final fitFactor = fit.width / source.width;
        final tp = TextPainter(
          text: TextSpan(
            text: a.text,
            style: TextStyle(
              color: color,
              fontSize: a.fontSize * fitFactor,
              fontFamily: 'Noto Sans SC',
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(
          canvas,
          Offset(
            rect.left + (rect.width - tp.width) / 2,
            rect.top + (rect.height - tp.height) / 2,
          ),
        );
        // 选中文字：虚框与四角手柄共用 x1/y1~x2/y2，拖本体定位、拖角等比缩放。
        if (isSelected) {
          canvas.drawRect(
            rect.inflate(2),
            Paint()
              ..color = Colors.white.withValues(alpha: 0.9)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1,
          );
        }
        break;
      case AnnotationType.line:
        canvas.drawLine(p1, p2, paint);
        break;
      case AnnotationType.arrow:
        _drawArrow(canvas, p1, p2, paint);
        break;
      case AnnotationType.rectangle:
        canvas.drawRect(rect, paint);
        break;
      case AnnotationType.circle:
      case AnnotationType.ellipse:
        // 椭圆填满外接矩形，与导出 _drawEllipse（rx/ry 各取半宽半高）一致；
        // 圆因等比缩放始终维持正方形外接框，画出来就是正圆。
        canvas.drawOval(rect, paint);
        break;
      case AnnotationType.mosaic:
        // 按底图块中心取色，与导出同一语义。
        _drawColorRect(canvas, a.x1, a.y1, a.x2, a.y2, a.mosaicBlock);
        if (isSelected) canvas.drawRect(rect, paint..strokeWidth = 1.5);
        break;
      case AnnotationType.brush:
        // 涂抹打码只有马赛克一种模式，按块中心取色。
        _drawColorStroke(canvas, a);
        break;
    }
  }

  /// 把预览图上对应块的中心像素色铺到画布矩形里。
  ///
  /// 每块只采样一次（而不是逐像素求均值），拖动逐帧重绘不再卡；
  /// 与导出端 _blockCenterColor 同一语义，相邻块取不同底图像素形成像素格子。
  void _drawColorBlock(Canvas canvas, int bx, int by, int block, Rect dst) {
    final preview = previewPixels;
    if (preview == null || dst.isEmpty) return;
    final cx = (bx + block ~/ 2).clamp(0, source.width - 1);
    final cy = (by + block ~/ 2).clamp(0, source.height - 1);
    final sx = (cx * preview.width / source.width).floor().clamp(
      0,
      preview.width - 1,
    );
    final sy = (cy * preview.height / source.height).floor().clamp(
      0,
      preview.height - 1,
    );
    final p = preview.getPixel(sx, sy);
    canvas.drawRect(
      dst,
      Paint()
        ..color = Color.fromARGB(
          preview.hasAlpha ? p.a.toInt() : 255,
          p.r.toInt(),
          p.g.toInt(),
          p.b.toInt(),
        ),
    );
  }

  /// 在原图矩形区域按块中心取色。块起点/网格与导出 _applyMosaic 一致。
  void _drawColorRect(
    Canvas canvas,
    int x1,
    int y1,
    int x2,
    int y2,
    int blockSize,
  ) {
    final left = math.min(x1, x2);
    final top = math.min(y1, y2);
    final right = math.max(x1, x2);
    final bottom = math.max(y1, y2);
    final block = math.max(2, blockSize);
    for (var by = top; by <= bottom; by += block) {
      for (var bx = left; bx <= right; bx += block) {
        final tl = _p(bx.toDouble(), by.toDouble());
        final br = _p(
          math.min(bx + block, right + 1).toDouble(),
          math.min(by + block, bottom + 1).toDouble(),
        );
        _drawColorBlock(canvas, bx, by, block, Rect.fromPoints(tl, br));
      }
    }
  }

  /// 涂抹马赛克：沿轨迹按块中心取色，块坐标取全局网格（与导出一致）。
  void _drawColorStroke(Canvas canvas, Annotation a) {
    final pts = a.points;
    if (pts.length < 2) return;
    final block = math.max(2, a.mosaicBlock);
    // 收集轨迹覆盖的块坐标（按圆刷半径外扩），去重后逐块画色块。
    final covered = <(int, int)>{};
    for (var i = 0; i < pts.length; i += 2) {
      final cx = pts[i];
      final cy = pts[i + 1];
      final r = a.brushRadius;
      for (var by = ((cy - r) ~/ block) * block; by <= cy + r; by += block) {
        for (var bx = ((cx - r) ~/ block) * block; bx <= cx + r; bx += block) {
          covered.add((bx, by));
        }
      }
    }
    for (final (bx, by) in covered) {
      final tl = _p(bx.toDouble(), by.toDouble());
      final br = _p((bx + block).toDouble(), (by + block).toDouble());
      _drawColorBlock(canvas, bx, by, block, Rect.fromPoints(tl, br));
    }
  }

  void _drawArrow(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    canvas.drawLine(p1, p2, paint);
    final angle = math.atan2(p2.dy - p1.dy, p2.dx - p1.dx);
    final head = math.max(12.0, paint.strokeWidth * 4);
    final a1 = angle - math.pi / 6;
    final a2 = angle + math.pi / 6;
    canvas.drawLine(
      p2,
      p2 - Offset(math.cos(a1) * head, math.sin(a1) * head),
      paint,
    );
    canvas.drawLine(
      p2,
      p2 - Offset(math.cos(a2) * head, math.sin(a2) * head),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _AnnotationPainter old) =>
      old.annotations != annotations ||
      old.draft != draft ||
      old.selected != selected ||
      old.scale != scale ||
      old.origin != origin ||
      old.fit != fit ||
      old.previewPixels != previewPixels;
}
