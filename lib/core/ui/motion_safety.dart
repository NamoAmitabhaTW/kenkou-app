import 'package:flutter/material.dart';

import 'adaptive_layout.dart';
import 'app_theme.dart';
import 'phrase_text.dart';

abstract final class MotionSafety {
  static const general = ['動作慢慢做，別勉強', '不舒服就先停'];
  static const warmup = '慢慢抬頭，別往後仰太多';
  static const chair = '坐在穩固的椅子上';

  static String seat({required bool tablet}) =>
      '坐穩、背靠椅子，${tablet ? '平板' : '手機'}放在一個手臂遠';
}

class MotionSafetyCard extends StatelessWidget {
  const MotionSafetyCard({super.key, this.isWarmup = false});

  final bool isWarmup;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
    decoration: BoxDecoration(
      color: kCautionSoft,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: kCautionAmber, width: 1.5),
    ),
    child: Column(
      children: [
        for (final text in [
          ...MotionSafety.general,
          if (isWarmup) ...[
            MotionSafety.warmup,
            MotionSafety.seat(tablet: ScreenLayout.of(context).isTablet),
          ],
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: kCautionInk,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PhraseText(
                    text,
                    style: const TextStyle(
                      color: kInk,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
