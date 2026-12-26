import 'dart:io' show Platform;

import 'app_platform.dart';

/// 原生端（dart:io 可用）的目标端检测实现。
AppTarget detectNativeTarget() {
  if (Platform.isWindows) return AppTarget.windows;
  // 已真机验证（2026-12-23，HarmonyOS 7.0.0.130 / API 26）：Flutter-OH 上
  // Platform.operatingSystem 返回 'ohos'。
  if (Platform.operatingSystem == 'ohos') return AppTarget.harmony;
  if (Platform.isAndroid) return AppTarget.android;
  return AppTarget.android;
}
