import window from '@ohos.window';
import deviceInfo from '@ohos.deviceInfo';
import { FlutterAbility, FlutterEngine } from '@ohos/flutter_ohos';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import { registerOhosSaveChannel } from '../channels/OhosSaveChannel';
import { registerOhosHeifChannel } from '../channels/OhosHeifChannel';

export default class EntryAbility extends FlutterAbility {
  onWindowStageCreate(windowStage: window.WindowStage): void {
    super.onWindowStageCreate(windowStage);
    if (deviceInfo.deviceType === '2in1' || deviceInfo.deviceType === 'tablet') {
      windowStage.getMainWindowSync().setWindowLimits({
        minWidth: 800,
        minHeight: 600,
        pixelUnit: window.PixelUnit.VP,
      }).catch(() => {});
    }
  }

  configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    GeneratedPluginRegistrant.registerWith(flutterEngine)
    registerOhosSaveChannel(flutterEngine, this.context)
    registerOhosHeifChannel(flutterEngine)
  }
}
