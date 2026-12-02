import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/batch/batch_models.dart';
import '../../core/image/image_format.dart';
import '../../core/image/watermark.dart';
import '../../ui/app_tokens.dart';
import '../../ui/components.dart';
import 'batch_controller.dart';

const _positionLabels = <WatermarkPosition, String>{
  WatermarkPosition.topLeft: '左上',
  WatermarkPosition.topRight: '右上',
  WatermarkPosition.bottomLeft: '左下',
  WatermarkPosition.bottomRight: '右下',
  WatermarkPosition.center: '居中',
};

const _watermarkColors = <String, int>{
  '白': 0xFFFFFFFF,
  '黑': 0xFF000000,
  '红': 0xFFFF0000,
  '蓝': 0xFF2196F3,
};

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
        actions: [
          if (state.stage == BatchStage.running)
            IconButton(
              tooltip: '取消',
              icon: const Icon(Icons.cancel_outlined),
              onPressed: notifier.cancel,
            ),
        ],
      ),
      // 读取 / 解码缩略图期间与裁剪页一致：整页线性进度 + 文案
      body: state.stage == BatchStage.picking
          ? const AppBusyState(label: '正在读取图片…')
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(AppTokens.spaceLg),
                  children: [
                    _PickerCard(state: state, notifier: notifier),
                    const SizedBox(height: AppTokens.spaceLg),
                    if (state.stage == BatchStage.configuring) ...[
                      _ConfigCard(config: state.config, notifier: notifier),
                      const SizedBox(height: AppTokens.spaceLg),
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
              Expanded(
                child: Text(
                  '选择图片',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: AppTokens.spaceSm),
              // 空态按设计稿不放按钮，选图区即入口
              if (!isEmpty)
                GradientButton.icon(
                  onPressed: state.busy ? null : notifier.pickImages,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('继续添加'),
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
                '多图一次配置：格式/调色/水印/标注，可导出动图',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTokens.ink3,
                    ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: AppTokens.spaceSm),
              child: AppPickEmpty(
                message: '选择多张图片批量处理',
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
                style: const TextStyle(color: AppTokens.brandPurple),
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
                divider: true,
                trailing: state.busy
                    ? null
                    : IconButton(
                        tooltip: '移除 ${i.fileName}',
                        icon: const Icon(Icons.close_outlined),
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
      ImageFormat.png,
      ImageFormat.jpeg,
      ImageFormat.bmp,
      ImageFormat.webp,
      ImageFormat.tiff,
      ImageFormat.gif,
    ].where(notifier.canExport).toList();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelectField<ImageFormat>(
            label: '目标格式',
            value: exportable.contains(config.targetFormat)
                ? config.targetFormat
                : exportable.first,
            items: [
              for (final f in exportable)
                DropdownMenuItem(value: f, child: Text(f.displayName)),
            ],
            onChanged: (v) {
              if (v != null) {
                notifier.updateConfig(config.copyWithTargetFormat(v));
              }
            },
          ),
          const SizedBox(height: AppTokens.spaceMd),
          if (config.targetFormat == ImageFormat.gif &&
              notifier.hasAnimatedItem &&
              notifier.canExportAnimation)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('导出为动图'),
              subtitle: const Text('保留源 GIF 的帧序与延时；关闭则只导出首帧'),
              value: config.exportAnimation,
              onChanged: (on) =>
                  notifier.updateConfig(config.copyWith(exportAnimation: on)),
            ),
          const SizedBox(height: AppTokens.spaceMd),
          Row(
            children: [
              const Text('JPEG/WebP 质量'),
              const Spacer(),
              Text(
                '${config.quality}',
                style: const TextStyle(
                  color: AppTokens.brandPurple,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Slider(
            value: config.quality.toDouble(),
            min: 1,
            max: 100,
            divisions: 99,
            onChanged: (v) =>
                notifier.updateConfig(config.copyWith(quality: v.round())),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('按目标体积压缩'),
            subtitle: Text(
              config.targetKb == null
                  ? '关闭：按上方质量导出'
                  : '目标 ≤ ${config.targetKb} KB（有损格式）',
            ),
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
          _ColorSlider(
            label: '亮度',
            value: config.colorAdjust.brightness,
            onChanged: (v) => notifier.updateConfig(
              config.copyWith(
                colorAdjust: config.colorAdjust.copyWith(brightness: v),
              ),
            ),
          ),
          _ColorSlider(
            label: '对比度',
            value: config.colorAdjust.contrast,
            onChanged: (v) => notifier.updateConfig(
              config.copyWith(
                colorAdjust: config.colorAdjust.copyWith(contrast: v),
              ),
            ),
          ),
          _ColorSlider(
            label: '饱和度',
            value: config.colorAdjust.saturation,
            onChanged: (v) => notifier.updateConfig(
              config.copyWith(
                colorAdjust: config.colorAdjust.copyWith(saturation: v),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('文字水印'),
            value: config.watermark != null,
            onChanged: (on) => notifier.updateConfig(
              config.copyWith(
                watermark: on ? const TextWatermark(text: '图片格式工厂') : null,
              ),
            ),
          ),
          if (config.watermark != null) ...[
            AppTextField(
              initialValue: config.watermark!.text,
              label: '水印文字',
              onChanged: (v) => notifier.updateConfig(
                config.copyWith(watermark: config.watermark!.copyWithText(v)),
              ),
            ),
            const SizedBox(height: AppTokens.spaceSm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('全屏重复（平铺）'),
              subtitle: const Text('开启后忽略下方位置'),
              value: config.watermark!.repeat,
              onChanged: (on) => notifier.updateConfig(
                config.copyWith(
                  watermark: config.watermark!.copyWith(repeat: on),
                ),
              ),
            ),
            if (!config.watermark!.repeat)
              AppSelectField<WatermarkPosition>(
                label: '位置',
                value: config.watermark!.position,
                items: [
                  for (final p in WatermarkPosition.values)
                    DropdownMenuItem(
                      value: p,
                      child: Text(_positionLabels[p]!),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) {
                    notifier.updateConfig(
                      config.copyWith(
                        watermark: config.watermark!.copyWith(position: v),
                      ),
                    );
                  }
                },
              ),
            Text('字号：${config.watermark!.fontSize}'),
            Slider(
              value: config.watermark!.fontSize.toDouble(),
              min: 12,
              max: 96,
              divisions: 84,
              onChanged: (v) => notifier.updateConfig(
                config.copyWith(
                  watermark: config.watermark!.copyWith(fontSize: v.round()),
                ),
              ),
            ),
            Text('透明度：${config.watermark!.opacity}%'),
            Slider(
              value: config.watermark!.opacity.toDouble(),
              min: 10,
              max: 100,
              divisions: 90,
              onChanged: (v) => notifier.updateConfig(
                config.copyWith(
                  watermark: config.watermark!.copyWith(opacity: v.round()),
                ),
              ),
            ),
            Text('颜色', style: Theme.of(context).textTheme.bodySmall),
            Wrap(
              spacing: AppTokens.spaceSm,
              children: [
                for (final entry in _watermarkColors.entries)
                  AppChoiceChip(
                    label: entry.key,
                    selected: config.watermark!.colorArgb == entry.value,
                    onSelected: (_) => notifier.updateConfig(
                      config.copyWith(
                        watermark: config.watermark!.copyWith(
                          colorArgb: entry.value,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppTokens.spaceSm),
          Text(
            '调色/水印/标注的核心算法已就绪，批量统一套用。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _ColorSlider extends StatelessWidget {
  const _ColorSlider({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 64, child: Text(label)),
        Expanded(
          child: Slider(
            value: value.toDouble(),
            min: -100,
            max: 100,
            divisions: 200,
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
        SizedBox(width: 40, child: Text('$value', textAlign: TextAlign.end)),
      ],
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
          LinearProgressIndicator(value: p?.fraction ?? 0),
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
              icon: r.isSuccess ? Icons.check_circle : Icons.error_outline,
              iconColor: r.isSuccess ? AppTokens.success : AppTokens.danger,
              title: r.item.fileName,
              subtitle: r.isSuccess ? (r.savedPath ?? '已保存') : '${r.error}',
              divider: true,
            ),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          GradientButton.icon(
            onPressed: notifier.reset,
            icon: const Icon(Icons.add),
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
