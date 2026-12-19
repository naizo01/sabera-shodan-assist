import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'domain.dart';

/// Soniox のリアルタイム文字起こし。PCM16、16kHz、モノラルの音を流すと、
/// 話者の番号が付いた発言と、発言の区切りが返る。
class SonioxTranscriber {
  SonioxTranscriber({
    required this.apiKey,
    required this.onUtterance,
    required this.onEndpoint,
    required this.onPartial,
    required this.onError,
    this.context = const {},
  });

  final String apiKey;

  /// 商談の内容と、聞き取りにくい言葉。文字起こしに先に教える。
  final Map<String, Object> context;

  /// 確定した発言。話者が変わったときと、区切りが付いたときに出る。
  final void Function(Utterance utterance) onUtterance;

  /// 発言が一区切りついた。LLM を呼ぶきっかけ。
  final void Function() onEndpoint;

  /// いま話している途中の文字。
  final void Function(String text) onPartial;
  final void Function(String message) onError;

  static const _config = {
    'model': 'stt-rt-v6',
    'audio_format': 'pcm_s16le',
    'sample_rate': 16000,
    'num_channels': 1,
    'language_hints': ['ja'],
    'enable_speaker_diarization': true,
    'enable_endpoint_detection': true,
    // 区切りを待つ長さ。短いほど表示は速く変わるが、発言が途中で切れやすい。
    'max_endpoint_delay_ms': 1000,
  };

  WebSocketChannel? _channel;
  StreamSubscription<Uint8List>? _audio;
  final _text = StringBuffer();
  String? _speaker;

  void start(Stream<Uint8List> audio) {
    final channel = IOWebSocketChannel.connect(
      Uri.parse('wss://stt-rt.soniox.com/transcribe-websocket'),
      headers: {'Authorization': 'Bearer $apiKey'},
    );
    _channel = channel;
    channel.sink.add(
      jsonEncode({..._config, if (context.isNotEmpty) 'context': context}),
    );
    channel.stream.listen(
      (message) => handleMessage(message as String),
      onError: (Object error) => onError('文字起こし: $error'),
    );
    setAudio(audio);
  }

  /// マイクを切り替える。接続はそのままで、流す音だけ替える。
  void setAudio(Stream<Uint8List> audio) {
    _audio?.cancel();
    _audio = audio.listen(
      (chunk) => _channel?.sink.add(chunk),
      onError: (Object error) => onError('マイク: $error'),
    );
  }

  Future<void> stop() async {
    await _audio?.cancel();
    _audio = null;
    final channel = _channel;
    _channel = null;
    // 空の文字フレームが、音の終わりの合図。
    channel?.sink.add('');
    await channel?.sink.close();
  }

  /// Soniox から届いた 1 通を読む。
  void handleMessage(String message) {
    final data = jsonDecode(message) as Map<String, dynamic>;
    if (data['error_code'] != null) {
      onError('文字起こし: ${data['error_code']} ${data['error_message']}');
      return;
    }

    // 確定していない文字は毎回届き直すので、ためずにその場で使う。
    final pending = StringBuffer();
    var ended = false;
    for (final token in (data['tokens'] as List? ?? const [])) {
      final text = token['text'] as String;
      if (token['is_final'] != true) {
        pending.write(text);
      } else if (text == '<end>') {
        _closeUtterance();
        ended = true;
      } else {
        final speaker = token['speaker'] as String? ?? '?';
        if (_speaker != null && _speaker != speaker) _closeUtterance();
        _speaker = speaker;
        _text.write(text);
      }
    }
    onPartial('$_text$pending'.trim());
    if (ended) onEndpoint();
  }

  void _closeUtterance() {
    final text = _text.toString().trim();
    if (text.isNotEmpty) onUtterance(Utterance(_speaker ?? '?', text));
    _text.clear();
    _speaker = null;
  }
}
