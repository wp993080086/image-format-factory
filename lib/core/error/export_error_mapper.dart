import 'package:flutter/services.dart';

import '../../services/file/file_io.dart';
import '../platform/app_platform.dart';
import 'app_error.dart';

/// 把导出阶段的异常归类到 PRD 九.2 的错误码。
///
/// 之前 `export()` 用一个 catch 兜住所有异常，全部报 `E-EXPORT-006`
/// 「导出失败，请尝试降低尺寸或更换格式」——磁盘满、目录只读、文件被占用
/// 的用户会照着这句话去改尺寸，改完还是失败。错误码表定义了五种细分场景
/// 却一个都没被触发过，所以在这里补上归类。
///
/// [target] 可注入，便于在 Windows 机器上跑 POSIX 分支的用例。
AppErrorCode mapExportError(Object error, {AppTarget? target}) {
  final resolved = target ?? AppPlatform.current;

  // 平台通道错误码：Android SAF（flutter_file_dialog）与鸿蒙保存面板
  // （OhosSaveChannel.ets），错误码两端各自保持稳定。
  if (error is PlatformException) {
    return switch (error.code) {
      // SecurityException / 鸿蒙 201、13900012：目标位置权限不足
      'security_exception' ||
      'permission_denied' => AppErrorCode.permissionDenied,
      // ActivityNotFoundException：设备上没有可用的 DocumentsProvider
      'activity_not_found' => AppErrorCode.pathNotWritable,
      // save_file_failed / file_copy_failed / internal_error / save_failed
      _ => AppErrorCode.encodeFailed,
    };
  }

  final fromFileSystem = classifyFileSystemError(error, resolved);
  if (fromFileSystem != null) return fromFileSystem;

  return AppErrorCode.encodeFailed;
}
