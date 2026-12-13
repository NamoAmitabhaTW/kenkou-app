import 'package:face_mesh/face_mesh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/kenkou/domain/demo_images.dart';
import 'package:futuremode2026/features/kenkou/domain/exercise_program.dart';
import 'package:futuremode2026/features/kenkou/domain/face_geometry.dart';
import 'package:futuremode2026/features/kenkou/domain/mouth_shape.dart';
import 'package:futuremode2026/features/kenkou/domain/session_runner.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';
import 'package:futuremode2026/features/kenkou/ui/demo_card.dart';
import 'package:futuremode2026/features/kenkou/domain/feedback.dart';
import 'package:futuremode2026/features/kenkou/ui/feedback_badge.dart';
import 'package:futuremode2026/features/kenkou/ui/session_hud.dart';

import 'support/layouts.dart';

const _hold = Duration(seconds: 3);
const _longHold = Duration(seconds: 5);
const _nudge = FeedbackMessage('再用力一點', FeedbackTone.nudge);
const _holding = FeedbackMessage('很好!維持住', FeedbackTone.hold);

void main() {
  final steps = buildProgram(const KenkouSettings());
  ExerciseStep step(String id) => steps.firstWhere((step) => step.id == id);
  KenkouSession sessionOf(String id) =>
      KenkouSession(steps: [step(id)], defaultHold: _hold);

  Future<void> pumpHud(
    WidgetTester tester,
    KenkouSession session, {
    FeedbackMessage? feedback,
  }) {
    return tester.pumpWidget(appFrame(
      Scaffold(
        backgroundColor: Colors.black,
        body: SessionHud(
          session: session,
          settings: const KenkouSettings(),
          step: session.step,
          frame: const FaceFrame(hasFace: false),
          classifier: MouthShapeClassifier(),
          lips: LipsClosedDetector(),
          targetScore: 0,
          voiceReady: true,
          feedback: feedback,
          countdown: 10,
          lastHeard: null,
          lastHeardDebug: '',
          onExit: () {},
          onPause: () {},
          onSkip: () {},
          onCountManually: () {},
        ),
      ),
    ));
  }

  final card = find.byType(DemoCard);

  String assetOf(WidgetTester tester) {
    final image = tester.widget<Image>(
        find.descendant(of: card, matching: find.byType(Image)));
    return (image.image as AssetImage).assetName.split('/').last;
  }

  bool isFlipped(WidgetTester tester) {
    final transform = tester.widget<Transform>(
        find.descendant(of: card, matching: find.byType(Transform)));
    return transform.transform.storage[0] < 0;
  }

  DemoArrow? arrowOf(WidgetTester tester) {
    final paints = find.descendant(
      of: card,
      matching: find.byWidgetPredicate(
          (widget) => widget is CustomPaint && widget.painter is DemoArrowPainter),
    );
    if (paints.evaluate().isEmpty) return null;
    return ((tester.widget<CustomPaint>(paints)).painter! as DemoArrowPainter)
        .arrow;
  }

  group('內容', () {
    testWidgets('口唇體操:有「這樣做」和示範圖,屋、衣換圖', (tester) async {
      useScreen(tester, kLayoutSizes['窄手機']!);
      final session = sessionOf('lips_u_i');
      await pumpHud(tester, session);

      expect(find.text('這樣做'), findsOneWidget);
      expect(card, findsOneWidget);
      expect(assetOf(tester), '01_lips_u.png');

      session.onFaceScore(0.9);
      session.tracker!.held = session.tracker!.requiredHold;
      session.onFaceScore(0.9);
      await pumpHud(tester, session);
      expect(assetOf(tester), '02_lips_i.png');
    });

    testWidgets('發音體操沒有示範卡', (tester) async {
      useScreen(tester, kLayoutSizes['窄手機']!);
      await pumpHud(tester, sessionOf('pataka_pa_1'), feedback: _nudge);

      expect(find.text('這樣做'), findsNothing);
      expect(card, findsNothing);
      final badge = tester.getCenter(find.byType(FeedbackBadge));
      expect(badge.dx, closeTo(180, 1));
    });

    testWidgets('舌壓右邊的圖是左邊那張翻轉過來的', (tester) async {
      useScreen(tester, kLayoutSizes['窄手機']!);
      await pumpHud(tester, sessionOf('tongue_press_left'));
      expect(assetOf(tester), '05_tongue_press.png');
      expect(isFlipped(tester), isFalse);

      await pumpHud(tester, sessionOf('tongue_press_right'));
      expect(assetOf(tester), '05_tongue_press.png');
      expect(isFlipped(tester), isTrue);
    });

    testWidgets('舌頭往左右伸:每 2 秒翻轉一次;換了動作就不再翻', (tester) async {
      useScreen(tester, kLayoutSizes['窄手機']!);
      await pumpHud(tester, sessionOf('tongue_sides'));
      expect(isFlipped(tester), isFalse);

      await tester.pump(const Duration(milliseconds: 1900));
      expect(isFlipped(tester), isFalse);
      await tester.pump(const Duration(milliseconds: 100));
      expect(isFlipped(tester), isTrue);
      await tester.pump(const Duration(seconds: 2));
      expect(isFlipped(tester), isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(isFlipped(tester), isTrue);

      await pumpHud(tester, sessionOf('tongue_up'));
      expect(assetOf(tester), '19_tongue_up.png');
      expect(isFlipped(tester), isFalse);
      await tester.pump(const Duration(seconds: 6));
      expect(isFlipped(tester), isFalse);

      await pumpHud(tester, sessionOf('tongue_sides'));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('耳朵前面按摩疊圓箭頭;舌頭轉圈的箭頭跟著這一段換方向', (tester) async {
      useScreen(tester, kLayoutSizes['窄手機']!);
      await pumpHud(tester, sessionOf('saliva_parotid'));
      expect(assetOf(tester), '06_parotid.png');
      expect(arrowOf(tester), DemoArrow.parotid);

      final circle = sessionOf('tongue_circle');
      await pumpHud(tester, circle);
      expect(assetOf(tester), '21_tongue_circle.png');
      expect(arrowOf(tester), DemoArrow.circleClockwise);

      circle.completeGuided();
      await pumpHud(tester, circle);
      expect(assetOf(tester), '21_tongue_circle.png');
      expect(arrowOf(tester), DemoArrow.circleCounterclockwise);

      await pumpHud(tester, sessionOf('tongue_down'));
      expect(arrowOf(tester), isNull);
    });
  });

  group('位置', () {
    testWidgets('手機:動作卡下面、靠右,回饋在它左邊同一列', (tester) async {
      useScreen(tester, kLayoutSizes['窄手機']!);
      final session = sessionOf('lips_u_i');
      await pumpHud(tester, session);
      final cardOnly = tester.getRect(card);
      final section = tester.getRect(find.text('口唇體操'));

      await pumpHud(tester, session, feedback: _nudge);
      await tester.pumpAndSettle();
      final withFeedback = tester.getRect(card);
      final badge = tester.getRect(find.byType(FeedbackBadge));

      expect(withFeedback, cardOnly, reason: '有沒有回饋,示範卡都在同一個位置');
      expect(tester.getRect(find.text('口唇體操')), section, reason: '動作卡不會被推動');
      expect(card.evaluate(), hasLength(1));
      expect(cardOnly.right, 360 - 16, reason: '靠右');
      expect(cardOnly.width, 148);
      expect(cardOnly.top,
          greaterThan(tester.getRect(find.byType(LinearProgressIndicator)).bottom),
          reason: '在動作卡下面');
      expect(badge.right, lessThanOrEqualTo(cardOnly.left));
      expect(badge.left, 16, reason: '回饋靠左');
      expect(badge.center.dy, inInclusiveRange(cardOnly.top, cardOnly.bottom));
    });

    testWidgets('圖區大小:手機 128×106,平板 172×150', (tester) async {
      Size imageArea() => tester.getSize(
          find.descendant(of: card, matching: find.byType(ColoredBox)).first);

      useScreen(tester, kLayoutSizes['窄手機']!);
      await pumpHud(tester, sessionOf('lips_u_i'));
      expect(imageArea(), const Size(128, 106));

      useScreen(tester, kLayoutSizes['平板直放']!);
      await pumpHud(tester, sessionOf('lips_u_i'));
      expect(tester.getSize(card).width, 200);
      expect(imageArea(), const Size(172, 150));
    });

    testWidgets('平板直放:跟手機一樣,在動作卡下面、靠右', (tester) async {
      useScreen(tester, kLayoutSizes['平板直放']!);
      await pumpHud(tester, sessionOf('lips_u_i'), feedback: _holding);
      await tester.pumpAndSettle();

      final rect = tester.getRect(card);
      final badge = tester.getRect(find.byType(FeedbackBadge));
      expect(rect.right, (1024 + 760) / 2 - 16);
      expect(rect.top,
          greaterThan(tester.getRect(find.byType(LinearProgressIndicator)).bottom));
      expect(badge.right, lessThanOrEqualTo(rect.left));
    });

    testWidgets('平板橫放:右上角;回饋留在左欄', (tester) async {
      useScreen(tester, kLayoutSizes['平板橫放']!);
      await pumpHud(tester, sessionOf('lips_u_i'), feedback: _nudge);
      await tester.pumpAndSettle();

      final rect = tester.getRect(card);
      final badge = tester.getRect(find.byType(FeedbackBadge));
      final stepCard = tester.getRect(find.text('口唇體操'));

      expect(rect.right, 1366 - 16);
      expect(rect.top, lessThan(150), reason: '在右上角');
      expect(rect.left, greaterThan(stepCard.right), reason: '在右邊鏡頭區,不在左欄');
      expect(badge.right, lessThan(rect.left), reason: '回饋還在左欄');
      expect(badge.center.dx, lessThan(1366 / 2));
    });

    testWidgets('平板橫放沒有回饋時,示範卡也在右上角', (tester) async {
      useScreen(tester, kLayoutSizes['平板橫放']!);
      await pumpHud(tester, sessionOf('tongue_down'));

      expect(tester.getRect(card).right, 1366 - 16);
      expect(tester.getRect(card).top, lessThan(150));
    });
  });

  group('放得下', () {
    for (final MapEntry(key: name, value: size) in kLayoutSizes.entries) {
      if (name == '手機橫放') continue;
      final scales = size.shortestSide >= 600 ? [1.0, 1.5, 2.0] : [1.0, 1.3, 1.5];
      for (final textScale in scales) {
        testWidgets('$name 字級 ${(textScale * 100).round()}%:每個動作、每一段都放得下',
            (tester) async {
          useScreen(tester, size, textScale: textScale);
          for (final candidate in steps) {
            final session = KenkouSession(steps: [candidate], defaultHold: _longHold);
            Future<void> check(String what, {FeedbackMessage? feedback}) async {
              await pumpHud(tester, session, feedback: feedback);
              await tester.pump(const Duration(milliseconds: 400));
              expect(tester.takeException(), isNull, reason: '${candidate.id} $what');
              if (find.byType(DemoCard).evaluate().isEmpty) return;
              final rect = tester.getRect(find.byType(DemoCard));
              expect(rect.right, lessThanOrEqualTo(size.width), reason: '${candidate.id} $what');
              expect(rect.bottom, lessThanOrEqualTo(size.height), reason: '${candidate.id} $what');
            }

            final feedback = switch (candidate.mode) {
              StepMode.guided => null,
              StepMode.face => _holding,
              StepMode.speech => _nudge,
            };
            await check('第一段', feedback: feedback);
            if (candidate.mode == StepMode.face) await check('提醒', feedback: _nudge);
            if (candidate.mode == StepMode.guided) {
              while (session.completeGuided() == SessionEvent.partial) {
                await check('第 ${session.subIndex + 1} 段');
              }
            }
          }
        });
      }
    }
  });
}
