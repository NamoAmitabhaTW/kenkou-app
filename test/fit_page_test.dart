import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/fit_page.dart';

Widget _page(double height, {VoidCallback? onTap}) => MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 300,
          height: height,
          child: FitPage(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 100),
                const FitGap(100, min: 40),
                const FitShrink(minScale: 0.5, child: SizedBox(width: 200, height: 200)),
                SizedBox(
                  height: 60,
                  child: GestureDetector(
                    key: const Key('button'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onTap,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

RenderFitPage _fit(WidgetTester tester) =>
    tester.renderObject<RenderFitPage>(find.byWidgetPredicate((widget) => widget.runtimeType.toString() == '_FitPageBox'));

void main() {
  testWidgets('放得下就照原本大小', (tester) async {
    await tester.pumpWidget(_page(500));
    expect(_fit(tester).squeeze, 0);
    expect(_fit(tester).scale, 1);
    expect(tester.getTopLeft(find.byKey(const Key('button'))).dy, 400);
  });

  testWidgets('放不下先縮留白和插圖,剛好放得下', (tester) async {
    await tester.pumpWidget(_page(380));
    final fit = _fit(tester);
    expect(fit.squeeze, inInclusiveRange(0.49, 0.51));
    expect(fit.scale, 1);
    final bottom = tester.getBottomLeft(find.byKey(const Key('button'))).dy;
    expect(bottom, lessThanOrEqualTo(380));
    expect(bottom, greaterThan(379));
  });

  testWidgets('縮到下限還放不下才整頁縮小,按鈕照樣按得到', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_page(240, onTap: () => taps++));
    final fit = _fit(tester);
    expect(fit.squeeze, 1);
    expect(fit.scale, closeTo(240 / 300, 1e-9));
    final button = tester.getRect(find.byKey(const Key('button')));
    expect(button.bottom, closeTo(240, 1e-6));
    expect(button.width, closeTo(300 * 0.8, 1e-6));
    expect(button.left, closeTo(30, 1e-6));
    await tester.tapAt(button.center);
    expect(taps, 1);
  });

  testWidgets('高度變回夠的時候恢復原本大小', (tester) async {
    await tester.pumpWidget(_page(240));
    await tester.pumpWidget(_page(500));
    expect(_fit(tester).squeeze, 0);
    expect(_fit(tester).scale, 1);
    expect(tester.getSize(find.byType(FitShrink)).height, 200);
  });
}
