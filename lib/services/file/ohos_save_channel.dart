import 'package:flutter/services.dart';

/// 鸿蒙原生保存面板通道，与 `ohos/entry/src/main/ets/channels/OhosSaveChannel.ets` 对应。
const MethodChannel ohosSaveChannel = MethodChannel(
  'imageformatfactory/ohos_save',
);

/// 拉起鸿蒙系统保存面板并写入字节。
///
/// 返回用户所选位置的 URI（形如 `file://docs/...`）；用户取消返回 null。
Future<String?> saveWithOhosPanel({
  required String fileName,
  required Uint8List bytes,
}) {
  return ohosSaveChannel.invokeMethod<String>('save', <String, Object>{
    'fileName': fileName,
    'bytes': bytes,
  });
}
