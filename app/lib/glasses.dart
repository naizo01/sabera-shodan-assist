import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'hud.dart';

/// 眼鏡のつるのタッチ。
enum GlassesGesture { tap, hold }

/// 眼鏡との受け渡し。Swift 側は ios/Runner/GlassesBridge.swift。
/// 眼鏡がつながっていない間は何も送らないので、眼鏡なしでもアプリは動く。
/// つながったときと切れたときに、聞いている側へ知らせる。アプリに 1 つだけ作る。
class Glasses extends ChangeNotifier {
  Glasses() {
    _connection.receiveBroadcastStream().listen((name) {
      device = name as String?;
      // つながり直した眼鏡に何が出ているかは分からないので、次の show で全部を置き直す。
      _stale = true;
      notifyListeners();
    }, onError: (Object e) => debugPrint('眼鏡の接続: $e'));
    _gestures.receiveBroadcastStream().listen((event) {
      // SDK からは SINGLE_TAP / DOUBLE_TAP / HOLD が届く。2 回タップは使わない。
      final gesture = switch (event) {
        'SINGLE_TAP' => GlassesGesture.tap,
        'HOLD' => GlassesGesture.hold,
        _ => null,
      };
      if (gesture != null) _gestureEvents.add(gesture);
    }, onError: (Object e) => debugPrint('眼鏡のタッチ: $e'));
  }

  static const _channel = MethodChannel('sabera_hud');
  static const _connection = EventChannel('sabera_hud/connection');
  static const _gestures = EventChannel('sabera_hud/gestures');
  static const _mic = EventChannel('sabera_hud/mic');

  /// つながっている眼鏡の名前。つながっていなければ null。
  String? device;

  final _gestureEvents = StreamController<GlassesGesture>.broadcast();
  final _shown = <int, String>{};
  int? _shownBar;
  bool _stale = true;

  /// 眼鏡につなぐ。前につないだ眼鏡があれば自動でつなぎ、なければ OS の選択画面が出る。
  Future<void> connect() => _channel.invokeMethod<void>('connect');

  /// つないだ眼鏡を外す。OS の確認が出る。外したら、次の [connect] で選び直せる。
  Future<void> forget() async {
    final removed = await _channel.invokeMethod<bool>('forget') ?? false;
    if (!removed) return;
    device = null;
    _stale = true;
    notifyListeners();
  }

  /// 眼鏡にいま出ている画面を撮り、アプリの書類フォルダに PNG で残す。置いた場所を返す。
  /// 表示が落ち着かずに撮れなかったら null。つながっていない、届かない、などは
  /// [PlatformException]。眼鏡が点灯していて、表示が止まっているときに撮る。
  Future<String?> capture() => _channel.invokeMethod<String>('screenshot');

  /// 表示が変わるたびに、眼鏡の画面を自動で撮るか。発表の素材を集めるときに使う。
  /// 撮っている間は次の表示を送らないので、その分だけ眼鏡の表示は遅れる。
  bool autoCapture = false;

  /// 自動で撮れた枚数。
  int captured = 0;

  void setAutoCapture(bool on) {
    autoCapture = on;
    notifyListeners();
  }

  /// 眼鏡のタップと長押し。
  Stream<GlassesGesture> get gestures => _gestureEvents.stream;

  /// 眼鏡のマイクの音。PCM16、16kHz、モノラル。聞いている間だけ眼鏡のマイクが開く。
  Stream<Uint8List> get micAudio =>
      _mic.receiveBroadcastStream().cast<Uint8List>();

  /// キャンバスを [texts] と採点のバーに合わせる。変わったところだけ送る。
  /// [barTemperature] が null ならバーは出さない。[texts] が空なら何も出さない。
  /// 呼んだ順に 1 つずつ送るので、最後に呼んだ状態が眼鏡に残る。
  Future<void> show(List<HudText> texts, {int? barTemperature}) =>
      _queue = _queue.then((_) => _send(texts, barTemperature));

  Future<void> _queue = Future.value();

  Future<void> _send(List<HudText> texts, int? barTemperature) async {
    if (device == null) return;
    var changed = false;
    final ids = {for (final text in texts) text.id};
    // つながった直後と、文字の数が減るとき（完了の表示に変わるとき）は、全部消して置き直す。
    if (_stale || _shown.keys.any((id) => !ids.contains(id))) {
      changed = true;
      await _invoke('clearCanvas');
      _shown.clear();
      _shownBar = null;
      _stale = false;
    }
    for (final text in texts) {
      if (_shown[text.id] == text.text) continue;
      _shown[text.id] = text.text;
      changed = true;
      // 1 回に送れる文字は 190 バイトほどなので、1 つずつ送る。
      await _invoke('canvasText', {
        'id': text.id,
        'x': text.x,
        'y': text.y,
        'width': text.width,
        'height': text.height,
        'text': text.text,
      });
    }
    if (barTemperature != null && barTemperature != _shownBar) {
      _shownBar = barTemperature;
      changed = true;
      await _invoke('canvasImage', {
        'id': 0,
        'x': barX,
        'y': barY,
        'width': barWidth,
        'height': barHeight,
        'grayscale': barPixels(barTemperature),
      });
    }
    if (autoCapture && changed) await _captureShown();
  }

  /// いま送った表示を撮る。送った文字が眼鏡に出きるのを、少し待ってから撮る。
  Future<void> _captureShown() async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    try {
      if (await capture() == null) return;
      captured++;
      notifyListeners();
    } on PlatformException catch (e) {
      debugPrint('眼鏡の画面を撮れなかった: ${e.message}');
    }
  }

  Future<void> _invoke(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on PlatformException catch (e) {
      // 送っている途中で眼鏡が切れた。つながり直したときに全部を送り直す。
      debugPrint('眼鏡に送れなかった: $method ${e.message}');
    }
  }
}
