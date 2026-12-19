import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sabera_hud/stt.dart';

String _message(List<Map<String, Object>> tokens) =>
    jsonEncode({'tokens': tokens});

Map<String, Object> _final(String text, String speaker) => {
  'text': text,
  'is_final': true,
  'speaker': speaker,
};

void main() {
  late List<String> log;
  late SonioxTranscriber stt;

  setUp(() {
    log = [];
    stt = SonioxTranscriber(
      apiKey: 'test-key',
      onUtterance: (u) => log.add('発言 ${u.speaker}: ${u.text}'),
      onEndpoint: () => log.add('区切り'),
      onPartial: (text) => log.add('途中 $text'),
      onError: (message) => log.add('エラー $message'),
    );
  });

  test('確定した文字をためて、区切りで 1 つの発言にする', () {
    stt.handleMessage(
      _message([
        _final('普段は', '2'),
        {'text': 'めがね', 'is_final': false, 'speaker': '2'},
      ]),
    );
    stt.handleMessage(
      _message([
        _final('眼鏡です。', '2'),
        {'text': '<end>', 'is_final': true},
      ]),
    );

    expect(log, ['途中 普段はめがね', '発言 2: 普段は眼鏡です。', '途中 ', '区切り']);
  });

  test('区切りがなくても、話者が変わったら発言を分ける', () {
    stt.handleMessage(
      _message([_final('スマホは iPhone ですか。', '1'), _final('iPhone です。', '2')]),
    );

    expect(log, ['発言 1: スマホは iPhone ですか。', '途中 iPhone です。']);
  });

  test('エラーの返事を伝える', () {
    stt.handleMessage(
      jsonEncode({
        'tokens': <Object>[],
        'error_code': 401,
        'error_message': 'bad key',
      }),
    );

    expect(log, ['エラー 文字起こし: 401 bad key']);
  });
}
