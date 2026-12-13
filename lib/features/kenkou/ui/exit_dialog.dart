import 'package:flutter/material.dart';

import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/app_type.dart';
import '../../../core/ui/kit/common_widgets.dart';
import '../../../core/ui/kit/buttons.dart';
import '../../../core/ui/pingan_image.dart';
import '../domain/exit_text.dart';

enum ExitChoice { keepGoing, rest, end }

Future<ExitChoice?> showExitDialog(
  BuildContext context, {
  required int completedSteps,
  required bool canRest,
}) => showDialog<ExitChoice>(
  context: context,
  builder: (context) => ExitDialog(
    completedSteps: completedSteps,
    canRest: canRest,
  ),
);

class ExitDialog extends StatelessWidget {
  const ExitDialog({
    super.key,
    required this.completedSteps,
    required this.canRest,
  });

  final int completedSteps;
  final bool canRest;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final type = AppType.of(context);
    final roomy = MediaQuery.sizeOf(context).height >= 560 * scale;
    return Dialog(
      backgroundColor: kSurface,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.all(20 * scale),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28 * scale)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560 * scale),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24 * scale, 24 * scale, 24 * scale, 18 * scale),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (roomy) ...[
                Center(
                  child: PinganFace(size: 88 * scale, look: PinganLook.listen),
                ),
                SizedBox(height: 12 * scale),
              ],
              Text('今天先到這裡嗎？', textAlign: TextAlign.center, style: type.title),
              SizedBox(height: 8 * scale),
              Text(ExitText.message(completedSteps), textAlign: TextAlign.center, style: type.body),
              SizedBox(height: 20 * scale),
              AppButton(
                label: '繼續做',
                icon: Icons.play_arrow_rounded,
                onPressed: () => Navigator.pop(context, ExitChoice.keepGoing),
              ),
              if (canRest) ...[
                SizedBox(height: 12 * scale),
                AppButton(
                  label: '休息一下',
                  icon: Icons.pause_rounded,
                  tone: AppButtonTone.tonal,
                  onPressed: () => Navigator.pop(context, ExitChoice.rest),
                ),
              ],
              SizedBox(height: 12 * scale),
              AppButton(
                label: '先結束',
                tone: AppButtonTone.secondary,
                onPressed: () => Navigator.pop(context, ExitChoice.end),
              ),
              SizedBox(height: 14 * scale),
              Text(
                ExitText.note(completedSteps: completedSteps),
                textAlign: TextAlign.center,
                style: type.caption,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
