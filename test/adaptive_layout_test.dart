import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/adaptive_layout.dart';

void main() {
  test('短邊 600 以上算平板,寬比高大算橫放', () {
    expect(ScreenLayout.from(const Size(402, 874)), ScreenLayout.phonePortrait);
    expect(ScreenLayout.from(const Size(874, 402)), ScreenLayout.phoneLandscape);
    expect(ScreenLayout.from(const Size(1024, 1366)), ScreenLayout.tabletPortrait);
    expect(ScreenLayout.from(const Size(1366, 1024)), ScreenLayout.tabletLandscape);
    expect(ScreenLayout.from(const Size(375, 1024)), ScreenLayout.phonePortrait);
    expect(ScreenLayout.phonePortrait.scale, 1);
    expect(ScreenLayout.tabletPortrait.scale, kTabletScale);
  });

  group('平板放大字', () {
    Future<TextScaler> scalerAt(WidgetTester tester, Size size,
        {double system = 1}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = system;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      late TextScaler scaler;
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => TabletTextScale(child: child!),
        home: Builder(builder: (context) {
          scaler = MediaQuery.textScalerOf(context);
          return const SizedBox.shrink();
        }),
      ));
      return scaler;
    }

    testWidgets('手機不變,平板至少 1.4 倍,系統字級更大時照系統的', (tester) async {
      expect((await scalerAt(tester, const Size(402, 874))).scale(10), 10);
      expect((await scalerAt(tester, const Size(1024, 1366))).scale(10),
          closeTo(14, 1e-9));
      expect(
          (await scalerAt(tester, const Size(1024, 1366), system: 2))
              .scale(10),
          closeTo(20, 1e-9));
    });

    testWidgets('分頁列自己限制字級上限(1.3 倍)時不會出錯', (tester) async {
      tester.view.physicalSize = const Size(1024, 1366);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => TabletTextScale(child: child!),
        home: Scaffold(
          bottomNavigationBar: NavigationBar(
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home), label: '健口操'),
              NavigationDestination(icon: Icon(Icons.games), label: '小遊戲'),
            ],
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('小遊戲'), findsOneWidget);
    });
  });

  testWidgets('首頁版面:直放時標題在按鈕上面,橫放時標題在左、按鈕在右', (tester) async {
    Future<void> pumpAt(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: HeroLayout(
            header: Text('標題'),
            actions: SizedBox(height: 60, child: Text('按鈕')),
          ),
        ),
      ));
    }

    addTearDown(tester.view.reset);
    await pumpAt(const Size(402, 874));
    expect(tester.getTopLeft(find.text('標題')).dy,
        lessThan(tester.getTopLeft(find.text('按鈕')).dy));

    await pumpAt(const Size(1366, 1024));
    expect(tester.getTopLeft(find.text('標題')).dx,
        lessThan(tester.getTopLeft(find.text('按鈕')).dx));
    expect(tester.takeException(), isNull);
  });
}
