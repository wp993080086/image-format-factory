import { image } from '@kit.ImageKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  FlutterEngine,
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult
} from '@ohos/flutter_ohos';

const CHANNEL_NAME = 'imageformatfactory/heif';
const METHOD_DECODE = 'decode';

/**
 * 鸿蒙 HEIF（苹果 HEIC / 华为 HEIF）解码通道：系统 ImageKit 解码 → PNG 字节。
 * 与 Android 同名同接口，Dart 侧见 lib/services/image/heif_decoder.dart。
 */
class OhosHeifHandler implements MethodCallHandler {
  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method !== METHOD_DECODE) {
      result.notImplemented();
      return;
    }
    const bytes: Uint8Array | null = call.argument('bytes') as Uint8Array | null;
    const maxPixels: number = (call.argument('maxPixels') as number | null) ?? 0;
    if (!(bytes instanceof Uint8Array) || bytes.byteLength === 0) {
      result.error('decode-failed', '缺少图片数据', null);
      return;
    }
    this.decode(bytes, maxPixels, result);
  }

  private async decode(bytes: Uint8Array, maxPixels: number, result: MethodResult): Promise<void> {
    const buffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
    let source: image.ImageSource | null = null;
    let pixelMap: image.PixelMap | null = null;
    let packer: image.ImagePacker | null = null;
    try {
      // ImageSource 从 API 12 起支持 HEIC 解码（系统内置 HEVC 静态图解码）
      source = image.createImageSource(buffer);
      // 先读尺寸判上限：超限时连位图都不分配，避免 OOM
      const info: image.ImageInfo = await source.getImageInfo();
      const width = info.size.width;
      const height = info.size.height;
      if (width <= 0 || height <= 0) {
        result.error('decode-failed', '无法解析图片尺寸', null);
        return;
      }
      const pixels = width * height;
      if (maxPixels > 0 && pixels > maxPixels) {
        result.error('pixel-limit', `${pixels}`, null);
        return;
      }
      pixelMap = await source.createPixelMap();
      packer = image.createImagePacker();
      const options: image.PackingOption = { format: 'image/png', quality: 100 };
      const png: ArrayBuffer = await packer.packToData(pixelMap, options);
      result.success(new Uint8Array(png));
    } catch (error) {
      const err = error as BusinessError;
      result.error('decode-failed', `解码失败（${err.code}）：${err.message}`, null);
    } finally {
      await this.releaseAll(source, pixelMap, packer);
    }
  }

  private async releaseAll(
    source: image.ImageSource | null,
    pixelMap: image.PixelMap | null,
    packer: image.ImagePacker | null
  ): Promise<void> {
    try {
      if (packer !== null) {
        await packer.release();
      }
      if (pixelMap !== null) {
        await pixelMap.release();
      }
      if (source !== null) {
        await source.release();
      }
    } catch (error) {
      const err = error as BusinessError;
      console.error(`${CHANNEL_NAME}: release failed code=${err.code} message=${err.message}`);
    }
  }
}

export function registerOhosHeifChannel(flutterEngine: FlutterEngine): void {
  const channel = new MethodChannel(
    flutterEngine.getDartExecutor().getBinaryMessenger(),
    CHANNEL_NAME
  );
  channel.setMethodCallHandler(new OhosHeifHandler());
}
