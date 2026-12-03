import 'package:bot_toast/bot_toast.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/about/about_page.dart';
import '../features/annotate/annotate_page.dart';
import '../features/batch/batch_page.dart';
import '../features/crop/crop_page.dart';
import '../features/editor/editor_controller.dart';
import '../features/export/export_page.dart';
import '../features/home/home_page.dart';
import '../features/resize/resize_page.dart';

abstract final class AppRoutes {
  static const home = '/';
  static const crop = '/crop';
  static const resize = '/resize';

  /// 导出面板：格式转换与压缩合并为同一页面（PRD 四 / 五章、十三章）；
  /// 功能页（裁剪/尺寸/标注）导出时带 `?from=` 复用同一页面。
  static const exportPanel = '/export';

  /// 标注页（v0.5 / M3）：七类标注 + 拖动定位 + 手柄调整。
  static const annotate = '/annotate';

  /// 批量流水线入口（v0.5 / M3）：单图是 N=1 的特例。
  static const pipeline = '/pipeline';

  /// 关于页：版本、隐私说明、开源许可、诊断日志（PRD 十三 / 十六章）。
  static const about = '/about';
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.home,
    // bot_toast 需要路由观察者感知页面切换（居中轻提示）
    observers: [BotToastNavigatorObserver()],
    routes: [
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const HomePage(),
      ),
      GoRoute(
        path: AppRoutes.crop,
        builder: (context, state) => const CropPage(),
      ),
      GoRoute(
        path: AppRoutes.resize,
        builder: (context, state) => const ResizePage(),
      ),
      GoRoute(
        path: AppRoutes.exportPanel,
        builder: (context, state) {
          // ?from=<feature>：延续来源功能的编辑会话（裁剪/尺寸/标注导出）
          final from = switch (state.uri.queryParameters['from']) {
            'crop' => EditorFeature.crop,
            'resize' => EditorFeature.resize,
            'annotate' => EditorFeature.annotate,
            _ => null,
          };
          // 功能页导出统一显示「导出」；首页「图片压缩」入口跟随入口文案
          final title = from != null
              ? '导出'
              : state.uri.queryParameters['entry'] == 'compress'
                  ? '图片压缩'
                  : '格式转换';
          return ExportPage(source: from, title: title);
        },
      ),
      GoRoute(
        path: AppRoutes.annotate,
        builder: (context, state) => const AnnotatePage(),
      ),
      GoRoute(
        path: AppRoutes.pipeline,
        builder: (context, state) => const BatchPage(),
      ),
      GoRoute(
        path: AppRoutes.about,
        builder: (context, state) => const AboutPage(),
      ),
    ],
  );
});
