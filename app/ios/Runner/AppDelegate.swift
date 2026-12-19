import Flutter
import SaberaAppSDK
import SaberaIOSBridge
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // 眼鏡の画面を撮る（captureScreenshot）には、開発用の動作と、眼鏡のログの購読が要る。
    // ログを購読している間、眼鏡は深いスリープに入らない。
    GlassesSDK.shared.setProd(isProd: false)
    GlassesSDK.shared.setSubscribeDeviceLogOnConnect(enabled: true)
    GlassesSDK.shared.setDevicePersistence(persistence: LastDevice())
    // Bluetooth の接続と、眼鏡のマイクの音を戻す仕組みを SDK に入れる。
    SaberaIOS.initialize(productImage: UIImage(systemName: "eyeglasses")!)
    // アプリが前に戻ったときのつなぎ直しは SDK に任せる。
    NotificationCenter.default.addObserver(
      forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
    ) { _ in
      MainActor.assumeIsolated { SaberaIOS.onAppActivated() }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    GlassesBridge.register(with: engineBridge.pluginRegistry.registrar(forPlugin: "GlassesBridge")!)
  }
}
