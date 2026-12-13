import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/media/album_queue.dart';
import 'package:futuremode2026/core/ui/album_notice.dart';

void main() {
  setUp(AlbumSkipNotice.debugReset);

  Future<void> open(WidgetTester tester, AlbumFailure failure) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => AlbumSkipNotice.showIfNeeded(context, failure),
          child: const Text('開始'),
        ),
      ),
    ));
    await tester.tap(find.text('開始'));
    await tester.pumpAndSettle();
  }

  testWidgets('沒權限:說這次圖不存、到設定打開就可以存', (tester) async {
    await open(tester, AlbumFailure.noAccess);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('這次平安畫的圖不會存到相簿'), findsOneWidget);
    expect(find.textContaining('就可以存'), findsOneWidget);
  });

  testWidgets('空間不夠:圖不存,不叫人去設定', (tester) async {
    await open(tester, AlbumFailure.noSpace);
    expect(find.textContaining('手機空間不夠'), findsOneWidget);
    expect(find.textContaining('設定'), findsNothing);
  });

  testWidgets('每次開 App 只說一次', (tester) async {
    await open(tester, AlbumFailure.noSpace);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('開始'));
    await tester.pumpAndSettle();
    expect(find.text('知道了'), findsNothing);
  });
}
