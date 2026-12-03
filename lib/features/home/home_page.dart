import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../ui/app_tokens.dart';
import '../../ui/line_icon.dart';

/// 首页：纯功能入口（设计稿 home.html / 设计规范 08 节）。
///
/// 首页只放各功能入口卡片，不再集中导入图片；用户点击功能卡片直接进入
/// 对应功能页，在功能页内选择要处理的图片（进入即选图，数据不跨功能共享）。
///
/// 格式转换与图片压缩是同一个导出面板（参数同屏、一次编码，PRD 四章首 /
/// 五.6），仅入口文案不同。
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('图片格式工厂'),
        actions: [
          IconButton(
            tooltip: '关于',
            onPressed: () => context.push(AppRoutes.about),
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(AppTokens.spaceLg),
            children: [
              const _FeatureGrid(),
              const SizedBox(height: 30),
              const _HomeSign(),
            ],
          ),
        ),
      ),
    );
  }
}

/// 功能入口数据：图标 / 标题 / 英文小标 / 路由 / 彩色渐变。
class _Entry {
  const _Entry(this.icon, this.title, this.tag, this.route, this.colors,
      {this.query});

  final LineIcon icon;
  final String title;
  final String tag;
  final String route;

  /// 附加路由查询参数（如导出面板的 `entry=compress`），null 则不带参数。
  final String? query;

  /// 设计稿首页专属彩色渐变（140deg，青/靛/紫按功能区分）。
  final List<Color> colors;
}

const _entries = <_Entry>[
  _Entry(LineIcon.batch, '批量处理', 'BATCH', AppRoutes.pipeline, [
    Color(0xFF3FD6D0),
    Color(0xFF2AA7B5),
  ]),
  _Entry(LineIcon.crop, '裁剪', 'CROP', AppRoutes.crop, [
    Color(0xFF5B6EE8),
    Color(0xFF3D47A8),
  ]),
  _Entry(LineIcon.image, '尺寸与比例', 'RESIZE', AppRoutes.resize, [
    Color(0xFF7A6EE8),
    Color(0xFF55309A),
  ]),
  _Entry(LineIcon.swap, '格式转换', 'CONVERT', AppRoutes.exportPanel, [
    Color(0xFF3FB8D8),
    Color(0xFF2E6FA8),
  ]),
  _Entry(LineIcon.compress, '图片压缩', 'COMPRESS', AppRoutes.exportPanel, [
    Color(0xFF4FC9A8),
    Color(0xFF2F8F86),
  ], query: 'compress'),
  _Entry(LineIcon.annotate, '标注与打码', 'ANNOTATE', AppRoutes.annotate, [
    Color(0xFF9A6EE8),
    Color(0xFF6B3F9E),
  ]),
];

class _FeatureGrid extends StatelessWidget {
  const _FeatureGrid();

  @override
  Widget build(BuildContext context) {
    // 卡高 = 15×2 上下内边距 + 46 图标（设计稿 .home-screen .feature）
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 11,
      crossAxisSpacing: 11,
      mainAxisExtent: 76,
      childAspectRatio: 1,
      children: [
        for (final entry in _entries)
          _FeatureCard(
            icon: entry.icon,
            title: entry.title,
            tag: entry.tag,
            colors: entry.colors,
            onTap: () => context.push(
              entry.query == null
                  ? entry.route
                  : '${entry.route}?entry=${entry.query}',
            ),
          ),
      ],
    );
  }
}

class _FeatureCard extends StatefulWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.tag,
    required this.colors,
    required this.onTap,
  });

  final LineIcon icon;
  final String title;
  final String tag;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  State<_FeatureCard> createState() => _FeatureCardState();
}

class _FeatureCardState extends State<_FeatureCard> {
  // 按压状态由 InkWell 统一驱动：单一手势识别器，命中即反馈；
  // 之前外层 PressScale 与内层 InkWell 双识别器竞争，点击响应迟滞
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _down ? 0.97 : 1,
      duration: AppTokens.durationFast,
      curve: AppTokens.ease,
      // 卡片装饰画在 InkWell 的 Ink 上，整张卡（含内边距区）都在命中范围内；
      // 之前装饰在外层 AppCard、InkWell 包在 Padding 内，点边缘无响应
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          child: Ink(
            decoration: BoxDecoration(
              color: AppTokens.surface1,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              border: Border.all(color: AppTokens.line),
              boxShadow: AppTokens.shadows,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
            child: Row(
              children: [
                // 彩色渐变图标容器：46×46 / 圆角 14 / 白色线性图标 23px
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: widget.colors,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: const Border(
                      top: BorderSide(color: Color(0x59FFFFFF)),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x29330867),
                        blurRadius: 12,
                        offset: Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Center(
                    child: LineDraw(widget.icon, size: 23, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.25,
                          fontWeight: FontWeight(650),
                          color: AppTokens.ink1,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.tag,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9.5,
                          height: 1.15,
                          fontWeight: FontWeight(650),
                          letterSpacing: 1.1,
                          color: AppTokens.ink4,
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
    );
  }
}

/// 底部标语（设计稿 .home-sign）。
class _HomeSign extends StatelessWidget {
  const _HomeSign();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text(
        '让每一张图片，刚刚好',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight(540),
          letterSpacing: 0.3,
          color: AppTokens.ink4,
        ),
      ),
    );
  }
}
