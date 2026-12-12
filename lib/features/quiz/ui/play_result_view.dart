import 'package:flutter/material.dart';

import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/fit_page.dart';
import '../../../core/ui/kit/buttons.dart';
import '../../../core/ui/result_pieces.dart';

class QuizResultView extends StatelessWidget {
  const QuizResultView({
    super.key,
    required this.correctCount,
  });

  final int correctCount;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return FitPage(
      padding: EdgeInsets.all(28 * scale),
      alignment: Alignment.center,
      child: ContentWidth(
        child: Column(
          children: [
            const Text(
              '恭喜你!',
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w900,
                color: kInk,
              ),
            ),
            const FitGap(12),
            ScoreHeadline(prefix: '答對 ', value: correctCount, suffix: ' 題'),
            const FitGap(32),
            AppButton(
              label: '回到首頁',
              icon: Icons.home_outlined,
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}
