import 'package:flutter/material.dart';

import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/app_type.dart';
import '../../../core/ui/fit_page.dart';
import '../../../core/ui/kit/common_widgets.dart';
import '../../../core/ui/kit/buttons.dart';
import '../../../core/ui/kit/progress.dart';
import '../../../core/ui/pingan_image.dart';
import '../domain/exercise_program.dart';
import '../domain/stage_text.dart';
import 'session_controller.dart';
import 'stage_style.dart';

class StageBreakView extends StatelessWidget {
  const StageBreakView({
    super.key,
    required this.stageBreak,
    required this.countdown,
    required this.onExit,
    required this.onRest,
    required this.onContinue,
  });

  final StageBreak stageBreak;

  final int countdown;
  final VoidCallback onExit;

  final VoidCallback onRest;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return ColoredBox(
      color: kPageBackground,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final landscape = box.maxWidth > box.maxHeight && box.maxWidth >= 700;
            final padding = centeredListPadding(
              box.maxWidth,
              maxWidth: landscape ? 1200 : 820,
              padding: 20 * scale,
            ).copyWith(top: 12 * scale, bottom: 24 * scale);
            return FitPage(
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      PillButton.close(onPressed: onExit),
                      const Spacer(),
                    ],
                  ),
                  FitGap(14 * scale),
                  StageDots(
                    labels: [for (final stage in KenkouStage.values) stage.label],
                    current: stageBreak.next.index,
                  ),
                  FitGap(18 * scale),
                  if (landscape)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(flex: 4, child: FitShrink(child: _pingan(scale, 260))),
                        SizedBox(width: 24 * scale),
                        Expanded(flex: 6, child: _details(context, scale, wideButtons: true)),
                      ],
                    )
                  else ...[
                    FitShrink(child: _pingan(scale, 200)),
                    FitGap(12 * scale),
                    _details(context, scale, wideButtons: box.maxWidth >= 600),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _pingan(double scale, double height) {
    final pinganHeight = height * scale;
    return SizedBox(
      height: pinganHeight,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PinganImage(height: pinganHeight),
          Positioned(
            left: 0,
            top: pinganHeight * 0.12,
            child: Icon(Icons.auto_awesome, size: 34 * scale, color: kGold),
          ),
          Positioned(
            right: 0,
            top: pinganHeight * 0.3,
            child: Icon(Icons.auto_awesome, size: 28 * scale, color: kGold),
          ),
          Positioned(
            right: pinganHeight * 0.12,
            top: 0,
            child: Icon(Icons.auto_awesome, size: 22 * scale, color: kPersimmon),
          ),
        ],
      ),
    );
  }

  Widget _details(BuildContext context, double scale, {required bool wideButtons}) {
    final type = AppType.of(context);
    final next = stageBreak.next;
    final continueButton = AppButton(
      label: '繼續',
      icon: Icons.play_arrow_rounded,
      trailing: '（$countdown 秒後自動開始）',
      onPressed: onContinue,
    );
    final restButton = AppButton(
      label: '再休息一下',
      icon: Icons.pause_rounded,
      tone: AppButtonTone.secondary,
      onPressed: onRest,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          StageText.doneTitle(stageBreak.finished),
          textAlign: TextAlign.center,
          style: type.title,
        ),
        FitGap(8 * scale),
        Text(
          '${StageText.done(stageBreak.finished)}\n喝口水、休息一下也可以。',
          textAlign: TextAlign.center,
          style: type.body,
        ),
        FitGap(20 * scale),
        Semantics(
          label: '下一段，${StageText.title(next)}，${StageText.preview(next, stageBreak.nextSteps)}',
          excludeSemantics: true,
          child: SoftCard(
            child: Row(
              children: [
                CircleIcon(stageIcon(next), size: 64 * scale),
                SizedBox(width: 16 * scale),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('下一段', style: type.caption),
                      Text(StageText.title(next), style: type.heading),
                      const SizedBox(height: 2),
                      Text(
                        StageText.preview(next, stageBreak.nextSteps),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: kInkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        FitGap(24 * scale),
        if (wideButtons)
          Row(
            children: [
              Expanded(flex: 4, child: restButton),
              SizedBox(width: 14 * scale),
              Expanded(flex: 6, child: continueButton),
            ],
          )
        else ...[
          continueButton,
          FitGap(12 * scale),
          restButton,
        ],
      ],
    );
  }
}
