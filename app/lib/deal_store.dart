import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'default_deals.dart';
import 'domain.dart';

/// 商談の型の一覧。端末の中の JSON 1 つに保存する。
class DealStore extends ChangeNotifier {
  /// [file] が null なら保存しない。
  DealStore(this._file);

  /// アプリの書類フォルダに保存する。
  ///
  /// iOS の Dart では環境変数が読めない（Platform.environment が空で返る）。
  /// 一時フォルダはアプリの入れ物の tmp なので、その隣の Documents を使う。
  factory DealStore.onDevice() {
    final container = Directory.systemTemp.absolute.parent;
    return DealStore(File('${container.path}/Documents/deals.json'));
  }

  final File? _file;
  var deals = <DealType>[];
  String? _defaultId;

  /// 既定の型。型を選ばずに眼鏡をタップすると、この型で始まる。
  /// 決めていないか、決めた型を消したあとは、先頭の型。
  DealType? get defaultDeal =>
      deals.where((deal) => deal.id == _defaultId).firstOrNull ??
      deals.firstOrNull;

  void setDefault(DealType deal) {
    _defaultId = deal.id;
    save();
  }

  /// 保存してある型を読む。なければ最初の型を入れる。
  void load() {
    final file = _file;
    try {
      if (file != null && file.existsSync()) {
        final json = jsonDecode(file.readAsStringSync());
        // 既定の型を持つ前は、型の一覧だけを保存していた。
        final saved = json is List ? {'deals': json} : json as Map;
        _defaultId = saved['defaultId'] as String?;
        deals = [
          for (final deal in saved['deals'] as List)
            _read(deal as Map<String, dynamic>),
        ];
        return;
      }
    } catch (e) {
      debugPrint('商談の型を読めなかった: $e');
    }
    deals = defaultDeals();
  }

  /// 保存してある型を 1 つ読む。次の一言の候補を持つ前に保存した型で、
  /// 最初から入っている型なら、最初の候補を足す。
  DealType _read(Map<String, dynamic> json) {
    final deal = DealType.fromJson(json);
    if (!json.containsKey('lines')) {
      final first = defaultDeals().where((d) => d.id == deal.id).firstOrNull;
      if (first != null) deal.lines = first.lines;
    }
    return deal;
  }

  /// 型を書き換えたあとに呼ぶ。
  void save() {
    notifyListeners();
    final file = _file;
    if (file == null) return;
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        jsonEncode({
          'defaultId': _defaultId,
          'deals': [for (final deal in deals) deal.toJson()],
        }),
      );
    } catch (e) {
      debugPrint('商談の型を保存できなかった: $e');
    }
  }

  void add(DealType deal) {
    deals.add(deal);
    save();
  }

  void remove(DealType deal) {
    deals.remove(deal);
    save();
  }
}
