// 台本を Mac の合成音声 2 人に読ませて Soniox に流し、文字と話者の分かれ方を見る。
// マイクも相手もいらない事前確認で、人の声での確認の代わりにはならない。
//
// 使い方: dart run tool/eval_stt.dart [台本名]
// キーは環境変数 SONIOX_API_KEY か、アプリと同じ keys.json から読む。

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sabera_hud/scripts.dart';
import 'package:sabera_hud/stt.dart';

const _voices = {seller: 'Kyoko', customer: 'Reed (日本語（日本）)'};

/// 100 ミリ秒ぶんの音（PCM16、16kHz、モノラル）。
const _chunkBytes = 3200;

Future<void> main(List<String> args) async {
  final apiKey = Platform.environment['SONIOX_API_KEY'] ?? _keyFromFile();
  if (apiKey.isEmpty) {
    stderr.writeln('SONIOX_API_KEY を環境変数か keys.json に入れてください。');
    exit(64);
  }
  final name = args.isEmpty ? '1 分版' : args.first;
  // 商談の型ごとに分かれている台本を、名前だけで探す。
  final all = {for (final byDeal in scripts.values) ...byDeal};
  final script = all[name];
  if (script == null) {
    stderr.writeln('台本がありません: $name（${all.keys.join('、')}）');
    exit(64);
  }

  stdout.writeln('== $name を合成音声で読み上げ中');
  final audio = BytesBuilder();
  final temp = await Directory.systemTemp.createTemp('eval_stt');
  for (final line in script) {
    final file = '${temp.path}/line.wav';
    final result = await Process.run('say', [
      '-v',
      _voices[line.speaker]!,
      '--file-format=WAVE',
      '--data-format=LEI16@16000',
      '-o',
      file,
      line.text,
    ]);
    if (result.exitCode != 0) {
      stderr.writeln('say が失敗しました: ${result.stderr}');
      exit(1);
    }
    audio.add(_pcm(await File(file).readAsBytes()));
    audio.add(Uint8List(16000 * 2 * 6 ~/ 10)); // 発言の間を 0.6 秒あける
  }
  audio.add(Uint8List(16000 * 2 * 2)); // 最後の区切りが付くまでの無音
  await temp.delete(recursive: true);
  final pcm = audio.toBytes();
  stdout.writeln(
    '   ${(pcm.length / 32000).toStringAsFixed(1)} 秒ぶん。実時間で流します。\n',
  );

  var utterances = 0;
  var endpoints = 0;
  final speakers = <String>{};
  final failed = Completer<void>();
  final transcriber = SonioxTranscriber(
    apiKey: apiKey,
    onUtterance: (u) {
      utterances++;
      speakers.add(u.speaker);
      stdout.writeln('話者${u.speaker}: ${u.text}');
    },
    onEndpoint: () {
      endpoints++;
      stdout.writeln('   -- 区切り');
    },
    onPartial: (_) {},
    onError: (message) {
      stderr.writeln(message);
      if (!failed.isCompleted) failed.complete();
    },
  );

  Stream<Uint8List> paced() async* {
    for (var i = 0; i < pcm.length && !failed.isCompleted; i += _chunkBytes) {
      yield Uint8List.sublistView(
        pcm,
        i,
        (i + _chunkBytes).clamp(0, pcm.length),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  final done = Completer<void>();
  transcriber.start(
    paced().transform(
      StreamTransformer.fromHandlers(
        handleDone: (sink) {
          sink.close();
          done.complete();
        },
      ),
    ),
  );
  await Future.any([done.future, failed.future]);
  await Future<void>.delayed(const Duration(seconds: 2));
  await transcriber.stop();

  stdout.writeln(
    '\n台本 ${script.length} 行 → 発言 $utterances 件、区切り $endpoints 回、'
    '話者 ${speakers.length} 人（${(speakers.toList()..sort()).join('、')}）',
  );
  exit(failed.isCompleted ? 1 : 0);
}

/// WAVE の中の音の部分だけを取り出す。
Uint8List _pcm(Uint8List wav) {
  final data = ByteData.sublistView(wav);
  var offset = 12; // RIFF のヘッダーのあと
  while (offset + 8 <= wav.length) {
    final id = ascii.decode(wav.sublist(offset, offset + 4));
    final size = data.getUint32(offset + 4, Endian.little);
    if (id == 'data') {
      return wav.sublist(offset + 8, (offset + 8 + size).clamp(0, wav.length));
    }
    offset += 8 + size + (size.isOdd ? 1 : 0);
  }
  throw const FormatException('WAVE に音が入っていません');
}

String _keyFromFile() {
  final file = File('keys.json');
  if (!file.existsSync()) return '';
  final keys = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return keys['SONIOX_API_KEY'] as String? ?? '';
}
