import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/media/album_queue.dart';
import 'package:futuremode2026/core/ui/app_theme.dart';
import 'package:futuremode2026/core/ui/result_pieces.dart';

import 'support/fake_album.dart';

void main() {
  late Directory root;
  late FakeAlbum album;
  late AlbumQueue queue;

  setUp(() async {
    root = Directory('${(await Directory.systemTemp.createTemp('status_line')).path}/media');
    album = FakeAlbum();
    queue = AlbumQueue(saver: album, root: () async => root);
  });

  tearDown(() async {
    if (await root.parent.exists()) await root.parent.delete(recursive: true);
  });

  Widget line(String? file) => MaterialApp(
        home: Scaffold(
          body: AlbumFileStatus(label: '平安畫的圖', fileName: file, queue: queue),
        ),
      );

  Future<String> add(WidgetTester tester) async => (await tester.runAsync(() async {
        final name = await queue.addBytes(Uint8List(4), recordId: 'aiDraw_1', extension: 'png');
        await queue.drain();
        return name;
      }))!;

  testWidgets('存好了說「已存到相簿」', (tester) async {
    final name = await add(tester);
    await tester.pumpWidget(line(name));
    expect(find.text('平安畫的圖已存到相簿'), findsOneWidget);
  });

  testWidgets('沒有權限:說到設定打開,按「到設定開啟」開系統設定', (tester) async {
    album
      ..access = false
      ..grantOnRequest = false;
    final calls = <String>[];
    const channel = MethodChannel('tw.aarontsai.kenkou/system');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    final name = await add(tester);
    await tester.pumpWidget(line(name));
    expect(find.text('平安畫的圖還沒存到相簿：要到手機的「設定」打開「照片」'), findsOneWidget);
    expect(find.text('再試一次'), findsNothing);

    await tester.tap(find.text('到設定開啟'));
    await tester.pump();
    expect(calls, ['openAppSettings']);
  });

  testWidgets('開始前就沒權限:這次不存,也附「到設定開啟」', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AlbumFileStatus(
            label: '平安畫的圖', fileName: null, skipped: AlbumFailure.noAccess, queue: queue),
      ),
    ));
    expect(find.text('這次平安畫的圖不會存到相簿：還沒允許存到相簿'), findsOneWidget);
    expect(find.text('到設定開啟'), findsOneWidget);
  });

  testWidgets('卡片先不存:說離開畫面時會存', (tester) async {
    final name = (await tester.runAsync(() => queue.addBytes(Uint8List(4),
        recordId: 'aiMemory_1', extension: 'png', hold: true)))!;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AlbumFileStatus(label: '卡片', fileName: name, queue: queue)),
    ));
    expect(find.text('離開這個畫面時，卡片會存到相簿'), findsOneWidget);
    expect(find.text('再試一次'), findsNothing);
  });

  testWidgets('沒存進去:有「再試一次」,按了存進去', (tester) async {
    album.outcomes.add(AlbumFailure.unexpected);
    final name = (await tester.runAsync(() async {
      final name = await queue.addBytes(Uint8List(4), recordId: 'aiDraw_1', extension: 'png');
      await queue.drain();
      return name;
    }))!;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AlbumFileStatus(label: '平安畫的圖', fileName: name, queue: queue)),
    ));
    expect(find.text('平安畫的圖還沒存到相簿'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('再試一次'));
      await queue.drain();
    });
    await tester.pump();
    expect(find.text('平安畫的圖已存到相簿'), findsOneWidget);
  });

  testWidgets('卡片裡的按鈕:白底、綠色粗框,不是預設的淡框', (tester) async {
    album.outcomes.add(AlbumFailure.unexpected);
    final name = (await tester.runAsync(() async {
      final name = await queue.addBytes(Uint8List(4), recordId: 'aiDraw_1', extension: 'png');
      await queue.drain();
      return name;
    }))!;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AlbumFileStatus(label: '平安畫的圖', fileName: name, queue: queue)),
    ));
    final style = tester.widget<OutlinedButton>(find.byType(OutlinedButton)).style!;
    final side = style.side!.resolve(<WidgetState>{})!;
    expect(side.color, kBrandGreen);
    expect(side.width, greaterThanOrEqualTo(2));
    expect(style.backgroundColor!.resolve(<WidgetState>{}), kSurface);
  });

  testWidgets('置中或靠左', (tester) async {
    final name = await add(tester);
    TextAlign alignOf(String text) => tester.widget<Text>(find.text(text)).textAlign!;
    Widget status({required bool centered}) => MaterialApp(
          home: Scaffold(
            body: AlbumFileStatus(
              label: '平安畫的圖',
              fileName: name,
              queue: queue,
              centered: centered,
            ),
          ),
        );

    await tester.pumpWidget(status(centered: true));
    expect(alignOf('平安畫的圖已存到相簿'), TextAlign.center);

    await tester.pumpWidget(status(centered: false));
    expect(alignOf('平安畫的圖已存到相簿'), TextAlign.start);
  });

  testWidgets('家人在別的畫面刪掉了,回來看到的是已經刪掉,沒有「再試一次」', (tester) async {
    album.outcomes.add(AlbumFailure.noSpace);
    final name = await add(tester);

    await tester.pumpWidget(line(name));
    expect(find.text('再試一次'), findsOneWidget);

    await tester.runAsync(() => queue.discard(name));
    await tester.pump();
    expect(find.text('這張平安畫的圖沒有存到相簿，已經刪掉了'), findsOneWidget);
    expect(find.text('再試一次'), findsNothing);
  });

  testWidgets('還沒輪到:儲存中', (tester) async {
    await tester.pumpWidget(line('aiDraw_1_1.png'));
    expect(find.text('平安畫的圖儲存中…'), findsOneWidget);
  });
}
