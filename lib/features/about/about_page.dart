import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_info.dart';
import '../../app/router.dart';
import '../../app/native_licenses.dart';
import '../../core/log/app_logger.dart';
import '../../ui/app_tokens.dart';
import '../../ui/components.dart';

/// 关于页（PRD 十三、十六章）：版本、隐私说明、开源许可、诊断日志入口。
///
/// 隐私说明与许可声明是 Windows Store / 各 Android 应用市场的上架硬要求，
/// 即使应用完全离线也必须提供，因此放在显眼位置而不是折叠起来。
class AboutPage extends ConsumerStatefulWidget {
  const AboutPage({super.key});

  @override
  ConsumerState<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends ConsumerState<AboutPage> {
  /// 原生库列表弹窗：与设计稿一致以一行入口打开，
  /// 列表内每项可再点开查看许可全文。
  Future<void> _showNativeLicenseList() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          side: const BorderSide(color: AppTokens.line),
        ),
        backgroundColor: AppTokens.surface1,
        title: const Text('原生库许可'),
        content: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final lib in nativeLibraryLicenses)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${lib.name} ${lib.version}'),
                  subtitle: Text('${lib.license} · ${lib.purpose}'),
                  trailing: const Icon(
                    Icons.chevron_right,
                    size: 16,
                    color: AppTokens.ink4,
                  ),
                  onTap: () {
                    Navigator.of(context).pop();
                    _showNativeLicense(lib);
                  },
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  /// 展示原生库的许可全文（LGPL-3.0 要求分发时附许可文本）。
  Future<void> _showNativeLicense(NativeLibraryLicense lib) async {
    final messenger = ScaffoldMessenger.of(context);
    String text;
    try {
      text = await rootBundle.loadString(lib.assetPath);
    } catch (e, st) {
      AppLogger.error('读取许可全文失败', name: 'about', error: e, stackTrace: st);
      messenger.showSnackBar(const SnackBar(content: Text('许可文本读取失败')));
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          side: const BorderSide(color: AppTokens.line),
        ),
        backgroundColor: AppTokens.surface1,
        title: Text('${lib.name} ${lib.version}'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: const TextStyle(fontSize: 11, height: 1.4),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('关于'), leading: const AppBackButton()),
      body: AppScreen(
        padding: EdgeInsets.zero,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(AppTokens.spaceLg),
              children: [
                // 设计稿（about.html）：版本卡含 应用名/版本 + 作者 两行，行间分割线；
                // 卡片水平内边距 16px（对应 .card 的四周内边距），行自身只留竖向 13px
                const AppCard(
                  padding: EdgeInsets.fromLTRB(
                    AppTokens.spaceLg,
                    AppTokens.spaceXs,
                    AppTokens.spaceLg,
                    AppTokens.spaceXs,
                  ),
                  child: Column(
                    children: [
                      AppListTile(
                        icon: Icons.photo_size_select_large,
                        title: appName,
                        subtitle: '版本 $appVersionLabel',
                        divider: true,
                      ),
                      AppListTile(
                        icon: Icons.person_outline,
                        title: '作者',
                        subtitle: '鹏多多',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppTokens.spaceLg),
                const SectionLabel('隐私说明'),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final point in privacyPoints)
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: AppTokens.spaceSm,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.check,
                                size: 16,
                                color: AppTokens.brandPrimary,
                              ),
                              const SizedBox(width: AppTokens.spaceSm),
                              Expanded(
                                child: Text(
                                  point,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppTokens.spaceLg),
                const SectionLabel('诊断日志'),
                // 设计稿 .about-list-card：左右 16px、上下 0，行自身竖向 13px
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.spaceLg,
                  ),
                  child: AppListTile(
                    icon: Icons.description_outlined,
                    title: '诊断日志',
                    subtitle: '操作记录 · 最近 3 次会话',
                    trailing: const Icon(
                      Icons.chevron_right,
                      size: 16,
                      color: AppTokens.ink4,
                    ),
                    onTap: () => context.push(AppRoutes.logs),
                  ),
                ),
                const SizedBox(height: AppTokens.spaceLg),
                const SectionLabel('开源许可'),
                AppCard(
                  padding: const EdgeInsets.fromLTRB(
                    AppTokens.spaceLg,
                    AppTokens.spaceXs,
                    AppTokens.spaceLg,
                    AppTokens.spaceXs,
                  ),
                  child: Column(
                    children: [
                      AppListTile(
                        icon: Icons.description_outlined,
                        title: '第三方组件许可',
                        subtitle: 'Flutter、image、file_selector 等',
                        trailing: const Icon(
                          Icons.chevron_right,
                          size: 16,
                          color: AppTokens.ink4,
                        ),
                        divider: true,
                        onTap: () => showLicensePage(
                          context: context,
                          applicationName: appName,
                          applicationVersion: appVersionLabel,
                        ),
                      ),
                      AppListTile(
                        icon: Icons.extension_outlined,
                        title: '原生库许可',
                        subtitle: 'Windows 端随包分发的编解码库',
                        trailing: const Icon(
                          Icons.chevron_right,
                          size: 16,
                          color: AppTokens.ink4,
                        ),
                        onTap: _showNativeLicenseList,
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
