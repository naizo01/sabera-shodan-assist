import Flutter
import SaberaAppSDK
import XCTest

@testable import Runner

/// 眼鏡なしで確かめられる範囲のブリッジのテスト。SDK のダミーの眼鏡を使う。
final class RunnerTests: XCTestCase {
  private let text: [String: Any] = [
    "id": 4, "x": 16, "y": 258, "width": 544, "height": 88, "text": "「どんな場面で使ってみたいですか」",
  ]
  private let image: [String: Any] = [
    "id": 0, "x": 176, "y": 18, "width": 240, "height": 20,
    "grayscale": FlutterStandardTypedData(bytes: Data(repeating: 255, count: 240 * 20)),
  ]

  private func reply(_ bridge: GlassesBridge, _ method: String, _ arguments: Any? = nil) -> Any? {
    var replies: [Any?] = []
    bridge.handle(FlutterMethodCall(methodName: method, arguments: arguments)) { replies.append($0) }
    XCTAssertEqual(replies.count, 1, method)
    return replies.first ?? nil
  }

  private func connected() -> GlassesBridge {
    let bridge = GlassesBridge()
    bridge.updateConnection(
      GlassClientDummy(deviceName: "SABERA", deviceIdentifier: "test-device", shouldFail: false))
    return bridge
  }

  func testCanvasFailsWhenDisconnected() {
    let bridge = GlassesBridge()
    for (method, arguments) in [("canvasText", text), ("canvasImage", image), ("clearCanvas", [:])] {
      XCTAssertEqual((reply(bridge, method, arguments) as? FlutterError)?.code, "NOT_CONNECTED", method)
    }
  }

  func testCanvasIsSentWhenConnected() {
    let bridge = connected()
    XCTAssertNil(reply(bridge, "canvasText", text))
    XCTAssertNil(reply(bridge, "canvasText", ["id": 4, "x": 16, "y": 258, "width": 544, "height": 88, "text": ""]))
    XCTAssertNil(reply(bridge, "canvasImage", image))
    XCTAssertNil(reply(bridge, "clearCanvas"))
  }

  func testImageNeedsPixels() {
    let error = reply(connected(), "canvasImage", ["id": 0, "width": 240, "height": 20])
    XCTAssertEqual((error as? FlutterError)?.code, "INVALID_ARGS")
  }

  func testUnknownMethodIsNotImplemented() {
    XCTAssertTrue(reply(connected(), "unknown") as AnyObject === FlutterMethodNotImplemented)
  }

  func testConnectionEventsCarryTheDeviceName() {
    let bridge = GlassesBridge()
    var events: [Any?] = []
    _ = bridge.connection.onListen(withArguments: nil) { events.append($0) }
    XCTAssertTrue(events.last! is NSNull)

    bridge.updateConnection(
      GlassClientDummy(deviceName: "SABERA", deviceIdentifier: "test-device", shouldFail: false))
    XCTAssertEqual(events.last as? String, "SABERA")

    // 名前のない眼鏡は識別子で出す
    bridge.updateConnection(
      GlassClientDummy(deviceName: nil, deviceIdentifier: "test-device", shouldFail: false))
    XCTAssertEqual(events.last as? String, "test-device")

    bridge.updateConnection(nil)
    XCTAssertTrue(events.last! is NSNull)
  }

  func testMicOpensAndClosesWithTheListener() {
    let bridge = connected()
    XCTAssertNil(bridge.mic.onListen(withArguments: nil) { _ in })
    XCTAssertTrue(bridge.mic.isListening)
    XCTAssertNil(bridge.mic.onCancel(withArguments: nil))
    XCTAssertFalse(bridge.mic.isListening)
  }

  func testBytesSurviveTheRoundTrip() {
    let data = Data([0, 1, 64, 127, 128, 255])
    XCTAssertEqual(Data(kotlinBytes(data)), data)
  }

  func testFlowValuesAreDeliveredOnMainThread() {
    let delivered = expectation(description: "value delivered")
    let completed = expectation(description: "emit completed")
    let observer = FlowObserver(
      onValue: { value in
        XCTAssertTrue(Thread.isMainThread)
        XCTAssertEqual((value as? GestureType)?.name, "SINGLE_TAP")
        delivered.fulfill()
      },
      onError: { error in XCTFail("\(error)") })
    DispatchQueue.global().async {
      observer.emit(value: GestureType.singleTap) { error in
        XCTAssertNil(error)
        completed.fulfill()
      }
    }
    wait(for: [delivered, completed], timeout: 2)
    observer.cancel()
  }

  func testCancelledObserverDropsQueuedValues() {
    let completed = expectation(description: "emit cancelled")
    let observer = FlowObserver(
      onValue: { _ in XCTFail("やめたあとに値が届いた") },
      onError: { _ in XCTFail("やめたあとにエラーが届いた") })
    observer.emit(value: GestureType.doubleTap) { error in
      XCTAssertNotNil(error)
      completed.fulfill()
    }
    observer.cancel()
    wait(for: [completed], timeout: 2)
  }
}
