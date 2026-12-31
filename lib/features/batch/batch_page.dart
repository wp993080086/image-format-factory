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
      appBar: AppBar(
        title: const Text('批量处理'),
        leading: const AppBackButton(),
        actions: [
          if (state.stage == BatchStage.running)
            IconButton(
              tooltip: '取消',
              icon: const LineDraw(
                LineIcon.cancel,
                size: 22,
                color: AppTokens.ink2,
              ),
              onPressed: notifier.cancel,
            ),
        ],
      ),
      // 读取 / 解码缩略图期间与裁剪页一致：整页线性进度 + 文案
      body: AppScreen(
        padding: EdgeInsets.zero,
        child: state.stage == BatchStage.picking
            ? const AppBusyState(label: '正在读取图片…')
            : AppContent(
                child: ListView(
                  padding: const EdgeInsets.all(AppTokens.spaceLg),
                  children: [
                    _PickerCard(state: state, notifier: notifier),
                    const SizedBox(height: 14),
                    if (state.stage == BatchStage.configuring) ...[
                      _ConfigCard(config: state.config, notifier: notifier),
                      // 任一源图含 HDR 增益图时提示：重编码导出只保留 SDR 画面
                      if (state.items.any((i) => i.hasHdrGainMap)) ...[
                        const SizedBox(height: AppTokens.spaceMd),
                        const AppHintBar(text: 'HDR Vivid 不会保留'),
                      ],
                      const SizedBox(height: 14),
                      GradientButton(
                        onPressed: notifier.run,
                        child: Text('批量导出（${state.items.length} 张）'),
                      ),
                    ],
                    if (state.stage == BatchStage.running) ...[
                      _ProgressCard(state: state),
                    ],
                    if (state.stage == BatchStage.done) ...[
                      _ResultCard(state: state, notifier: notifier),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

class _PickerCard extends StatelessWidget {
  const _PickerCard({required this.state, required this.notifier});

  final BatchState state;
  final BatchController notifier;

  @override
  Widget build(BuildContext context) {
    // 设计稿（batch.html）：空态 = 标题 + 卡内选图区；编辑态 = 标题 + 继续添加 + 列表
    final isEmpty = state.items.isEmpty;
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
              // 空态按设计稿不放按钮，选图区即入口
              if (!isEmpty)
                GradientButton.icon(
                  onPressed: state.busy ? null : notifier.pickImages,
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
          // 批量入口的描述下沉到选图卡片：未选图时展示能力说明，选完即隐藏。
          if (isEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.spaceXs),
              child: Text(
                '多图一次配置：格式 / 调色 / 水印 / 标注，可导出动图',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppTokens.ink3),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.spaceSm),
              child: AppPickEmpty(
                message: '选择图片批量处理，长按可选择多张',
                height: 130,
                bordered: false,
                onTap: state.busy ? null : notifier.pickImages,
              ),
            ),
          ],
          if (state.skippedDuplicates > 0)
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.spaceSm),
              child: Text(
                '已跳过 ${state.skippedDuplicates} 张重复图片',
                style: const TextStyle(color: AppTokens.brandPrimary),
              ),
            ),
          if (!isEmpty) ...[
            const Divider(height: AppTokens.spaceXxl),
            const SectionLabel('已选图片', bottom: AppTokens.spaceXs),
            ...state.items.map(
              (i) => AppImageTile(
                previewPng: i.previewPng,
                title: i.fileName,
                subtitle:
                    '${i.format?.displayName ?? '未知格式'} · '
                    '${_formatBytes(i.sourceBytes.length)}'
                    '${i.animated ? ' · 动图' : ''}',
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                divider: true,
                trailing: state.busy
                    ? null
                    : IconButton(
                        tooltip: '移除 ${i.fileName}',
                        icon: const LineDraw(
                          LineIcon.close,
                          size: 19,
                          color: AppTokens.ink3,
                        ),
                        onPressed: () => notifier.removeItem(i.id),
                      ),
              ),
            ),
          ],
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
          const SectionLabel('输出格式'),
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
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('正在处理 ${p?.done ?? 0}/${p?.total ?? state.items.length}'),
          const SizedBox(height: AppTokens.spaceSm),
          AppProgressBar(value: p?.fraction ?? 0),
          if (p?.currentName != null) ...[
            const SizedBox(height: AppTokens.spaceSm),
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
  const _ResultCard({required this.state, required this.notifier});

  final BatchState state;
  final BatchController notifier;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '完成：成功 ${state.successCount}，失败 ${state.failCount}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppTokens.spaceSm),
          ...state.results.map(
            (r) => AppListTile(
              lineIcon: r.isSuccess ? LineIcon.check : LineIcon.alert,
              iconColor: r.isSuccess ? AppTokens.success : AppTokens.danger,
              title: r.item.fileName,
              subtitle: r.isSuccess
                  ? (r.savedPath == null
                        ? '已保存'
                        : displaySavedPath(r.savedPath))
                  : '${r.error}',
              divider: true,
            ),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          GradientButton.icon(
            onPressed: notifier.reset,
            icon: const LineDraw(LineIcon.plus, size: 17, color: Colors.white),
            label: const Text('处理下一批'),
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
