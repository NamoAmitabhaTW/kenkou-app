import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/kit/buttons.dart';
import '../../../core/ui/phrase_text.dart';
import '../domain/question.dart';
import 'play_page.dart' show QuizPhase;

class QuizQuestionView extends StatelessWidget {
  const QuizQuestionView({
    super.key,
    required this.question,
    required this.index,
    required this.phase,
    required this.imagePath,
    required this.remainingSeconds,
    required this.totalSeconds,
    required this.selected,
    required this.onAnswer,
    required this.onExit,
  });

  final QuizQuestion question;
  final int index;
  final QuizPhase phase;

  final String? imagePath;

  final int remainingSeconds;
  final int totalSeconds;

  final int? selected;

  final ValueChanged<int> onAnswer;

  final VoidCallback onExit;

  bool get _isCorrect => selected == question.correctOption;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return LayoutBuilder(
      builder: (context, box) {
        final options = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _optionButton(1, question.optionA, scale),
            SizedBox(height: 14 * scale),
            _optionButton(2, question.optionB, scale),
          ],
        );

        if (box.maxWidth > box.maxHeight) {
          return Padding(
            padding: EdgeInsets.all(16 * scale),
            child: Column(
              children: [
                _topRow(scale),
                SizedBox(height: 12 * scale),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 5, child: _promptBox(scale)),
                      SizedBox(width: 20 * scale),
                      Expanded(
                        flex: 4,
                        child: Center(
                          child: SingleChildScrollView(child: options),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        final tablet = scale > 1;
        return ContentWidth(
          maxWidth: tablet ? 840 : double.infinity,
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(16 * scale, 12 * scale, 16 * scale, 12 * scale),
                child: _topRow(scale),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20 * scale),
                  child: _promptBox(scale),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20 * scale, 16 * scale, 20 * scale, 20 * scale),
                child: options,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _topRow(double scale) {
    return SizedBox(
      height: 66 * scale,
      child: Row(
        children: [
          if (phase == QuizPhase.answering) _countdownBadge(scale),
          const Spacer(),
          PillButton.close(onPressed: onExit),
        ],
      ),
    );
  }

  Widget _promptBox(double scale) {
    final imagePath = this.imagePath;
    final hasImage = imagePath != null;

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth > box.maxHeight * 1.6;
        final content = hasImage
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (question.hasText)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: box.maxHeight * 0.4,
                      ),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          14 * scale,
                          10 * scale,
                          14 * scale,
                          8 * scale,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: box.maxWidth - 28 * scale,
                            child: PhraseText(
                              question.questionText,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                height: 1.3,
                                color: kInk,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Image.file(
                      File(imagePath),
                      fit: wide || question.hasText
                          ? BoxFit.contain
                          : BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.expand(),
                    ),
                  ),
                ],
              )
            : Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 18 * scale,
                  vertical: 14 * scale,
                ),
                child: LayoutBuilder(
                  builder: (context, inner) => Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: inner.maxWidth,
                        child: PhraseText(
                          question.hasText
                              ? question.questionText
                              : '第 ${index + 1} 題',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            height: 1.35,
                            color: kInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );

        return Container(
          decoration: panelDecoration(radius: 18 * scale),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              content,
              if (phase == QuizPhase.feedback)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _feedbackBand(scale),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _countdownBadge(double scale) {
    final urgent = remainingSeconds <= 5;
    final color = urgent ? kAlertRed : kInk;

    return Container(
      width: 66 * scale,
      height: 66 * scale,
      decoration: BoxDecoration(
        color: kSurface,
        shape: BoxShape.circle,
        border: Border.all(color: kBorder, width: 1.5),
        boxShadow: kSoftShadow,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 58 * scale,
            height: 58 * scale,
            child: CircularProgressIndicator(
              value: totalSeconds == 0 ? 0 : remainingSeconds / totalSeconds,
              strokeWidth: 5 * scale,
              backgroundColor: kBorder,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(12 * scale),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$remainingSeconds',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _feedbackBand(double scale) {
    final correct = _isCorrect;

    return TweenAnimationBuilder<double>(
      key: ValueKey('$index-$selected'),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutBack,
      builder: (context, value, child) {
        final fade = value.clamp(0.0, 1.0);
        return Opacity(
          opacity: fade,
          child: Transform.translate(
            offset: Offset(0, (1 - fade) * 40),
            child: child,
          ),
        );
      },
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(vertical: 16 * scale, horizontal: 16 * scale),
        color: (correct ? kSuccessGreen : kWrongRed).withValues(alpha: 0.92),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              correct ? Icons.thumb_up : Icons.lightbulb_outline,
              size: 34 * scale,
              color: Colors.white,
            ),
            SizedBox(width: 12 * scale),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  correct ? '答對了' : '正確答案是 ${question.correctOption}',
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _optionButton(int number, String text, double scale) {
    final isCorrectOption = number == question.correctOption;
    final showingAnswer = phase == QuizPhase.feedback && !_isCorrect;

    final Color background;
    final Color foreground;
    final BorderSide side;
    if (showingAnswer && isCorrectOption) {
      background = kBrandGreen;
      foreground = Colors.white;
      side = const BorderSide(color: kInk, width: 3);
    } else if (showingAnswer) {
      background = kSurfaceMuted;
      foreground = kBorderStrong;
      side = BorderSide.none;
    } else {
      background = kSurface;
      foreground = kInk;
      side = const BorderSide(color: kBorderStrong, width: 2);
    }

    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: phase == QuizPhase.answering ? () => onAnswer(number) : null,
        style: FilledButton.styleFrom(
          backgroundColor: background,
          disabledBackgroundColor: background,
          padding: EdgeInsets.symmetric(vertical: 20 * scale, horizontal: 20 * scale),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16 * scale),
            side: side,
          ),
        ),
        child: Row(
          children: [
            Text(
              '$number',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                color: foreground,
              ),
            ),
            SizedBox(width: 16 * scale),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
