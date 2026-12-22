import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';

import '../../core/image/image_format.dart';
import '../../core/platform/app_platform.dart';
import 'file_io.dart';
import 'ohos_save_channel.dart';

/// 批量导出的一次性目标目录。
///
/// Windows 存文件系统路径；Android 存 SAF 授权后的目录引用（不能直接拼路径）。
class ExportDestination {
  const ExportDestination._({this.directoryPath, this.directoryLocation});

  final String? directoryPath;
  final DirectoryLocation? directoryLocation;

  factory ExportDestination.windows(String path) =>
      ExportDestination._(directoryPath: path);

  factory ExportDestination.android(DirectoryLocation location) =>
      ExportDestination._(directoryLocation: location);
}

/// 导出请求。
class ExportRequest {
  const ExportRequest({
    required this.suggestedName,
    required this.bytes,
    required this.format,
  });

  final String suggestedName;
  final Uint8List bytes;
  final ImageFormat format;
}

/// 导出结果。
class ExportResult {
  const ExportResult({required this.savedPath});

  /// 保存后的本地路径。
  final String? savedPath;
}

/// 生成导出文件名（PRD 九.4）：`{原名}_{标识}.{ext}`。
///
/// JPEG 以质量为标识（`q85`），ICO 无单一宽高故固定 `icon`，
/// 其余格式以尺寸为标识（`2400x1600`）。
String buildExportFileName({
  required String sourceFileName,
  required ImageFormat format,
  required int quality,
  required int width,
  required int height,
  int? sequence,
}) {
  final dot = sourceFileName.lastIndexOf('.');
  final base = dot > 0 ? sourceFileName.substring(0, dot) : sourceFileName;
  final tag = switch (format) {
    ImageFormat.jpeg => 'q$quality',
    ImageFormat.ico => 'icon',
    _ => '${width}x$height',
  };
  // 批量导出加三位序号：既按处理顺序排列，也避免同名源文件互相覆盖。
  final prefix = sequence == null
      ? ''
      : '${sequence.toString().padLeft(3, '0')}_';
  return '$prefix${base}_$tag.${format.extensions.first}';
}

/// 保存位置的展示文案（PRD 九.4）。
///
/// Android 的 SAF 只回 `content://` URI，鸿蒙保存面板只回 `file://docs/...` URI，
/// 拿不到文件系统路径；把这种内部 URI 摆给用户没有意义，统一说「你选择的位置」。
/// 桌面端仍显示真实路径。
String displaySavedPath(String? path, {String fallback = '你选择的位置'}) {
  if (path == null) return fallback;
  if (path.startsWith('content://') || path.startsWith('file://')) {
    return fallback;
  }
  return path;
}

/// 图片导出服务：封装各端保存差异（PRD 六.2）。
class ExportService {
  const ExportService({this.target});

  /// 目标端。测试可注入；运行时取 [AppPlatform.current]。
  ///
  /// 之所以不直接读静态值，是因为组件的平台探测在本机永远是 Windows，
  /// 移动端分支（SAF）否则一行都跑不到。
  final AppTarget? target;

  AppTarget get _resolvedTarget => target ?? AppPlatform.current;

  /// 唤起系统保存面板并写入文件；用户取消时返回 null。
  Future<ExportResult?> save(ExportRequest request) async {
    return saveAs(
      suggestedName: request.suggestedName,
      bytes: request.bytes,
      extensions: request.format.extensions,
      label: request.format.displayName,
      mimeTypes: [request.format.mimeType],
    );
  }

  /// 保存任意文件（如诊断日志），与图片导出共用同一套保存通道。
  ///
  /// 单独开这个入口而不是给 [ExportRequest] 加字段：图片导出需要
  /// [ImageFormat] 决定扩展名与类型分组，文本文件没有对应格式枚举，
  /// 硬塞会让 `ImageFormat` 承担它不该承担的语义。
  Future<ExportResult?> saveAs({
    required String suggestedName,
    required Uint8List bytes,
    required List<String> extensions,
    required String label,
    List<String>? mimeTypes,
  }) async {
    // Android 没有「另存为」对话框：file_selector 的 getSaveLocation 在移动端
    // 会走默认实现直接 UnimplementedError（源码级核对见 ADR-007），
    // 因此改走 SAF 的 ACTION_CREATE_DOCUMENT。
    if (_resolvedTarget == AppTarget.android) {
      return _saveWithSystemDialog(
        suggestedName: suggestedName,
        bytes: bytes,
        mimeTypes: mimeTypes,
      );
    }
    // 鸿蒙走自建原生保存面板通道（DocumentViewPicker.save + fs 写入 URI）。
    if (_resolvedTarget == AppTarget.harmony) {
      final uri = await saveWithOhosPanel(
        fileName: suggestedName,
        bytes: bytes,
      );
      return uri == null ? null : ExportResult(savedPath: uri);
    }
    return _saveWithSaveDialog(
      suggestedName: suggestedName,
      bytes: bytes,
      extensions: extensions,
      label: label,
    );
  }

  /// 批量导出前一次选定输出目录。
  ///
  /// 返回 null 表示用户取消或该端不支持选目录，调用方回落到逐张保存。
  Future<ExportDestination?> pickExportDirectory() async {
    if (_resolvedTarget == AppTarget.android) {
      if (!await FlutterFileDialog.isPickDirectorySupported()) return null;
      final location = await FlutterFileDialog.pickDirectory();
      return location == null ? null : ExportDestination.android(location);
    }
    if (_resolvedTarget != AppTarget.windows) return null;
    final path = await getDirectoryPath(canCreateDirectories: true);
    return path == null ? null : ExportDestination.windows(path);
  }

  /// 写入已选定的目录，不再逐张弹保存面板。
  Future<ExportResult?> saveToDirectory({
    required ExportDestination destination,
    required String suggestedName,
    required Uint8List bytes,
    List<String> mimeTypes = const [],
  }) async {
    final location = destination.directoryLocation;
    if (location != null) {
      final path = await FlutterFileDialog.saveFileToDirectory(
        directory: location,
        data: bytes,
        fileName: suggestedName,
        mimeType: mimeTypes.isEmpty ? null : mimeTypes.first,
      );
      return path == null ? null : ExportResult(savedPath: path);
    }
    final directory = destination.directoryPath;
    if (directory == null) {
      throw ArgumentError.value(destination, 'destination', '导出目录无效');
    }
    final path = '$directory/$suggestedName';
    await writeBytesToFile(path, bytes);
    return ExportResult(savedPath: path);
  }

  /// 桌面端：系统「另存为」对话框 + 自行写盘。
  Future<ExportResult?> _saveWithSaveDialog({
    required String suggestedName,
    required Uint8List bytes,
    required List<String> extensions,
    required String label,
  }) async {
    final group = XTypeGroup(label: label, extensions: extensions);
    final location = await getSaveLocation(
      suggestedName: suggestedName,
      acceptedTypeGroups: [group],
    );
    if (location == null) return null;

    await writeBytesToFile(location.path, bytes);
    return ExportResult(savedPath: location.path);
  }

  /// Android：SAF `ACTION_CREATE_DOCUMENT`，由系统把字节写进用户选定的位置。
  ///
  /// 返回的 `savedPath` 是 `content://` URI 而非文件系统路径——SAF 本来就不
  /// 暴露真实路径，UI 只把它当「已保存到此位置」的展示串（PRD 九.4）。
  /// 用户取消返回 null；设备无任何 DocumentsProvider 时插件抛
  /// `PlatformException(activity_not_found)`，交由上层错误卡片兜底。
  Future<ExportResult?> _saveWithSystemDialog({
    required String suggestedName,
    required Uint8List bytes,
    required List<String>? mimeTypes,
  }) async {
    final path = await FlutterFileDialog.saveFile(
      params: SaveFileDialogParams(
        data: bytes,
        fileName: suggestedName,
        mimeTypesFilter: mimeTypes,
      ),
    );
    if (path == null) return null;
    return ExportResult(savedPath: path);
  }
}
