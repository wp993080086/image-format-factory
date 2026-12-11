import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/theme.dart';
import 'core/log/app_logger.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 首帧之前就声明系统栏样式，避免 Flutter 接管窗口时把状态栏恢复成深色。
  SystemChrome.setSystemUIOverlayStyle(AppTheme.systemOverlayStyle);
  // 开启会话日志：生成会话文件、清理过期日志。
  // 不 await——日志是旁路，绝不能让落盘拖慢首帧。
  unawaited(AppLogger.startSession());
  AppLogger.info('应用启动', name: 'system');
  runApp(const ProviderScope(child: ImageFormatFactoryApp()));
}
