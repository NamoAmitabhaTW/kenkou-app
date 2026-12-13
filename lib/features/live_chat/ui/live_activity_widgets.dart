import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../domain/activity_time.dart';
import '../domain/pingan_pose.dart';
import 'pingan_figure.dart';

class LiveStatusBar extends StatelessWidget {
  const LiveStatusBar({
    super.key,
    required this.icon,
    required this.text,
    required this.elapsed,
    required this.wrapUpAt,
  });

  final IconData icon;
  final String text;
  final Duration elapsed;
  final Duration wrapUpAt;

  @override
  Widget build(BuildContext context) {
    final endingSoon = ActivityTime.isEndingSoon(elapsed, wrapUpAt);
    return Row(
      children: [
        Icon(icon, size: 30, color: kAccentGreen),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              style:
                  const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        ),
        Text(
          ActivityTime.timeLeftLabel(elapsed, wrapUpAt),
          style: endingSoon
              ? const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: kCautionInk)
              : TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.outline),
        ),
      ],
    );
  }
}

class SubtitleBox extends StatelessWidget {
  const SubtitleBox({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: panelDecoration(radius: 14),
        child: SingleChildScrollView(
          reverse: true,
          child: Text(
            text.isEmpty ? '平安說的話會出現在這裡' : text,
            style: TextStyle(
              fontSize: 24,
              height: 1.35,
              color:
                  text.isEmpty ? Theme.of(context).colorScheme.outline : null,
            ),
          ),
        ),
      );
}

class ActivityMessage extends StatelessWidget {
  const ActivityMessage({
    super.key,
    this.icon,
    this.pose,
    required this.text,
    this.note,
    this.busy = false,
  });

  final IconData? icon;
  final PinganPose? pose;
  final String text;

  final String? note;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final pose = this.pose;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pose != null)
              PinganFigure(pose: pose, height: 150)
            else if (busy)
              SizedBox(
                width: 88,
                height: 88,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const SizedBox.expand(
                      child: CircularProgressIndicator(
                          strokeWidth: 6, color: kAccentGreen),
                    ),
                    Icon(icon, size: 40, color: kAccentGreen),
                  ],
                ),
              )
            else
              Icon(icon, size: 64, color: kAccentGreen),
            const SizedBox(height: 16),
            Text(text,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            if (note case final note?) ...[
              const SizedBox(height: 10),
              Text(note,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, color: kInkSoft)),
            ],
            if (busy && pose != null) ...[
              const SizedBox(height: 20),
              const CircularProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }
}

class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.tonal = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool tonal;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(label,
          maxLines: 1,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
    );
    final icon = this.icon;
    if (icon != null) {
      return tonal
          ? FilledButton.tonalIcon(
              onPressed: onPressed,
              style: kBigButtonStyle,
              icon: Icon(icon, size: 28),
              label: text)
          : FilledButton.icon(
              onPressed: onPressed,
              style: kBigButtonStyle,
              icon: Icon(icon, size: 28),
              label: text);
    }
    return tonal
        ? FilledButton.tonal(
            onPressed: onPressed, style: kBigButtonStyle, child: text)
        : FilledButton(onPressed: onPressed, style: kBigButtonStyle, child: text);
  }
}

Future<bool> confirmLeave(BuildContext context, String title, {String? note}) async {
  final leave = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('要結束$title嗎?'),
      content: note == null
          ? null
          : Text(note, style: const TextStyle(fontSize: 20, height: 1.4)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('繼續玩'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('結束'),
        ),
      ],
    ),
  );
  return leave ?? false;
}

class ListeningHint extends StatelessWidget {
  const ListeningHint({super.key, required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: panelDecoration(radius: 12, color: kSurfaceMuted),
        child: Row(
          children: [
            const Icon(Icons.hearing, size: 26, color: kAccentGreen),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in lines)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(line,
                          maxLines: 1,
                          style: const TextStyle(fontSize: 19, height: 1.35)),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
}

class NoticeLines extends StatelessWidget {
  const NoticeLines(this.lines, {super.key, this.boxed = true});

  final List<String> lines;
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in lines)
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(line,
                maxLines: 1,
                style: TextStyle(
                    fontSize: boxed ? 18 : 17,
                    height: 1.45,
                    color: boxed ? null : kInkSoft)),
          ),
      ],
    );
    if (!boxed) return column;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: panelDecoration(radius: 12, color: kSurfaceMuted),
      child: column,
    );
  }
}

InputDecoration fieldDecoration({
  String? label,
  String? hint,
  String? helper,
  String? error,
}) =>
    InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      errorText: error,
      labelStyle: const TextStyle(fontSize: 20, color: kInk),
      floatingLabelStyle: const TextStyle(
          fontSize: 20, color: kAccentGreen, fontWeight: FontWeight.w700),
      hintStyle: const TextStyle(color: kInkMuted),
      helperStyle: const TextStyle(fontSize: 16, color: kInkSoft),
      errorStyle: const TextStyle(fontSize: 17),
      border: const OutlineInputBorder(),
    );
