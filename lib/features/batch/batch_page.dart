import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/batch/batch_models.dart';
import '../../core/image/image_format.dart';
import '../../core/image/watermark.dart';
import '../../services/file/export_service.dart';
import '../../ui/app_tokens.dart';
import '../../ui/components.dart';
import '../../ui/line_icon.dart';
import '../../ui/responsive.dart';
import 'batch_controller.dart';

const _positionLabels = <WatermarkPosition, String>{
  WatermarkPosition.topLeft: '左上',
  WatermarkPosition.topRight: '右上',
  WatermarkPosition.bottomLeft: '左下',
  WatermarkPosition.bottomRight: '右下',
  WatermarkPosition.center: '居中',
};

/// 水印预设色（色块选择）。
const _watermarkColors = <int>[0xFFFBFCFD, 0xFF000000, 0xFFD05A5A, 0xFF2B8794];

/// 批量任务页（v0.5 / M3）：选多图 → 一次配置 → 批量出图，单图 = N=1。
class BatchPage extends ConsumerWidget {
  const BatchPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(batchControllerProvider);
    final notifier = ref.read(batchControllerProvider.notifier);

    return Scaffold(
      appBar: AppAppBar(
        title: '批量处理',
        height: appBarHeightOf(context),
        leading: const AppBackButton(),
        actions: [
          if (state.stage == BatchStage.running)
            AppBarActionButton(
              tooltip: '取消',
              icon: LineIcon.cancel,
              onPressed: notifier.cancel,
            ),
        ],
      ),
      // 读取 / 解码缩略图期间与裁剪页一致：整页线性进度 + 文案
      body: AppScreen(
        padding: EdgeInsets.zero,
        child: state.stage == BatchStage.picking
            ? const AppBusyState(label: '正在读取图片…')
            : _BatchBody(state: state, notifier: notifier),
      ),
    );
  }
}

/// 批量页主体：宽屏两栏（左图片列表 / 右配置面板），单栏上下滚动。
class _BatchBody extends StatelessWidget {
  const _BatchBody({required this.state, required this.notifier});

  final BatchState state;
  final BatchController notifier;

  @override
  Widget build(BuildContext context) {
    if (isWideEditorLayout(context)) {
      final footer = _wideFooter();
      return AppEditorLayout(
        canvas: _BatchListPane(state: state, notifier: notifier),
        panel: AppPanel(child: _panelContent(context)),
        footer: footer ?? const SizedBox.shrink(),
      );
    }
    return _CompactBody(state: state, notifier: notifier);
  }

  Widget _panelContent(BuildContext context) {
    switch (state.stage) {
      case BatchStage.empty:
        return const _BatchEmptyInfo();
      case BatchStage.configuring:
        return _ConfigCard(config: state.config, notifier: notifier);
      case BatchStage.running:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ProgressCard(state: state),
            const SizedBox(height: 10),
            Text(
              '导出期间请保持应用在前台，完成后可逐张保存到所选位置。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      case BatchStage.done:
        return _ResultCard(state: state);
      case BatchStage.picking:
        return const SizedBox.shrink();
    }
  }

  Widget? _wideFooter() {
    switch (state.stage) {
      case BatchStage.configuring:
        return AppPanelFooter(
          child: GradientButton(
            onPressed: notifier.run,
            child: Text('批量导出（${state.items.length}张）'),
          ),
        );
      case BatchStage.done:
        return AppPanelFooter(
          child: GradientButton(
            onPressed: notifier.reset,
            child: const Text('处理下一批'),
          ),
        );
      default:
        return null;
    }
  }
}

/// 单栏（手机 / 阔直板）批量页：空态选图卡顶部对齐，其余状态整页纵向滚动。
class _CompactBody extends StatelessWidget {
  const _CompactBody({required this.state, required this.notifier});

  final BatchState state;
  final BatchController notifier;

  @override
  Widget build(BuildContext context) {
    if (state.stage == BatchStage.empty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: _CompactEmptyCard(notifier: notifier),
          ),
        ),
      );
    }
    final configurable = state.stage == BatchStage.configuring;
    final running = state.stage == BatchStage.running;
    final done = state.stage == BatchStage.done;
    return SingleChildScrollView(
      key: const PageStorageKey<String>('batch-scroll'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CompactPickerCard(state: state, notifier: notifier),
          const SizedBox(height: 14),
          if (state.items.any((i) => i.hasHdrGainMap)) ...[
            const AppHintBar(text: 'HDR Vivid 不会保留'),
            const SizedBox(height: 14),
          ],
          if (configurable) ...[
            _ConfigCard(config: state.config, notifier: notifier),
            const SizedBox(height: 14),
            GradientButton(
              onPressed: notifier.run,
              child: Text('批量导出（${state.items.length}张）'),
            ),
          ],
          if (running) ...[
            _ProgressCard(state: state),
            const SizedBox(height: 8),
            Text(
              '导出期间请保持应用在前台，完成后可逐张保存到所选位置。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (done) ...[
            _ResultCard(state: state),
            const SizedBox(height: 14),
            GradientButton(
              onPressed: notifier.reset,
              child: const Text('处理下一批'),
            ),
          ],
        ],
      ),
    );
  }
}

class _CompactEmptyCard extends StatelessWidget {
  const _CompactEmptyCard({required this.notifier});

  final BatchController notifier;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '选择图片',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight(680),
              color: AppTokens.ink1,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 10),
            child: Text(
              '多图一次配置：格式 / 调色 / 水印 / 标注，可导出动图',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          AppPickEmpty(
            message: '选择图片批量处理，长按可选择多张',
            height: 220,
            onTap: notifier.pickImages,
          ),
        ],
      ),
    );
  }
}

/// 单栏已选图片卡：两列缩略卡片网格（仅 1 张占满一行，最多 3 行、卡片内滑动）。
class _CompactPickerCard extends StatelessWidget {
  const _CompactPickerCard({required this.state, required this.notifier});

  final BatchState state;
  final BatchController notifier;

  @override
  Widget build(BuildContext context) {
    final items = state.items;
    final busy = state.busy;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '选择图片',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight(680),
                    color: AppTokens.ink1,
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              GradientButton.icon(
                onPressed: busy ? null : notifier.pickImages,
                icon: const LineDraw(
                  LineIcon.batch,
                  size: 17,
                  color: Colors.white,
                ),
                label: const Text('继续添加', style: TextStyle(fontSize: 12.5)),
                expanded: false,
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 10,
                ),
              ),
            ],
          ),
          if (state.skippedDuplicates > 0)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.spaceSm),
              child: Text(
                '已跳过 ${state.skippedDuplicates} 张重复图片',
                style: const TextStyle(color: AppTokens.brandPrimary),
              ),
            ),
          Container(
            margin: const EdgeInsets.only(top: 12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppTokens.line)),
            ),
            child: const SectionLabel('已选图片', top: 4, bottom: 11),
          ),
          if (items.length == 1)
            _PhoneThumb(item: items.first, busy: busy, notifier: notifier)
          else
            _PhoneThumbs(items: items, busy: busy, notifier: notifier),
        ],
      ),
    );
  }
}

class _PhoneThumbs extends StatelessWidget {
  const _PhoneThumbs({
    required this.items,
    required this.busy,
    required this.notifier,
  });

  final List<BatchItem> items;
  final bool busy;
  final BatchController notifier;

  @override
  Widget build(BuildContext context) {
    final rows = (items.length + 1) ~/ 2;
    final height = (rows * 60 + (rows - 1) * 8).clamp(0, 3 * 60 + 2 * 8);
    return SizedBox(
      height: height.toDouble(),
      child: GridView.builder(
        padding: EdgeInsets.zero,
        primary: false,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          mainAxisExtent: 60,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) =>
            _PhoneThumb(item: items[i], busy: busy, notifier: notifier),
      ),
    );
  }
}

class _PhoneThumb extends StatelessWidget {
  const _PhoneThumb({
    required this.item,
    required this.busy,
    required this.notifier,
  });

  final BatchItem item;
  final bool busy;
  final BatchController notifier;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFDFEFE), Color(0xFFF3F7F9)],
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTokens.line),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppTokens.surface2,
                border: Border.all(color: const Color(0x3D2B8794)),
              ),
              child: item.previewPng == null
                  ? const LineDraw(
                      LineIcon.image,
                      size: 18,
                      color: AppTokens.ink4,
                    )
                  : Image.memory(
                      item.previewPng!,
                      width: 42,
                      height: 42,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  item.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight(620),
                    color: AppTokens.ink1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _subtitleOf(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppTokens.ink3,
                    fontFamily: AppTokens.monoFontFamily,
                    fontFamilyFallback: AppTokens.monoFontFallback,
                  ),
                ),
              ],
            ),
          ),
          if (!busy)
            IconButton(
              tooltip: '移除 ${item.fileName}',
              onPressed: () => notifier.removeItem(item.id),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 22, height: 22),
              icon: const LineDraw(
                LineIcon.close,
                size: 14,
                color: AppTokens.ink3,
              ),
            ),
        ],
      ),
    );
  }
}

String _subtitleOf(BatchItem item) =>
    '${item.format?.displayName ?? '未知格式'} · '
    '${_formatBytes(item.sourceBytes.length)}'
    '${item.animated ? ' · 动图' : ''}';

String _totalSizeOf(List<BatchItem> items) {
  final bytes = items.fold<int>(0, (sum, i) => sum + i.sourceBytes.length);
  if (bytes >= 1024 * 1024) {
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '$bytes B';
}

/// 宽屏左侧列表区（设计稿 .batch-list-pane）：空态选图区 / 已选图片卡片网格。
class _BatchListPane extends StatelessWidget {
  const _BatchListPane({required this.state, required this.notifier});

  final BatchState state;
  final BatchController notifier;

  @override
  Widget build(BuildContext context) {
    final form = appFormOf(context);
    final padding = switch (form) {
      AppForm.tri => const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      AppForm.pc => const EdgeInsets.symmetric(vertical: 26, horizontal: 28),
      _ => const EdgeInsets.all(16),
    };
    final items = state.items;
    final empty = items.isEmpty;
    final busy = state.busy;
    final title = empty ? '选择图片' : '已选图片';
    final subtitle = empty
        ? '多图一次配置：格式 / 调色 / 水印 / 标注，可导出动图'
        : state.stage == BatchStage.running
        ? '${items.length} 张 · 正在导出…'
        : '${items.length} 张 · 共 ${_totalSizeOf(items)}';

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight(680),
                        color: AppTokens.ink1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTokens.ink3,
                        fontFamily: AppTokens.monoFontFamily,
                        fontFamilyFallback: AppTokens.monoFontFallback,
                      ),
                    ),
                  ],
                ),
              ),
              if (!empty) ...[
                const SizedBox(width: 10),
                GradientButton.icon(
                  onPressed: busy ? null : notifier.pickImages,
                  icon: const LineDraw(
                    LineIcon.batch,
                    size: 17,
                    color: Colors.white,
                  ),
                  label: const Text('继续添加', style: TextStyle(fontSize: 12.5)),
                  expanded: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 10,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          if (empty)
            Expanded(
              child: AppPickEmpty(
                message: '选择图片批量处理，长按可选择多张',
                onTap: busy ? null : notifier.pickImages,
              ),
            )
          else ...[
            if (state.skippedDuplicates > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '已跳过 ${state.skippedDuplicates} 张重复图片',
                  style: const TextStyle(color: AppTokens.brandPrimary),
                ),
              ),
            if (items.any((i) => i.hasHdrGainMap)) ...[
              const AppHintBar(text: 'HDR Vivid 不会保留'),
              const SizedBox(height: 10),
            ],
            Expanded(
              child: GridView.builder(
                key: const PageStorageKey<String>('batch-list-grid'),
                padding: EdgeInsets.zero,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: form == AppForm.tri || form == AppForm.pc
                      ? 2
                      : 1,
                  mainAxisSpacing: form == AppForm.dual ? 10 : 14,
                  crossAxisSpacing: 14,
                  mainAxisExtent: form == AppForm.pc ? 106 : 78,
                ),
                itemCount: items.length,
                itemBuilder: (context, i) => _WideBatchCard(
                  item: items[i],
                  busy: busy,
                  notifier: notifier,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 宽屏批量卡片（设计稿 .batch-card）：缩略图 + 文件名/格式体积 + 删除。
class _WideBatchCard extends StatelessWidget {
  const _WideBatchCard({
    required this.item,
    required this.busy,
    required this.notifier,
  });

  final BatchItem item;
  final bool busy;
  final BatchController notifier;

  @override
  Widget build(BuildContext context) {
    final pc = appFormOf(context) == AppForm.pc;
    final thumbSize = pc ? 72.0 : 56.0;
    return Container(
      padding: pc
          ? const EdgeInsets.symmetric(horizontal: 18, vertical: 16)
          : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFDFEFE), Color(0xFFF2F6F8)],
        ),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.line),
        boxShadow: AppTokens.shadows,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            child: Container(
              width: thumbSize,
              height: thumbSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppTokens.surface2,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                border: Border.all(color: const Color(0x3D2B8794)),
              ),
              child: item.previewPng == null
                  ? const LineDraw(
                      LineIcon.image,
                      size: 20,
                      color: AppTokens.ink4,
                    )
                  : Image.memory(
                      item.previewPng!,
                      width: thumbSize,
                      height: thumbSize,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    ),
            ),
          ),
          SizedBox(width: pc ? 14 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  item.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight(620),
                    color: AppTokens.ink1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _subtitleOf(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTokens.ink3,
                    fontFamily: AppTokens.monoFontFamily,
                    fontFamilyFallback: AppTokens.monoFontFallback,
                  ),
                ),
              ],
            ),
          ),
          if (!busy)
            IconButton(
              tooltip: '移除 ${item.fileName}',
              onPressed: () => notifier.removeItem(item.id),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              icon: const LineDraw(
                LineIcon.close,
                size: 18,
                color: AppTokens.ink3,
              ),
            ),
        ],
      ),
    );
  }
}

/// 宽屏空态右栏（设计稿 .batch-config）：可统一配置项 + 处理流程。
class _BatchEmptyInfo extends StatelessWidget {
  const _BatchEmptyInfo();

  @override
  Widget build(BuildContext context) {
    const configs = <(LineIcon, String, String)>[
      (LineIcon.swap, '输出格式', 'JPEG / PNG / BMP / WebP / TIFF / GIF'),
      (LineIcon.compress, '质量与体积', '质量滑杆 + 按目标体积压缩'),
      (LineIcon.ellipse, '基础调色', '亮度 / 对比度 / 饱和度'),
      (LineIcon.nickname, '文字水印', '位置 / 字号 / 透明度 / 颜色'),
      (LineIcon.annotate, '标注与动效', '统一套用，可导出动图'),
    ];
    const steps = <(String, String, String)>[
      ('1', '选择图片', '支持多选，长按可连续选择'),
      ('2', '统一配置', '格式 / 调色 / 水印一次设置'),
      ('3', '批量导出', '逐张确认保存位置并查看结果'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionLabel('批量可统一配置', top: 0),
              for (var i = 0; i < configs.length; i++)
                _InfoRow(
                  icon: configs[i].$1,
                  title: configs[i].$2,
                  subtitle: configs[i].$3,
                  divider: i != configs.length - 1,
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionLabel('处理流程', top: 0),
              for (var i = 0; i < steps.length; i++)
                _StepRow(
                  number: steps[i].$1,
                  title: steps[i].$2,
                  subtitle: steps[i].$3,
                  divider: i != steps.length - 1,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.divider,
  });

  final LineIcon icon;
  final String title;
  final String subtitle;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: divider
            ? const Border(bottom: BorderSide(color: AppTokens.line))
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppTokens.tintCyan, AppTokens.tintAmber],
              ),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(color: const Color(0x3D2B8794)),
            ),
            child: LineDraw(icon, size: 16, color: AppTokens.brandCyan),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight(620),
                    color: AppTokens.ink1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.5,
                    color: AppTokens.ink3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.title,
    required this.subtitle,
    required this.divider,
  });

  final String number;
  final String title;
  final String subtitle;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: divider
            ? const Border(bottom: BorderSide(color: AppTokens.line))
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppTokens.brandGradient,
              boxShadow: AppTokens.glowCyan,
            ),
            child: Text(
              number,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                fontFamily: AppTokens.monoFontFamily,
                fontFamilyFallback: AppTokens.monoFontFallback,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight(650),
                    color: AppTokens.ink1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.5,
                    color: AppTokens.ink3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfigCard extends StatelessWidget {
  const _ConfigCard({required this.config, required this.notifier});

  final BatchConfig config;
  final BatchController notifier;

  @override
  Widget build(BuildContext context) {
    final exportable = <ImageFormat>[
      ImageFormat.jpeg,
      ImageFormat.png,
      ImageFormat.bmp,
      ImageFormat.webp,
      ImageFormat.tiff,
      ImageFormat.gif,
    ].where(notifier.canExport).toList();

    // 主配置卡：输出格式 / 动图 / 质量 / 目标体积 / 基础调色
    final configCard = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 输出格式 chips：平铺换行（AppChipGroup 公共组件）；
          // 紧凑模式让 6 个格式尽量挤在一行
          const SectionLabel('输出格式', top: 0),
          AppChipGroup<ImageFormat>(
            values: exportable,
            labelOf: (f) => f.displayName,
            dense: true,
            selected: exportable.contains(config.targetFormat)
                ? config.targetFormat
                : exportable.first,
            onSelected: (f) =>
                notifier.updateConfig(config.copyWithTargetFormat(f)),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          if (config.targetFormat == ImageFormat.gif &&
              notifier.hasAnimatedItem &&
              notifier.canExportAnimation)
            AppSwitchRow(
              title: '导出为动图',
              subtitle: '保留源 GIF 的帧序与延时；关闭则只导出首帧',
              value: config.exportAnimation,
              onChanged: (on) =>
                  notifier.updateConfig(config.copyWith(exportAnimation: on)),
            ),
          // 质量参数只对 JPEG / WebP 有意义
          if (config.targetFormat == ImageFormat.jpeg ||
              config.targetFormat == ImageFormat.webp) ...[
            const SizedBox(height: AppTokens.spaceMd),
            AppSliderField(
              label: '质量',
              value: config.quality.toDouble(),
              min: 1,
              max: 100,
              divisions: 99,
              onChanged: (v) =>
                  notifier.updateConfig(config.copyWith(quality: v.round())),
            ),
          ],
          const SizedBox(height: AppTokens.spaceMd),
          AppSwitchRow(
            title: '按目标体积压缩',
            subtitle: config.targetKb == null
                ? '关闭：按上方质量导出'
                : '目标 ≤ ${config.targetKb} KB（有损格式）',
            value: config.targetKb != null,
            onChanged: (on) => notifier.updateConfig(
              on
                  ? config.copyWith(targetKb: 100)
                  : config.copyWith(clearTargetKb: true),
            ),
          ),
          if (config.targetKb != null)
            AppTextField(
              initialValue: '${config.targetKb}',
              label: '目标大小（KB）',
              keyboardType: TextInputType.number,
              inputAction: TextInputAction.done,
              onChanged: (v) {
                final kb = int.tryParse(v);
                if (kb != null && kb > 0) {
                  notifier.updateConfig(config.copyWith(targetKb: kb));
                }
              },
            ),
          const SizedBox(height: AppTokens.spaceMd),
          const SectionLabel('基础调色', bottom: AppTokens.spaceSm),
          // 调色滑条与质量栏同一套样式（AppSliderField）
          AppSliderField(
            label: '亮度',
            value: config.colorAdjust.brightness.toDouble(),
            min: -100,
            max: 100,
            divisions: 200,
            valueText: '${config.colorAdjust.brightness}',
            onChanged: (v) => notifier.updateConfig(
              config.copyWith(
                colorAdjust: config.colorAdjust.copyWith(brightness: v.round()),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.spaceXs),
          AppSliderField(
            label: '对比度',
            value: config.colorAdjust.contrast.toDouble(),
            min: -100,
            max: 100,
            divisions: 200,
            valueText: '${config.colorAdjust.contrast}',
            onChanged: (v) => notifier.updateConfig(
              config.copyWith(
                colorAdjust: config.colorAdjust.copyWith(contrast: v.round()),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.spaceXs),
          AppSliderField(
            label: '饱和度',
            value: config.colorAdjust.saturation.toDouble(),
            min: -100,
            max: 100,
            divisions: 200,
            valueText: '${config.colorAdjust.saturation}',
            onChanged: (v) => notifier.updateConfig(
              config.copyWith(
                colorAdjust: config.colorAdjust.copyWith(saturation: v.round()),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          Text(
            '调色 / 水印 / 标注的核心算法已就绪，批量统一套用。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
    final watermarkCard = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSwitchRow(
            title: '文字水印',
            subtitle: '开启后批量套用统一水印',
            value: config.watermark != null,
            onChanged: (on) => notifier.updateConfig(
              // copyWith 的 watermark 传 null 表示「不改」，需显式 clearWatermark 清除
              on
                  ? config.copyWith(
                      watermark: const TextWatermark(text: '图片格式工厂'),
                    )
                  : config.copyWith(clearWatermark: true),
            ),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          if (config.watermark != null) ...[
            AppTextField(
              initialValue: config.watermark!.text,
              label: '水印文字',
              onChanged: (v) => notifier.updateConfig(
                config.copyWith(watermark: config.watermark!.copyWithText(v)),
              ),
            ),
            const SizedBox(height: AppTokens.spaceSm),
            // 位置 chips：各方位 + 平铺（替代原「全屏重复」开关，排在最后）
            const SectionLabel('位置', bottom: AppTokens.spaceSm),
            Wrap(
              spacing: AppTokens.spaceSm,
              runSpacing: AppTokens.spaceSm,
              children: [
                for (final entry in _positionLabels.entries)
                  AppChoiceChip(
                    label: entry.value,
                    dense: true,
                    selected:
                        !config.watermark!.repeat &&
                        config.watermark!.position == entry.key,
                    onSelected: (_) => notifier.updateConfig(
                      config.copyWith(
                        watermark: config.watermark!.copyWith(
                          repeat: false,
                          position: entry.key,
                        ),
                      ),
                    ),
                  ),
                AppChoiceChip(
                  label: '全屏斜铺',
                  dense: true,
                  selected: config.watermark!.repeat,
                  onSelected: (_) => notifier.updateConfig(
                    config.copyWith(
                      watermark: config.watermark!.copyWith(repeat: true),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.spaceSm),
            AppSliderField(
              label: '字号',
              value: config.watermark!.fontSize.toDouble(),
              min: 12,
              max: 96,
              divisions: 84,
              valueText: '${config.watermark!.fontSize}',
              onChanged: (v) => notifier.updateConfig(
                config.copyWith(
                  watermark: config.watermark!.copyWith(fontSize: v.round()),
                ),
              ),
            ),
            const SizedBox(height: AppTokens.spaceXs),
            AppSliderField(
              label: '透明度',
              hint: '（值越小越透明）',
              value: config.watermark!.opacity.toDouble(),
              min: 10,
              max: 100,
              divisions: 90,
              valueText: '${config.watermark!.opacity}',
              onChanged: (v) => notifier.updateConfig(
                config.copyWith(
                  watermark: config.watermark!.copyWith(opacity: v.round()),
                ),
              ),
            ),
            const SizedBox(height: AppTokens.spaceSm),
            const SectionLabel('颜色', bottom: AppTokens.spaceSm),
            Wrap(
              spacing: AppTokens.spaceSm,
              children: [
                for (final color in _watermarkColors)
                  _ColorSwatch(
                    color: Color(color),
                    selected: config.watermark!.colorArgb == color,
                    onTap: () => notifier.updateConfig(
                      config.copyWith(
                        watermark: config.watermark!.copyWith(colorArgb: color),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [configCard, const SizedBox(height: 14), watermarkCard],
    );
  }
}

/// 水印颜色色块：21px 圆形色点，选中时外加青色描边（设计稿 .color-dots）。
class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        padding: const EdgeInsets.all(2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? AppTokens.brandCyan : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0x4D1E3C48)),
          ),
        ),
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.state});

  final BatchState state;

  @override
  Widget build(BuildContext context) {
    final p = state.progress;
    final total = p?.total ?? state.items.length;
    final done = p?.done ?? 0;
    final fraction = p?.fraction ?? (total == 0 ? 0.0 : done / total);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '正在处理 $done/$total',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight(620),
                    color: AppTokens.ink1,
                  ),
                ),
              ),
              Text(
                '${(fraction * 100).round()}%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTokens.brandCyan,
                  fontFamily: AppTokens.monoFontFamily,
                  fontFamilyFallback: AppTokens.monoFontFallback,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AppProgressBar(value: fraction),
          if (p?.currentName != null) ...[
            const SizedBox(height: 8),
            Text(
              '当前：${p!.currentName}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.state});

  final BatchState state;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '完成：成功 ${state.successCount}，失败 ${state.failCount}',
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight(650),
                color: AppTokens.ink1,
              ),
            ),
          ),
          for (var i = 0; i < state.results.length; i++)
            _ResultRow(
              result: state.results[i],
              divider: i != state.results.length - 1,
            ),
        ],
      ),
    );
  }
}

/// 结果行（设计稿 .result-card .list-row）：成功绿 / 失败红图标底。
class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.result, required this.divider});

  final BatchItemResult result;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final ok = result.isSuccess;
    final color = ok ? AppTokens.success : AppTokens.danger;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: BoxDecoration(
        border: divider
            ? const Border(bottom: BorderSide(color: AppTokens.line))
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(color: const Color(0x3D2B8794)),
            ),
            child: LineDraw(
              ok ? LineIcon.check : LineIcon.alert,
              size: 19,
              color: color,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.item.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight(620),
                    color: AppTokens.ink1,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  ok
                      ? (result.savedPath == null
                            ? '已保存'
                            : displaySavedPath(result.savedPath))
                      : '${result.error}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.45,
                    color: AppTokens.ink3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 字节数的人类可读格式。
String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(2)} MB';
}
