import Flutter
import SaberaAppSDK
import UIKit

// 公式サンプル sabera-sdk-samples/samples/flutter（Apache License 2.0）の
// GlassesSdkPlugin.swift、SdkFlowObserver.swift、NSUserDefaultsDevicePersistence.swift を元に、
// このアプリが使うもの（接続、キャンバス、眼鏡のマイク、タップ）だけにした。

final class FlutterPlatformContext: PlatformContext {}

/// Dart の lib/glasses.dart と対になる。
final class GlassesBridge: NSObject, FlutterPlugin {
  private let manager = GlassManager.companion.shared
  private var client: GlassClient?
  private var commands: CommandManager?
  private var connectionObserver: FlowObserver?
  private var gestureObserver: FlowObserver?
  private var micObserver: FlowObserver?

  let connection = EventStream()
  let gestures = EventStream()
  let mic = EventStream()

  static func register(with registrar: FlutterPluginRegistrar) {
    let bridge = GlassesBridge()
    let messenger = registrar.messenger()
    registrar.addMethodCallDelegate(
      bridge, channel: FlutterMethodChannel(name: "sabera_hud", binaryMessenger: messenger))
    FlutterEventChannel(name: "sabera_hud/connection", binaryMessenger: messenger)
      .setStreamHandler(bridge.connection)
    FlutterEventChannel(name: "sabera_hud/gestures", binaryMessenger: messenger)
      .setStreamHandler(bridge.gestures)
    FlutterEventChannel(name: "sabera_hud/mic", binaryMessenger: messenger)
      .setStreamHandler(bridge.mic)
    bridge.watchConnection()
  }

  override init() {
    super.init()
    connection.onListen = { [weak self] in
      guard let self else { return }
      self.connection.send(self.connectionEvent)
    }
    gestures.onListen = { [weak self] in self?.watchGestures() }
    gestures.onCancel = { [weak self] in
      self?.gestureObserver?.cancel()
      self?.gestureObserver = nil
    }
    // 眼鏡のマイクは、Dart が sabera_hud/mic を聞いている間だけ開く。
    mic.onListen = { [weak self] in self?.openMic() }
    mic.onCancel = { [weak self] in self?.closeMic() }
  }

  private func watchConnection() {
    let observer = FlowObserver(
      onValue: { [weak self] value in self?.updateConnection(value as? GlassClient) },
      onError: { [weak self] error in
        self?.connection.send(
          FlutterError(code: "CONNECTION_ERROR", message: error.localizedDescription, details: nil))
      })
    connectionObserver = observer
    observer.collect(manager.connectedDevice)
  }

  /// つながった、切れた、つながり直した。タップとマイクは新しい接続で受け直す。
  func updateConnection(_ client: GlassClient?) {
    self.client = client
    commands = client?.createCommandManager()
    watchGestures()
    openMic()
    connection.send(connectionEvent)
  }

  /// つながっている眼鏡の名前。つながっていなければ null。
  private var connectionEvent: Any {
    guard let client else { return NSNull() }
    return client.deviceName ?? client.deviceIdentifier
  }

  private func watchGestures() {
    gestureObserver?.cancel()
    gestureObserver = nil
    guard gestures.isListening, let commands else { return }
    let observer = FlowObserver(
      onValue: { [weak self] value in
        guard let gesture = value as? GestureType else { return }
        // SINGLE_TAP / DOUBLE_TAP / HOLD
        self?.gestures.send(gesture.name)
      },
      onError: { [weak self] error in
        self?.gestures.send(
          FlutterError(code: "GESTURE_ERROR", message: error.localizedDescription, details: nil))
      })
    gestureObserver = observer
    observer.collect(commands.gestureEvents)
  }

  private func openMic() {
    micObserver?.cancel()
    micObserver = nil
    guard mic.isListening, let commands else { return }
    let observer = FlowObserver(
      onValue: { [weak self] value in
        guard let pcm = value as? KotlinByteArray else { return }
        // PCM16 リトルエンディアン、16kHz、モノラル。1 回に 640 バイト（20 ms）。
        self?.mic.send(FlutterStandardTypedData(bytes: Data(pcm)))
      },
      onError: { [weak self] error in
        self?.mic.send(
          FlutterError(code: "MIC_ERROR", message: error.localizedDescription, details: nil))
      })
    micObserver = observer
    observer.collect(commands.micAudio)
    commands.startMicStreaming()
  }

  private func closeMic() {
    micObserver?.cancel()
    micObserver = nil
    commands?.stopMicStreaming()
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    func int(_ key: String) -> Int32 { Int32(arguments[key] as? Int ?? 0) }

    if call.method == "connect" {
      // 前につないだ眼鏡があれば自動でつなぐ。なければ OS の選択画面が出る。
      // 戻った時点ではまだつながっていない。つながったことは sabera_hud/connection で知らせる。
      manager.showAutomaticSelectionDialog(context: FlutterPlatformContext()) { _, error in
        DispatchQueue.main.async {
          if let error {
            result(
              FlutterError(code: "SCAN_ERROR", message: error.localizedDescription, details: nil))
          } else {
            result(nil)
          }
        }
      }
      return
    }

    if call.method == "forget" {
      // 違う眼鏡につないだときのために、OS の登録を消すシートを出す。
      // 消えたら true。次の connect は自動でつながず、選択画面が出る。
      manager.showDisconnectSheetIOS { removed, error in
        DispatchQueue.main.async {
          if let error {
            result(
              FlutterError(code: "FORGET_ERROR", message: error.localizedDescription, details: nil))
            return
          }
          let done = removed?.boolValue ?? false
          if done { LastDevice().lastDeviceId = nil }
          result(done)
        }
      }
      return
    }

    if call.method == "screenshot" {
      // 眼鏡にいま出ている画面を撮る。開発用のファームウェアの眼鏡でだけ撮れる。
      // 表示が落ち着かなければ nil、8 秒で届かなければエラーになる。
      guard let client else {
        result(FlutterError(code: "NOT_CONNECTED", message: "眼鏡がつながっていません", details: nil))
        return
      }
      Task { @MainActor in
        do {
          guard let pixels = try await GlassScreenshotKt.captureScreenshot(client) else {
            result(nil)
            return
          }
          result(try saveScreenshot(pixels))
        } catch {
          result(
            FlutterError(
              code: "SCREENSHOT_ERROR", message: error.localizedDescription, details: nil))
        }
      }
      return
    }

    guard let commands else {
      result(FlutterError(code: "NOT_CONNECTED", message: "眼鏡がつながっていません", details: nil))
      return
    }
    switch call.method {
    case "canvasText":
      // 1 つずつ送る。文字が空ならその id が消える。キャンバスが閉じていれば開く。
      commands.sendCanvasElements(elements: [
        CommandManagerCanvasElement(
          id: int("id"), x: int("x"), y: int("y"), width: int("width"), height: int("height"),
          text: arguments["text"] as? String ?? "")
      ])
    case "canvasImage":
      guard let pixels = arguments["grayscale"] as? FlutterStandardTypedData else {
        result(FlutterError(code: "INVALID_ARGS", message: "grayscale is required", details: nil))
        return
      }
      // 1 画素 1 バイト。8 段階への丸めと圧縮は SDK がする。
      commands.sendCanvasImage(
        id: int("id"), x: int("x"), y: int("y"), width: int("width"), height: int("height"),
        grayscale: kotlinBytes(pixels.data))
    case "clearCanvas":
      commands.clearCanvas()
    default:
      result(FlutterMethodNotImplemented)
      return
    }
    result(nil)
  }
}

/// 眼鏡の画面（640 × 480、1 画素 1 バイトの緑の明るさ）を、黒地に緑の PNG にして、
/// アプリの書類フォルダに置く。置いた場所を返す。
func saveScreenshot(_ pixels: KotlinByteArray) throws -> String {
  let width = 640
  let height = 480
  guard pixels.size == Int32(width * height) else {
    throw NSError(
      domain: "sabera_hud", code: 1,
      userInfo: [NSLocalizedDescriptionKey: "画面の大きさが違います（\(pixels.size) バイト）"])
  }
  var rgba = [UInt8](repeating: 255, count: width * height * 4)
  for index in 0..<(width * height) {
    rgba[index * 4] = 0
    rgba[index * 4 + 1] = UInt8(bitPattern: pixels.get(index: Int32(index)))
    rgba[index * 4 + 2] = 0
  }
  guard
    let provider = CGDataProvider(data: Data(rgba) as CFData),
    let image = CGImage(
      width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
    let png = UIImage(cgImage: image).pngData()
  else {
    throw NSError(
      domain: "sabera_hud", code: 2,
      userInfo: [NSLocalizedDescriptionKey: "画像にできませんでした"])
  }
  let time = DateFormatter()
  time.dateFormat = "HHmmss"
  let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("glasses-\(time.string(from: Date())).png")
  try png.write(to: url)
  return url.path
}

final class EventStream: NSObject, FlutterStreamHandler {
  var onListen: (() -> Void)?
  var onCancel: (() -> Void)?
  private var sink: FlutterEventSink?
  var isListening: Bool { sink != nil }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    sink = events
    onListen?()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    onCancel?()
    return nil
  }

  func send(_ value: Any) {
    sink?(value)
  }
}

/// SDK の Flow を受け取る。値はメインスレッドで渡す。
final class FlowObserver: NSObject, Kotlinx_coroutines_coreFlowCollector {
  private var onValue: ((Any?) -> Void)?
  private var onError: ((Error) -> Void)?

  init(onValue: @escaping (Any?) -> Void, onError: @escaping (Error) -> Void) {
    self.onValue = onValue
    self.onError = onError
  }

  func collect(_ flow: Kotlinx_coroutines_coreFlow) {
    flow.collect(collector: self) { [weak self] error in
      guard let error else { return }
      DispatchQueue.main.async { self?.onError?(error) }
    }
  }

  func cancel() {
    // 公開 SDK には購読をすぐやめる API がないため、次の emit で終わらせる。
    onValue = nil
    onError = nil
  }

  func emit(value: Any?, completionHandler: @escaping (Error?) -> Void) {
    DispatchQueue.main.async { [self] in
      guard let onValue else {
        completionHandler(KotlinCancellationException().asError())
        return
      }
      onValue(value)
      completionHandler(nil)
    }
  }
}

/// 前につないだ眼鏡を覚えておく。次の起動で SDK が自動でつなぎ直す。
final class LastDevice: SdkDevicePersistence {
  private let key = "sabera_hud.last_device_id"

  var lastDeviceId: String? {
    get { UserDefaults.standard.string(forKey: key) }
    set {
      if let newValue {
        UserDefaults.standard.set(newValue, forKey: key)
      } else {
        UserDefaults.standard.removeObject(forKey: key)
      }
    }
  }
}

extension Data {
  init(_ bytes: KotlinByteArray) {
    self.init(count: Int(bytes.size))
    for index in 0..<bytes.size {
      self[Int(index)] = UInt8(bitPattern: bytes.get(index: index))
    }
  }
}

func kotlinBytes(_ data: Data) -> KotlinByteArray {
  let bytes = KotlinByteArray(size: Int32(data.count))
  for (index, byte) in data.enumerated() {
    bytes.set(index: Int32(index), value: Int8(bitPattern: byte))
  }
  return bytes
}
