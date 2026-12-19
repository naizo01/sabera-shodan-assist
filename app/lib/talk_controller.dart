import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

import 'domain.dart';
import 'glasses.dart';
import 'hud.dart';
import 'jev.dart';
import 'llm.dart';
import 'scripts.dart';
import 'session.dart';
import 'stt.dart';

enum MicSource { phone, glasses }

/// マイク、文字起こし、Jev、表示をつなぐ。
/// 音 → 文字起こし → Jev の判定 → 点を足す → 眼鏡とスマホに出す、の順に流れる。
/// 文章を書く LLM は、商談の終わりのまとめで 1 回だけ呼ぶ。
class TalkController extends ChangeNotifier {
  TalkController({
    required this.deal,
    required this.glasses,
    required this.sonioxKey,
    required String anthropicKey,
    // キーは起動時に渡す: flutter run --dart-define-from-file=keys.json
    String jevKey = const String.fromEnvironment('JEV_API_KEY'),
  }) : _judge = JevJudge(apiKey: jevKey),
       _summarizer = LlmSummarizer(apiKey: anthropicKey),
       session = Session(deal) {
    // つながった眼鏡には、いまの表示をすぐ出す。
    glasses.addListener(_render);
    _render();
  }

  final DealType deal;
  final Glasses glasses;
  final String sonioxKey;
  final JevJudge _judge;
  final LlmSummarizer _summarizer;
  final _recorder = AudioRecorder();

  Session session;
  final utterances = <Utterance>[];

  /// 発言 → 客の発言か。Jev の判定が済んだ発言だけ入る。
  final roles = Map<Utterance, bool>.identity();

  /// いま話している途中の文字。
  String partial = '';

  /// 話している途中の文字から Jev が見た、次の一言の候補。発言が確定したら消える。
  /// スマホにだけ出す。眼鏡は、確定した発言の判定でだけ変える。
  List<NextOption>? preview;

  /// 項目が聞けた直後に 2 秒だけ出す知らせ。
  String? flash;
  String? error;
  bool running = false;

  /// マイクではなく、見本の台本を流している。
  bool demo = false;
  MicSource micSource = MicSource.phone;

  /// マイクの音の大きさ。0 から 1。画面の音量計に使う。
  final micLevel = ValueNotifier<double>(0);

  /// 聞いているのに、マイクからまったく音が届いていない。
  bool micSilent = false;

  /// 商談の終わりのまとめを、LLM が書いている。結果の画面は、これが変わったときだけ描き直す。
  final summarizing = ValueNotifier<bool>(false);

  /// スマホに出す、次の一言の候補。確からしい順。
  List<NextOption> get nextOptions {
    final preview = this.preview;
    return preview == null
        ? session.nextOptions
        : openOptions(preview, session.answers.keys);
  }

  SonioxTranscriber? _stt;
  Timer? _flashTimer;
  Timer? _silenceTimer;
  var _lastSound = DateTime.now();
  var _disposed = false;

  /// Jev に判定させ終えた発言の数。
  int _judged = 0;

  /// 判定の途中の商談。呼び出しは 1 つずつ順に行う。
  Session? _judging;

  /// 判定が済んだ会話。「客: …」「売り手: …」の形。Jev とまとめ役に渡す。
  final _history = <String>[];

  /// 文字起こしの話者の番号ごとに、客と判定された回数から売り手と判定された回数を引いた数。
  final _votes = <String, int>{};

  /// 途中の文字での見込みを、聞いている最中か。最後に聞いた文字と時刻。
  var _previewing = false;
  var _previewed = '';
  var _previewAt = DateTime(0);

  /// 途中の文字で Jev に聞く間隔と、聞き始める長さ。
  static const _previewEvery = Duration(milliseconds: 500);
  static const _previewFrom = 6;

  /// マイクと文字起こしを始める。
  Future<void> start() async {
    await _stopAudio();
    _reset();
    running = true;
    _render();
    try {
      final stt = SonioxTranscriber(
        apiKey: sonioxKey,
        context: {
          'general': [
            {'key': 'domain', 'value': '${deal.name}。${deal.description}'},
          ],
          if (deal.terms.isNotEmpty) 'terms': deal.terms,
        },
        // 話者が変わったときも、区切りを待たずに判定する。
        onUtterance: (utterance) {
          _onUtterance(utterance);
          _requestJudge();
        },
        onEndpoint: _requestJudge,
        onPartial: _onPartial,
        onError: _onError,
      );
      stt.start(await _openMic());
      _stt = stt;
      _watchSilence();
    } catch (e) {
      _onError('$e');
    }
  }

  /// マイクと文字起こしを使わずに、台本を 1 行ずつ流す。Jev は本物を呼ぶ。
  Future<void> playScript(List<ScriptLine> script) async {
    await _stopAudio();
    _reset();
    running = true;
    demo = true;
    _render();
    final current = session;
    bool stopped() => !identical(current, session) || current.completed;
    for (final line in script) {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      // 聞き取っているように、少しずつ文字を出す。
      for (var shown = 2; shown < line.text.length; shown += 2) {
        if (stopped()) return;
        _onPartial(line.text.substring(0, shown));
        await Future<void>.delayed(const Duration(milliseconds: 110));
      }
      if (stopped()) return;
      _onUtterance(Utterance(line.speaker, line.text));
      // 1 行ごとに判定が済んでから、次の行へ進む。
      await _requestJudge();
    }
  }

  Future<void> connectGlasses() async {
    try {
      await glasses.connect();
    } on PlatformException catch (e) {
      _onError('眼鏡につなげません: ${e.message}');
    }
  }

  Future<void> setMic(MicSource source) async {
    if (source == micSource) return;
    final stt = _stt;
    if (stt != null) await _closeMic();
    micSource = source;
    notifyListeners();
    if (stt != null) {
      try {
        stt.setAudio(await _openMic());
      } catch (e) {
        _onError('$e');
      }
    }
  }

  /// 項目を手で消す。
  void dismiss(FieldDef field) {
    session.dismiss(field);
    _render();
  }

  /// 残りの先頭の項目を手で消す。聞いている間の、眼鏡のタップ。
  void dismissFirst() {
    session.dismissFirst();
    _render();
  }

  /// 商談を終える。文字起こしと判定を止めて、まとめを書かせる。
  Future<void> complete() async {
    final current = session;
    current.completed = true;
    running = false;
    _flashTimer?.cancel();
    flash = null;
    preview = null;
    partial = '';
    _render();
    // まとめは待たない。届いたら、結果の画面に出る。
    unawaited(_summarize(current));
    await _stopAudio();
  }

  @override
  void dispose() {
    _disposed = true;
    _flashTimer?.cancel();
    glasses.removeListener(_render);
    // 商談の画面を離れたら、眼鏡の表示も消す。
    glasses.show(const []);
    _stopAudio();
    _judge.close();
    _summarizer.close();
    _recorder.dispose();
    micLevel.dispose();
    summarizing.dispose();
    super.dispose();
  }

  void _reset() {
    session = Session(deal);
    utterances.clear();
    roles.clear();
    _history.clear();
    _votes.clear();
    partial = '';
    preview = null;
    flash = null;
    error = null;
    demo = false;
    _judged = 0;
    _previewed = '';
    _flashTimer?.cancel();
  }

  Future<Stream<Uint8List>> _openMic() async {
    if (micSource == MicSource.glasses) {
      if (glasses.device == null) throw StateError('眼鏡がつながっていません');
      return _metered(glasses.micAudio);
    }
    if (!await _recorder.hasPermission()) {
      throw StateError('マイクの許可がありません');
    }
    final audio = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      ),
    );
    return _metered(audio);
  }

  /// 流れる音の大きさを測りながら、そのまま通す。
  Stream<Uint8List> _metered(Stream<Uint8List> audio) => audio.map((chunk) {
    final samples = ByteData.sublistView(chunk);
    var peak = 0;
    // 細かさは要らないので、8 個おきに見る。
    for (var i = 0; i + 1 < samples.lengthInBytes; i += 16) {
      peak = max(peak, samples.getInt16(i, Endian.little).abs());
    }
    if (peak > 0) _lastSound = DateTime.now();
    micLevel.value = peak / 32768;
    return chunk;
  });

  /// 音がまったく届かない状態が続いたら、画面で知らせる。
  void _watchSilence() {
    _lastSound = DateTime.now();
    _silenceTimer?.cancel();
    _silenceTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final silent =
          DateTime.now().difference(_lastSound) > const Duration(seconds: 3);
      if (silent == micSilent) return;
      micSilent = silent;
      notifyListeners();
    });
  }

  /// 眼鏡のマイクは、文字起こしが聞くのをやめると閉じる。
  Future<void> _closeMic() async {
    if (micSource == MicSource.phone) await _recorder.stop();
  }

  Future<void> _stopAudio() async {
    _silenceTimer?.cancel();
    micSilent = false;
    final stt = _stt;
    _stt = null;
    if (stt == null) return;
    await stt.stop();
    await _closeMic();
    micLevel.value = 0;
  }

  void _onUtterance(Utterance utterance) {
    utterances.add(utterance);
    partial = '';
    notifyListeners();
  }

  void _onPartial(String text) {
    partial = text;
    notifyListeners();
    _requestPreview();
  }

  void _onError(String message) {
    error = message;
    notifyListeners();
  }

  /// まだ判定していない発言を、1 つずつ Jev に渡す。呼び出し中に届いた発言は、続けて渡す。
  Future<void> _requestJudge() async {
    final current = session;
    if (identical(_judging, current)) return;
    _judging = current;
    while (_judged < utterances.length && _isLive(current)) {
      final utterance = utterances[_judged];
      final vote = _votes[utterance.speaker] ?? 0;
      try {
        final verdict = await _judge
            .judge(
              deal: deal,
              history: _history,
              utterance: utterance.text,
              openFields: current.remaining,
              likelyCustomer: vote == 0 ? null : vote > 0,
            )
            .timeout(const Duration(seconds: 3));
        if (!_isLive(current)) break;
        if (verdict.sure) {
          _votes[utterance.speaker] = vote + (verdict.fromCustomer ? 1 : -1);
        }
        roles[utterance] = verdict.fromCustomer;
        _history.add(
          '${verdict.fromCustomer ? '客' : '売り手'}: ${utterance.text}',
        );
        final filled = current.apply(verdict, utterance.text);
        if (filled.isNotEmpty) {
          _flash('${filled.map((field) => field.label).join('・')} を聞けた');
        }
        error = null;
      } catch (e) {
        if (!_isLive(current)) break;
        // Jev が返らないときは、この発言を数えずに進む。次の一言は、いまのまま残る。
        error = '$e';
        current.started = true;
        _history.add(utterance.text);
      }
      preview = null;
      _judged++;
      _render();
    }
    if (identical(_judging, current)) _judging = null;
  }

  /// 話している途中の文字でも Jev に聞いて、次の一言の候補を先に動かす。
  /// 採点と項目は、発言が確定してから動かす。
  Future<void> _requestPreview() async {
    final current = session;
    final text = partial;
    if (_previewing || _judging != null || !_isLive(current)) return;
    if (text.length < _previewFrom || text == _previewed) return;
    if (DateTime.now().difference(_previewAt) < _previewEvery) return;
    _previewing = true;
    _previewed = text;
    _previewAt = DateTime.now();
    final count = utterances.length;
    try {
      final verdict = await _judge
          .judge(
            deal: deal,
            history: _history,
            utterance: text,
            openFields: current.remaining,
          )
          .timeout(const Duration(seconds: 2));
      // 待っている間に発言が確定していたら、確定した判定のほうを使う。
      if (_isLive(current) &&
          utterances.length == count &&
          verdict.fromCustomer &&
          verdict.next.isNotEmpty) {
        preview = verdict.next;
        notifyListeners();
      }
    } catch (_) {
      // 見込みは、届かなくても構わない。確定した発言で、もう一度聞く。
    } finally {
      _previewing = false;
    }
  }

  /// 商談の終わりに、客の名前、聞けた項目の短い値、要約を LLM に書かせる。
  Future<void> _summarize(Session target) async {
    if (_history.isEmpty) return;
    summarizing.value = true;
    try {
      final summary = await _summarizer
          .summarize(conversation: List.of(_history), session: target)
          .timeout(const Duration(seconds: 20));
      target.applySummary(summary);
    } catch (e) {
      if (identical(target, session)) error = '$e';
    }
    if (_disposed) return;
    summarizing.value = false;
    // 名前が分かったら、眼鏡の完了の表示にも出す。
    if (identical(target, session)) _render();
  }

  bool _isLive(Session target) =>
      !_disposed && identical(target, session) && !target.completed;

  void _flash(String text) {
    flash = text;
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(seconds: 2), () {
      flash = null;
      notifyListeners();
    });
  }

  void _render() {
    notifyListeners();
    glasses.show(
      buildHud(session),
      barTemperature: session.completed ? null : session.temperature,
    );
  }
}
