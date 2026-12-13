import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/media/album_queue.dart';
import 'package:futuremode2026/core/ui/kit/progress.dart';
import 'package:futuremode2026/core/ui/kit/stage_chips.dart';
import 'package:futuremode2026/core/ui/phrase_text.dart';
import 'package:futuremode2026/features/kenkou/ui/certificate.dart';
import 'package:futuremode2026/features/kenkou/ui/session_result_view.dart';

import 'support/fake_album.dart';
import 'support/layouts.dart';

void main() {
  final at = DateTime(2026, 10, 22, 15, 29);

  late List<Rect?> shared;
  Completer<void>? sharing;
  late int renders;

  setUp(() {
    shared = [];
    sharing = null;
    renders = 0;
  });

  Widget result({
    bool finishedAll = true,
    String? recordId,
    AlbumQueue? queue,
  }) => SessionResultView(
    completed: finishedAll ? 24 : 10,
    total: 24,
    at: at,
    recordId: recordId,
    queue: queue,
    shareCertificate: (origin) {
      shared.add(origin);
      return sharing?.future ?? Future.value();
    },
    renderCertificate: () async {
      renders++;
      return Uint8List.fromList([137, 80, 78, 71]);
    },
  );

  Widget view({bool finishedAll = true}) => appFrame(
    Scaffold(
      body: SafeArea(
        child: result(finishedAll: finishedAll),
      ),
    ),
  );

  void expectNoScrolling() => expect(find.byType(Scrollable), findsNothing);

  for (final MapEntry(key: name, value: size) in kLayoutSizes.entries) {
    for (final textScale in [1.0, 2.0]) {
      for (final finishedAll in [true, false]) {
        testWidgets('$name 字級 ${(textScale * 100).round()}% ${finishedAll ? '全部做完' : '中途結束'}:放得下', (
          tester,
        ) async {
          useScreen(tester, size, textScale: textScale);
          await tester.pumpWidget(
            view(finishedAll: finishedAll),
          );
          expect(find.text('全部做完了！'), findsNothing);
          expect(find.text('今天做到這裡，很棒！'), findsNothing);
          expectNoScrolling();
          expect(find.text('回首頁'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('全部做完:沒有標題、鼓勵的句子、獎牌、每一段打勾,直接是獎狀', (tester) async {
    useScreen(tester, kLayoutSizes['平板直放']!);
    await tester.pumpWidget(view());

    expect(find.text('今天的嘴巴，也動得很認真。'), findsNothing);
    expect(find.byType(Medal), findsNothing);
    expect(find.byType(StageChips), findsNothing);
    expect(find.byType(CertificatePreview), findsOneWidget);
    expect(find.text('把獎狀傳給家人'), findsOneWidget);
    expect(find.textContaining('影片'), findsNothing);
  });

  group('獎狀存相簿', () {
    late Directory root;
    late FakeAlbum album;
    late AlbumQueue queue;

    setUp(() async {
      root = Directory('${(await Directory.systemTemp.createTemp('certificate')).path}/media');
      album = FakeAlbum();
      queue = AlbumQueue(saver: album, root: () async => root);
    });

    tearDown(() async {
      if (await root.parent.exists()) await root.parent.delete(recursive: true);
    });

    Widget frame(Widget child) => appFrame(Scaffold(body: SafeArea(child: child)));

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
        if (queue.status.value.items.values.every((item) => !item.isPending) &&
            queue.status.value.items.isNotEmpty) {
          break;
        }
      }
      await tester.pump();
    }

    testWidgets('結果頁出現就畫一次、存到相簿;傳給家人不再重畫', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      await tester.pumpWidget(frame(result(recordId: 'kenkou_1', queue: queue)));
      await settle(tester);

      expect(album.saved, hasLength(1));
      expect(album.saved.single, startsWith('kenkou_1_'));
      expect(find.text('獎狀已存到相簿'), findsOneWidget);

      await tester.tap(find.text('把獎狀傳給家人'));
      await tester.pump();
      expect(renders, 1);
    });

    testWidgets('沒有相簿權限:獎狀留在待存區,寫原因、附「到設定開啟」', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      album
        ..access = false
        ..grantOnRequest = false;
      await tester.pumpWidget(frame(result(recordId: 'kenkou_1', queue: queue)));
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
        if (queue.status.value.items.values.any((item) => item.state == AlbumItemState.failed)) {
          break;
        }
      }
      await tester.pump();

      expect(album.saved, isEmpty);
      expect(
          find.byWidgetPredicate((widget) =>
              widget is PhraseText && widget.text == '獎狀還沒存到相簿：要到手機的「設定」打開「照片」'),
          findsOneWidget);
      expect(find.text('到設定開啟'), findsOneWidget);
    });
  });

  testWidgets('中途結束:一樣只有標題和獎狀', (tester) async {
    useScreen(tester, kLayoutSizes['平板直放']!);
    await tester.pumpWidget(view(finishedAll: false));

    expect(find.text('下次接著做就好。'), findsNothing);
    expect(find.byType(Medal), findsNothing);
    expect(find.byType(StageChips), findsNothing);
    expect(find.byType(CertificatePreview), findsOneWidget);
  });

  testWidgets('把獎狀傳給家人:帶按鈕位置;準備中按不下去', (tester) async {
    useScreen(tester, kLayoutSizes['手機直放']!);
    sharing = Completer<void>();
    await tester.pumpWidget(view());

    final button = find.text('把獎狀傳給家人');
    await tester.tap(button);
    await tester.pump();
    expect(shared, hasLength(1));
    expect(shared.single, isNotNull, reason: 'iPad 的分享框要知道從哪裡跳出來');
    expect(find.text('正在準備獎狀'), findsOneWidget);

    await tester.tap(find.text('正在準備獎狀'));
    await tester.pump();
    expect(shared, hasLength(1), reason: '準備中不會再傳一次');

    sharing!.complete();
    await tester.pump();
    expect(find.text('把獎狀傳給家人'), findsOneWidget);
  });

  testWidgets('回首頁:離開結算畫面', (tester) async {
    useScreen(tester, kLayoutSizes['平板直放']!);
    await tester.pumpWidget(appFrame(const Scaffold(body: Text('首頁'))));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute(
            builder: (_) => Scaffold(body: SafeArea(child: result())),
          ),
        );
    await tester.pumpAndSettle();

    await tester.tap(find.text('回首頁'));
    await tester.pumpAndSettle();
    expect(find.text('首頁'), findsOneWidget);
  });

  test('獎狀畫得出來(預覽和存檔用同一套畫法)', () async {
    final recorder = ui.PictureRecorder();
    Certificate.draw(Canvas(recorder), completed: 24, total: 24, at: at);
    final image = await recorder.endRecording().toImage(108, 135);
    expect(image.width, 108);
    image.dispose();
  });
}
