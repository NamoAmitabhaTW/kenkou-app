import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/kit/buttons.dart';
import 'package:futuremode2026/features/kenkou/ui/home_page.dart';
import 'package:futuremode2026/features/rhythm/ui/song_selection_page.dart';
import 'package:futuremode2026/games_home_page.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const storageChannel = MethodChannel('plugins.flutter.io/path_provider');

  setUp(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      storageChannel,
      (_) async => throw PlatformException(code: 'test-default-settings'),
    );
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      storageChannel,
      null,
    );
  });

  testWidgets('健口操首頁:開始健口操在上、先做暖身在下,兩顆按鈕同樣大', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: KenkouHomePage()));
    await tester.pumpAndSettle();

    final start = find.widgetWithText(AppButton, '開始健口操');
    final warmup = find.widgetWithText(AppButton, '先做暖身');
    expect(start, findsOneWidget);
    expect(warmup, findsOneWidget);
    expect(tester.getSize(warmup), tester.getSize(start));
    expect(tester.getTopLeft(start).dy, lessThan(tester.getTopLeft(warmup).dy));
    expect(tester.widget<AppButton>(warmup).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  Future<void> pumpGamesHome(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GamesHomePage(),
          bottomNavigationBar: SizedBox(height: 80),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  const gameLabels = ['跟著音樂動一動', '快問快答', '小精靈吃金幣', '俄羅斯方塊', '尪仔標'];

  testWidgets('一般手機加底部分頁，五個遊戲入口無須捲動', (tester) async {
    await pumpGamesHome(tester, const Size(360, 740));

    double previousTop = -1;
    for (final label in gameLabels) {
      final entry = find.text(label);
      expect(entry.hitTestable(), findsOneWidget);
      final bounds = tester.getRect(entry);
      expect(bounds.top, greaterThan(previousTop));
      expect(bounds.bottom, lessThanOrEqualTo(740 - 80));
      previousTop = bounds.top;
    }
    expect(find.byType(Scrollable), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('跟著音樂動一動'));
    await tester.pumpAndSettle();
    expect(find.byType(SongSelectionPage), findsOneWidget);
    expect(find.text('動一動①'), findsOneWidget);
    expect(find.text('動一動②'), findsOneWidget);
  });

  testWidgets('更矮的手機(360×640):五個入口依序排列,無須捲動', (tester) async {
    await pumpGamesHome(tester, const Size(360, 640));

    double previousTop = -1;
    for (final label in gameLabels) {
      final entry = find.text(label);
      expect(entry.hitTestable(), findsOneWidget);
      final bounds = tester.getRect(entry);
      expect(bounds.top, greaterThan(previousTop));
      expect(bounds.bottom, lessThanOrEqualTo(640 - 80));
      previousTop = bounds.top;
    }
    expect(find.byType(Scrollable), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('選歌頁列出兩首歌曲、動作摘要，沒有動作測試入口', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SongSelectionPage()));

    expect(find.text('動一動①'), findsOneWidget);
    expect(find.text('動一動②'), findsOneWidget);
    Finder phrase(String text) => find.byWidgetPredicate(
      (widget) => widget is Text && widget.data?.replaceAll('\n', '') == text,
    );
    expect(phrase('舉左手、舉右手、張開雙臂、拍手、雙手舉高高'), findsOneWidget);
    expect(phrase('雙手摸肩膀、身體往左彎、身體往右彎、張開雙臂、拍手'), findsOneWidget);
    expect(find.text('動作測試'), findsNothing, reason: 'debug 版也不放入口');
    expect(tester.takeException(), isNull);
  });
}
