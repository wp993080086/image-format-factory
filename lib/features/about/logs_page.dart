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
    return Scaffold(
      appBar: AppAppBar(
        title: '诊断日志',
        actions: [
          IconButton(
            tooltip: '导出日志',
            onPressed: _exporting ? null : _export,
            icon: const LineDraw(
              LineIcon.download,
              size: 20,
              color: AppTokens.ink2,
            ),
          ),
        ],
      ),
      body: AppScreen(
        child: ListView(
          children: [
            _MetaBar(sessions: _sessions.length, total: _total),
            const SizedBox(height: AppTokens.spaceLg),
            const _TipText(),
            const SizedBox(height: AppTokens.spaceLg),
            for (final session in _sessions) ...[
              _SessionCard(session: session),
              const SizedBox(height: AppTokens.spaceLg),
            ],
            const _EndNote(),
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
    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: _Meta(value: '$sessions', label: '会话'),
          ),
          Expanded(
            child: _Meta(value: '$total', label: '条记录'),
          ),
          const Expanded(
            child: _Meta(value: '记录中', label: '本次进程', live: true),
          ),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.value, required this.label, this.live = false});

  final String value;
  final String label;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (live) ...[
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: AppTokens.success,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              value,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight(700),
                color: AppTokens.brandCyan,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppTokens.ink3),
        ),
      ],
    );
  }
}

class _TipText extends StatelessWidget {
  const _TipText();

  @override
  Widget build(BuildContext context) {
    return const Text(
      '记录本次启动后的全部操作，按时间倒序排列。最多保留最近 3 次会话，'
      '应用进程结束后自动清空。导出前请确认内容不含敏感路径。',
      style: TextStyle(fontSize: 11.5, color: AppTokens.ink3, height: 1.55),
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
            Container(width: 3, height: 15, color: AppTokens.brandCyan),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                session.label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight(650),
                  color: AppTokens.ink1,
                ),
              ),
            ),
            if (session.now)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTokens.tintCyan,
                  borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                ),
                child: const Text(
                  '当前',
                  style: TextStyle(fontSize: 10, color: AppTokens.brandCyan),
                ),
              ),
            if (session.start != null) ...[
              const SizedBox(width: 8),
              Text(
                '${session.start} · ${entries.length} 条',
                style: const TextStyle(fontSize: 10.5, color: AppTokens.ink4),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: AppTokens.spaceSm),
          child: Column(
            children: [
              for (final entry in entries) _LogRow(entry: entry),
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
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.entry});

  final _Entry entry;

  Color get _dotColor => switch (entry.type) {
    _LogType.system => AppTokens.info,
    _LogType.page => AppTokens.brandCyan,
    _LogType.tap => AppTokens.accentAmber,
    _LogType.action => AppTokens.success,
  };

  String get _typeLabel => switch (entry.type) {
    _LogType.system => '系统',
    _LogType.page => '页面',
    _LogType.tap => '点击',
    _LogType.action => '操作',
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceLg,
        vertical: AppTokens.spaceSm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 58,
            child: Text(
              entry.time,
              style: const TextStyle(
                fontSize: 10,
                color: AppTokens.ink4,
                fontFamily: AppTokens.monoFontFamily,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4, right: 8),
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: _dotColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _typeLabel,
                      style: TextStyle(fontSize: 10, color: _dotColor),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        entry.title,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight(600),
                          color: AppTokens.ink1,
                        ),
                      ),
                    ),
                  ],
                ),
                if (entry.detail != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    entry.detail!,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppTokens.ink4,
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
      padding: EdgeInsets.symmetric(vertical: AppTokens.spaceLg),
      child: Center(
        child: Text(
          '— 仅保留最近 3 次会话 —',
          style: TextStyle(fontSize: 11, color: AppTokens.ink4),
        ),
      ),
    );
  }
}
