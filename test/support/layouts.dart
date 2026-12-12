import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/ui/adaptive_layout.dart';
import 'package:futuremode2026/core/ui/app_theme.dart';

const kLayoutSizes = <String, Size>{
  '手機直放': Size(390, 844),
  '手機橫放': Size(844, 390),
  '平板直放': Size(1024, 1366),
  '平板橫放': Size(1366, 1024),
  '窄手機': Size(360, 740),
};

void useScreen(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Widget appFrame(Widget home) => MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => TabletTextScale(child: child!),
      home: home,
    );
