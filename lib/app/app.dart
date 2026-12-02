import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/editor/editor_controller.dart';
import 'router.dart';
import 'shortcuts.dart';
import 'theme.dart';

/// 当前路由对应的编辑会话；不在功能页时返回 null（数据隔离，设计规范 08 节）。
EditorFeature? _featureOfLocation(Uri uri) {
  switch (uri.path) {
    case AppRoutes.crop:
      return EditorFeature.crop;
    case AppRoutes.resize:
      return EditorFeature.resize;
    case AppRoutes.annotate:
      return EditorFeature.annotate;
    case AppRoutes.exportPanel:
      // 导出面板跟随 ?from= 的来源会话；独立进入时用导出会话
      return switch (uri.queryParameters['from']) {
        'crop' => EditorFeature.crop,
        'resize' => EditorFeature.resize,
        'annotate' => EditorFeature.annotate,
        _ => EditorFeature.export,
      };
    default:
      return null;
  }
}

/// 当前页面完整地址（含 query）。
///
/// `currentConfiguration.uri` 不包含 imperative push（context.push）产生的
/// 顶层匹配，要取 [ImperativeRouteMatch] 内层 matches 的 uri 才拿得到
/// `?from=` 这类查询参数。
Uri _currentUri(GoRouter router) {
  final config = router.routerDelegate.currentConfiguration;
  final last = config.lastOrNull;
  if (last is ImperativeRouteMatch) return last.matches.uri;
  return config.uri;
}

/// 图片格式工厂应用根组件。
class ImageFormatFactoryApp extends ConsumerWidget {
  const ImageFormatFactoryApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: '图片格式工厂',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('zh', 'CN')],
      locale: const Locale('zh', 'CN'),
      routerConfig: router,
      // 全局快捷键挂在 Navigator 之上，覆盖所有页面（PRD 九.6）；
      // 最外层再包 BotToastInit 提供居中轻提示的 Overlay
      builder: (context, child) => BotToastInit()(
        context,
        Shortcuts(
          shortcuts: appShortcuts,
          child: Actions(
            actions: <Type, Action<Intent>>{
              OpenImageIntent: CallbackAction<OpenImageIntent>(
                onInvoke: (_) {
                  // Ctrl+O 只对当前功能页生效；首页无图片上下文，忽略
                  final feature = _featureOfLocation(_currentUri(router));
                  if (feature != null) {
                    ref
                        .read(editorControllerProvider(feature).notifier)
                        .pickAndLoad();
                  }
                  return null;
                },
              ),
              AppEscapeIntent: CallbackAction<AppEscapeIntent>(
                onInvoke: (_) {
                  // 能退就退；首页无可退时保持原地，不触发系统退出
                  if (router.canPop()) router.pop();
                  return null;
                },
              ),
            },
            child: Focus(
              // 全局快捷键需要一个落在 Shortcuts 子树内的焦点节点，
              // 否则首页等无输入控件的地方按键无人接收
              autofocus: true,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}
