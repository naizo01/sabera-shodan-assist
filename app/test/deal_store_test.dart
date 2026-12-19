import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sabera_hud/deal_store.dart';
import 'package:sabera_hud/default_deals.dart';
import 'package:sabera_hud/domain.dart';

void main() {
  late Directory temp;
  late File file;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('deal_store_test');
    file = File('${temp.path}/deals.json');
  });

  tearDown(() => temp.deleteSync(recursive: true));

  test('保存したものがなければ、最初の型が入る', () {
    final store = DealStore(file)..load();

    expect(store.deals.map((deal) => deal.id), ['sabera', 'contact']);
  });

  test('足した型と書き換えた項目は、読み直しても残る', () {
    final store = DealStore(file)..load();
    store.deals.first.fields.first.label = '使いみち';
    store.deals.first.signals.first.points = 20;
    store.add(
      DealType(
        id: 'car',
        name: '車の販売',
        terms: ['残価設定'],
        fields: [
          FieldDef(
            id: 'budget',
            label: '予算',
            description: '出せる金額',
            question: '「ご予算は」',
          ),
        ],
        signals: [
          SignalDef(
            id: 'ride',
            label: '試乗したい',
            points: 20,
            maxCount: 1,
            advice: '試乗の空きを伝える',
          ),
        ],
      ),
    );

    final reloaded = DealStore(file)..load();
    expect(reloaded.deals.map((deal) => deal.name), contains('車の販売'));
    expect(reloaded.deals.first.fields.first.label, '使いみち');
    expect(reloaded.deals.first.signals.first.points, 20);
    expect(
      jsonEncode(reloaded.deals.last.toJson()),
      jsonEncode(store.deals.last.toJson()),
    );
  });

  test('消した型は、読み直しても戻らない', () {
    final store = DealStore(file)..load();
    store.remove(store.deals.first);

    expect((DealStore(file)..load()).deals.map((deal) => deal.id), ['contact']);
  });

  test('既定の型は、決めるまでは先頭で、決めたら読み直しても残る', () {
    final store = DealStore(file)..load();
    expect(store.defaultDeal?.id, 'sabera');

    store.setDefault(store.deals.last);

    expect((DealStore(file)..load()).defaultDeal?.id, 'contact');
  });

  test('既定の型を消したら、先頭の型が既定になる', () {
    final store = DealStore(file)..load();
    store.setDefault(store.deals.last);
    store.remove(store.deals.last);

    expect((DealStore(file)..load()).defaultDeal?.id, 'sabera');
  });

  test('型の一覧だけを保存していた前の形も読める', () {
    file.writeAsStringSync(
      jsonEncode([
        DealType(id: 'car', name: '車の販売').toJson(),
        ...defaultDeals().map((deal) => deal.toJson()),
      ]),
    );

    final store = DealStore(file)..load();

    expect(store.deals.map((deal) => deal.id), ['car', 'sabera', 'contact']);
    expect(store.defaultDeal?.id, 'car');
  });

  test('次の一言の候補を持つ前に保存した型には、最初の候補が入る。消したあとは入れ直さない', () {
    file.writeAsStringSync(
      jsonEncode({
        'deals': [
          DealType(id: 'car', name: '車の販売').toJson()..remove('lines'),
          saberaDeal().toJson()
            ..['name'] = '書き換えた名前'
            ..remove('lines'),
        ],
      }),
    );

    final store = DealStore(file)..load();
    expect(store.deals.first.lines, isEmpty);
    expect(store.deals.last.name, '書き換えた名前');
    expect(
      store.deals.last.lines.map((line) => line.id),
      saberaDeal().lines.map((line) => line.id),
    );

    store.deals.last.lines.clear();
    store.save();
    expect((DealStore(file)..load()).deals.last.lines, isEmpty);
  });

  test('最初の型は、JSON にして戻しても同じ', () {
    for (final deal in defaultDeals()) {
      final copy = DealType.fromJson(
        jsonDecode(jsonEncode(deal.toJson())) as Map<String, dynamic>,
      );
      expect(jsonEncode(copy.toJson()), jsonEncode(deal.toJson()));
    }
  });
}
