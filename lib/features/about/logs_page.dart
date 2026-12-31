import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_info.dart';
import '../../core/di/providers.dart';
import '../../core/log/app_logger.dart';
import '../../core/log/log_file.dart';
import '../../core/log/log_retention.dart';
import '../../core/platform/app_platform.dart';
import '../../services/file/export_service.dart';
import '../../ui/app_tokens.dart';
import '../../ui/components.dart';
import '../../ui/line_icon.dart';
import '../../ui/responsive.dart';

/// 诊断日志页（design/logs.html）：会话分组 + 时间轴日志 + 导出。
///
/// 只展示本机日志：当前会话来自内存环形缓冲，历史会话来自落盘文件，
/// 均不联网。日志行是 `HH:MM:SS.mmm [LEVEL] message (name) | data` 纯文本，
/// 本页只做解析展示，不改变数据层格式。
class LogsPage extends ConsumerStatefulWidget {
  const LogsPage({super.key});

  @override
  ConsumerState<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends ConsumerState<LogsPage> {
  late final List<_Session> _sessions;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _sessions = [
      _Session(
        label: '当前会话',
        now: true,
        start: '本次启动',
        entries: AppLogger.buffer.lines.map(_parse).whereType<_Entry>().toList()
          ..sort((a, b) => b.time.compareTo(a.time)),
      ),
    ];
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final names = recentLogFiles(
        await listLogFiles(),
        sessions: logSessionsKept,
      ).where((name) => name != AppLogger.sessionFile).toList();
      final loaded = <_Session>[];
      for (final name in names) {
        final text = await readLogFile(name);
        if (text == null) continue;
        final entries =
            text.split('\n').map(_parse).whereType<_Entry>().toList()
              ..sort((a, b) => b.time.compareTo(a.time));
        if (entries.isEmpty) continue;
        loaded.add(_Session(label: name, entries: entries));
      }
      if (!mounted) return;
      setState(() => _sessions.addAll(loaded));
    } catch (_) {
      // 历史读取失败只保留当前会话，不影响页面可用性
    }
  }

  /// 解析 `HH:MM:SS.mmm [LEVEL] message (name) | data`。
  _Entry? _parse(String line) {
    final match = RegExp(
      r'^(\d{2}:\d{2}:\d{2})\.(\d{3}) \[(\w+)\] (.+)$',
    ).firstMatch(line.trim());
    if (match == null) return null;
    final time = '${match.group(1)}';
    final level = match.group(3)!;
    var rest = match.group(4)!;
    String? data;
    final dataAt = rest.indexOf(' | ');
    if (dataAt >= 0) {
      data = rest.substring(dataAt + 3).trim();
      rest = rest.substring(0, dataAt).trim();
    }
    final nameAt = rest.lastIndexOf(' (');
    String? name;
    if (nameAt >= 0 && rest.endsWith(')')) {
      name = rest.substring(nameAt + 2, rest.length - 1);
      rest = rest.substring(0, nameAt).trim();
    }
    final type = _typeOf(level, name, rest);
    return _Entry(
      time: time,
      type: type,
      title: rest,
      detail: data ?? (name != null ? '来源 $name' : null),
    );
  }

  _LogType _typeOf(String level, String? name, String message) {
    if (level == 'ERROR' || level == 'WARN') return _LogType.action;
    if (message.contains('启动') || name == 'system') return _LogType.system;
    if (name == 'nav' || message.contains('进入') || message.contains('页面')) {
      return _LogType.page;
    }
    if (message.contains('点击')) return _LogType.tap;
    return _LogType.action;
  }

  /// 排障时最需要的前置信息。
  String get _diagnosticHeader =>
      '$appName $appVersionLabel\n'
      '运行平台：${AppPlatform.current.displayName}';

  /// `imageformatfactory-log-20261111-101500.txt`
  String get _diagnosticFileName {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${two(now.month)}${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}${two(now.second)}';
    return 'imageformatfactory-log-$stamp.txt';
  }

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final text = await ref.read(diagnosticsProvider)(
        header: _diagnosticHeader,
      );
      final result = await ref
          .read(exportServiceProvider)
          .saveAs(
            suggestedName: _diagnosticFileName,
            bytes: Uint8List.fromList(utf8.encode(text)),
            extensions: const ['txt'],
            label: '文本文件',
            mimeTypes: const ['text/plain'],
          );
      // 用户取消保存面板：什么都不做，不算失败
      if (result == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('诊断日志已保存：${displaySavedPath(result.savedPath)}'),
        ),
      );
    } catch (e, st) {
      AppLogger.error('导出诊断日志失败', name: 'logs', error: e, stackTrace: st);
      messenger.showSnackBar(const SnackBar(content: Text('导出失败，请重试')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  int get _total => _sessions.fold(0, (sum, s) => sum + s.entries.length);

  @override
  Widget build(BuildContext context) {
    final phone = appFormOf(context) == AppForm.phone;
    return Scaffold(
      appBar: AppAppBar(
        title: '诊断日志',
        height: appBarHeightOf(context),
        leading: const AppBackButton(),
        actions: [
          AppBarActionButton(
            tooltip: '导出日志',
            icon: LineIcon.download,
            onPressed: _exporting ? null : _export,
          ),
        ],
      ),
      body: AppScreen(
        padding: EdgeInsets.zero,
        child: Stack(
          children: [
            Padding(
              padding: logsPaddingOf(context),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: logsContentMaxWidth(context),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _MetaBar(sessions: _sessions.length, total: _total),
                      const SizedBox(height: 10),
                      const _TipText(),
                      const SizedBox(height: 16),
                      Expanded(
                        child: ListView(
                          key: const PageStorageKey<String>('logs-scroll'),
                          padding: EdgeInsets.zero,
                          children: [
                            for (final session in _sessions) ...[
                              _SessionCard(session: session),
                              const SizedBox(height: 16),
                            ],
                            const _EndNote(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // 阔直板日志底部渐隐（harmony.css .logs-wrap.clipped::after）
            if (phone)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 42,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00EEF3F6), AppTokens.pageBg],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Session {
  _Session({
    required this.label,
    this.now = false,
    this.start,
    required this.entries,
  });

  final String label;
  final bool now;
  final String? start;
  final List<_Entry> entries;
}

class _Entry {
  _Entry({
    required this.time,
    required this.type,
    required this.title,
    this.detail,
  });

  final String time;
  final _LogType type;
  final String title;
  final String? detail;
}

enum _LogType { system, page, tap, action }

class _MetaBar extends StatelessWidget {
  const _MetaBar({required this.sessions, required this.total});

  final int sessions;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _Meta(value: '$sessions', label: '会话'),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Meta(value: '$total', label: '条记录'),
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: _Meta(value: '记录中', label: '本次进程', live: true),
        ),
      ],
    );
  }
}

/// 统计小卡（设计稿 .log-meta .m）：银白渐变底 + 描边 + 大号读数。
class _Meta extends StatelessWidget {
  const _Meta({required this.value, required this.label, this.live = false});

  final String value;
  final String label;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFDFEFE), Color(0xFFF2F6F8)],
        ),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.line),
        boxShadow: const [
          BoxShadow(color: Color(0xEBFFFFFF), offset: Offset(0, 1)),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (live) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: AppTokens.accentAmber,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: Color(0x29D3902F), spreadRadius: 3),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                value,
                style: live
                    ? const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight(650),
                        color: AppTokens.brandDeep,
                      )
                    : const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight(720),
                        height: 1.2,
                        color: AppTokens.brandDeep,
                        fontFamily: AppTokens.monoFontFamily,
                        fontFamilyFallback: AppTokens.monoFontFallback,
                      ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              letterSpacing: 0.4,
              color: AppTokens.ink4,
            ),
          ),
        ],
      ),
    );
  }
}

class _TipText extends StatelessWidget {
  const _TipText();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 2),
      child: Text(
        '记录本次启动后的全部操作，按时间倒序排列。最多保留最近 3 次会话，'
        '应用进程结束后自动清空。导出前请确认内容不含敏感路径。',
        style: TextStyle(fontSize: 11.5, color: AppTokens.ink3, height: 1.55),
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session});

  final _Session session;

  @override
  Widget build(BuildContext context) {
    final entries = session.entries;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 3,
              height: 13,
              decoration: BoxDecoration(
                gradient: AppTokens.brandGradient,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              session.label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight(660),
                color: AppTokens.ink1,
              ),
            ),
            if (session.now) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTokens.tintAmber,
                  borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                  border: Border.all(color: const Color(0x4DD3902F)),
                ),
                child: const Text(
                  '当前',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: AppTokens.accentAmber,
                  ),
                ),
              ),
            ],
            if (session.start != null) ...[
              const Spacer(),
              Text(
                '${session.start} · ${entries.length} 条',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppTokens.ink4,
                  fontFamily: AppTokens.monoFontFamily,
                  fontFamilyFallback: AppTokens.monoFontFallback,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 9),
        Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFDFEFE), Color(0xFFF3F7F9)],
            ),
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(color: AppTokens.line),
            boxShadow: AppTokens.shadows,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              if (entries.isNotEmpty)
                const Positioned(
                  left: 85.5,
                  top: 16,
                  bottom: 16,
                  width: 1,
                  child: ColoredBox(color: AppTokens.line),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: Column(
                  children: [
                    for (var i = 0; i < entries.length; i++)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          border: i == 0
                              ? null
                              : const Border(
                                  top: BorderSide(color: AppTokens.line),
                                ),
                        ),
                        child: _LogRow(entry: entries[i]),
                      ),
                    if (entries.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(AppTokens.spaceMd),
                        child: Text(
                          '本次会话暂无日志',
                          style: TextStyle(fontSize: 12, color: AppTokens.ink4),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.entry});

  final _Entry entry;

  Color get _dotColor => switch (entry.type) {
    _LogType.system => AppTokens.ink4,
    _LogType.page => const Color(0xFF3F9FAE),
    _LogType.tap => AppTokens.accentAmber,
    _LogType.action => AppTokens.success,
  };

  Color get _kindColor => switch (entry.type) {
    _LogType.system => AppTokens.ink3,
    _LogType.page => AppTokens.brandCyan,
    _LogType.tap => AppTokens.accentAmber,
    _LogType.action => AppTokens.success,
  };

  Color get _kindBg => switch (entry.type) {
    _LogType.system => const Color(0x1A6D8792),
    _LogType.page => const Color(0x1A2B8794),
    _LogType.tap => const Color(0x1AD3902F),
    _LogType.action => const Color(0x1A2F9E7B),
  };

  Color get _kindBorder => switch (entry.type) {
    _LogType.system => AppTokens.lineStrong,
    _LogType.page => const Color(0x3D2B8794),
    _LogType.tap => const Color(0x47D3902F),
    _LogType.action => const Color(0x472F9E7B),
  };

  String get _typeLabel => switch (entry.type) {
    _LogType.system => '系统',
    _LogType.page => '页面',
    _LogType.tap => '点击',
    _LogType.action => '操作',
  };

  @override
  Widget build(BuildContext context) {
    final wide = appFormOf(context) != AppForm.phone;
    final detail = entry.detail;
    final time = SizedBox(
      width: 58,
      child: Text(
        entry.time,
        textAlign: TextAlign.right,
        style: const TextStyle(
          fontSize: 10.5,
          color: AppTokens.ink3,
          fontFamily: AppTokens.monoFontFamily,
          fontFamilyFallback: AppTokens.monoFontFallback,
        ),
      ),
    );
    final dot = Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: _dotColor,
        shape: BoxShape.circle,
        boxShadow: const [BoxShadow(color: Color(0xFFFDFEFE), spreadRadius: 3)],
      ),
    );
    final line = Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: _kindBg,
            borderRadius: BorderRadius.circular(AppTokens.radiusXs),
            border: Border.all(color: _kindBorder),
          ),
          child: Text(
            _typeLabel,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: _kindColor,
            ),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            entry.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTokens.ink1,
            ),
          ),
        ),
      ],
    );

    // 宽屏：说明文案靠右、整行上下居中（设计稿 .dev-dual/.dev-tri/.dev-pc .log-item）
    if (wide) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            time,
            const SizedBox(width: 8),
            SizedBox(width: 16, child: Center(child: dot)),
            const SizedBox(width: 8),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    Expanded(child: line),
                    if (detail != null) ...[
                      const SizedBox(width: 14),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth * 0.5,
                        ),
                        child: Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppTokens.ink3,
                            height: 1.4,
                            fontFamily: AppTokens.monoFontFamily,
                            fontFamilyFallback: AppTokens.monoFontFallback,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: time),
          const SizedBox(width: 8),
          SizedBox(
            width: 16,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Center(child: dot),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                line,
                if (detail != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppTokens.ink3,
                      height: 1.4,
                      fontFamily: AppTokens.monoFontFamily,
                      fontFamilyFallback: AppTokens.monoFontFallback,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EndNote extends StatelessWidget {
  const _EndNote();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(0, 2, 0, 6),
      child: Center(
        child: Text(
          '— 仅保留最近 3 次会话 —',
          style: TextStyle(
            fontSize: 10,
            letterSpacing: 1,
            color: AppTokens.ink4,
            fontFamily: AppTokens.monoFontFamily,
            fontFamilyFallback: AppTokens.monoFontFallback,
          ),
        ),
      ),
    );
  }
}
