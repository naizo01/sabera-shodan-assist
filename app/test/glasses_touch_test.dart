import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sabera_hud/deal_store.dart';
import 'package:sabera_hud/glasses.dart';
import 'package:sabera_hud/home_screen.dart';
import 'package:sabera_hud/result_screen.dart';
import 'package:sabera_hud/talk_screen.dart';

/// 型の一覧を開く。眼鏡とマイクは、端末の側の代わりを置く。
/// マイクは許可がないことにして、音は流さない。
/// 返したものに SINGLE_TAP や HOLD を流すと、眼鏡のタッチになる。
Future<MockStreamHandlerEventSink> openHome(
  WidgetTester tester,
  DealStore store,
) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final messenger = tester.binding.defaultBinaryMessenger;
  late MockStreamHandlerEventSink touch;
  messenger.setMockStreamHandler(
    const EventChannel('sabera_hud/connection'),
    MockStreamHandler.inline(onListen: (_, _) {}),
  );
  messenger.setMockStreamHandler(
    const EventChannel('sabera_hud/gestures'),
    MockStreamHandler.inline(
      onListen: (_, events) {
        touch = events;
      },
    ),
  );
  messenger.setMockMethodCallHandler(
    const MethodChannel('com.llfbandit.record/messages'),
    (call) async => call.method == 'hasPermission' ? false : null,
  );

  await tester.pumpWidget(
    MaterialApp(
      home: HomeScreen(
        store: store,
        glasses: Glasses(),
        sonioxKey: '',
        anthropicKey: '',
      ),
    ),
  );
  return touch;
}

/// 聞いている間は動きが止まらないので、画面が開ききるまでだけ待つ。
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  // 閉じる画面は、動きが終わるまでもう少しかかる。
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('型を選ばずに眼鏡をタップすると、既定の型で聞き取りが始まる', (tester) async {
    final store = DealStore(null)..load();
    store.setDefault(store.deals.last);
    final touch = await openHome(tester, store);

    touch.success('SINGLE_TAP');
    await settle(tester);

    final talk = tester.widget<TalkScreen>(find.byType(TalkScreen));
    expect(talk.deal.id, 'contact');
    // 聞いている間は、ボタンが「完了」になる。
    expect(find.text('完了'), findsOneWidget);
    expect(find.text('開始'), findsNothing);
  });

  testWidgets('完了のあとに長押しすると、同じ型でもう一度聞き取りが始まる', (tester) async {
    final touch = await openHome(tester, DealStore(null)..load());
    touch.success('SINGLE_TAP');
    await settle(tester);

    touch.success('HOLD');
    await settle(tester);
    expect(find.byType(ResultScreen), findsOneWidget);

    // 続けて届いた長押しでは、始め直さない。
    touch.success('HOLD');
    await settle(tester);
    expect(find.byType(ResultScreen), findsOneWidget);

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2100)),
    );
    touch.success('HOLD');
    await settle(tester);
    expect(find.byType(ResultScreen), findsNothing);
    expect(
      tester.widget<TalkScreen>(find.byType(TalkScreen)).deal.id,
      'sabera',
    );
    expect(find.text('完了'), findsOneWidget);
  });
}
