import { picker, fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import common from '@ohos.app.ability.common';
import {
  FlutterEngine,
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult
} from '@ohos/flutter_ohos';

const CHANNEL_NAME = 'imageformatfactory/ohos_save';
const METHOD_SAVE = 'save';

/**
 * 鸿蒙原生保存面板通道：DocumentViewPicker 选位置 + fs 写入 URI。
 * Dart 侧见 lib/services/file/ohos_save_channel.dart。
 */
class OhosSaveHandler implements MethodCallHandler {
  private abilityContext: common.UIAbilityContext;

  constructor(abilityContext: common.UIAbilityContext) {
    this.abilityContext = abilityContext;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method !== METHOD_SAVE) {
      result.notImplemented();
      return;
    }
    const fileName: string | null = call.argument('fileName') as string | null;
    const bytes: Uint8Array | null = call.argument('bytes') as Uint8Array | null;
    if (typeof fileName !== 'string' || fileName.length === 0 || !(bytes instanceof Uint8Array)) {
      result.error('invalid_args', 'fileName/bytes 参数无效', null);
      return;
    }
    this.save(fileName, bytes, result);
  }

  private save(fileName: string, bytes: Uint8Array, result: MethodResult): void {
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [fileName];
    const documentPicker = new picker.DocumentViewPicker(this.abilityContext);
    documentPicker.save(options).then((uris: Array<string>) => {
      // 用户取消时返回空数组
      if (!uris || uris.length === 0) {
        result.success(null);
        return;
      }
      const uri = uris[0];
      let file: fileIo.File | null = null;
      try {
        file = fileIo.openSync(uri, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
        const buffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
        fileIo.writeSync(file.fd, buffer as ArrayBuffer);
        result.success(uri);
      } catch (error) {
        const err = error as BusinessError;
        result.error(this.errorCodeOf(err), `写入所选位置失败（${err.code}）：${err.message}`, null);
      } finally {
        if (file !== null) {
          try {
            fileIo.closeSync(file);
          } catch (error) {
            const err = error as BusinessError;
            console.error(`${CHANNEL_NAME}: close failed code=${err.code} message=${err.message}`);
          }
        }
      }
    }).catch((error: BusinessError) => {
      const message = error.message ?? '';
      if (message.toLowerCase().includes('cancel')) {
        result.success(null);
        return;
      }
      result.error(this.errorCodeOf(error), `保存面板失败（${error.code}）：${message}`, null);
    });
  }

  private errorCodeOf(error: BusinessError): string {
    // 201 / 13900012：权限不足
    return error.code === 201 || error.code === 13900012 ? 'permission_denied' : 'save_failed';
  }
}

export function registerOhosSaveChannel(flutterEngine: FlutterEngine, context: common.UIAbilityContext): void {
  const channel = new MethodChannel(
    flutterEngine.getDartExecutor().getBinaryMessenger(),
    CHANNEL_NAME
  );
  channel.setMethodCallHandler(new OhosSaveHandler(context));
}
