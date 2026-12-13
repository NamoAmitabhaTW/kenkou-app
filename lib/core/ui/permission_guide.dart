import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../media/mic_stream.dart';
import '../system_channel.dart';
import 'adaptive_layout.dart';
import 'app_theme.dart';
import 'app_type.dart';
import 'kit/common_widgets.dart';
import 'kit/buttons.dart';
import 'phrase_text.dart';

class PermissionGuideCard extends StatelessWidget {
  const PermissionGuideCard({
    super.key,
    required this.icon,
    required this.title,
    required this.reason,
    this.steps = const [],
  });

  final IconData icon;
  final String title;
  final String reason;
  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final type = AppType.of(context);
    return SoftCard(
      padding: EdgeInsets.fromLTRB(20 * scale, 24 * scale, 20 * scale, 24 * scale),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(icon, color: kRust, size: 48 * scale),
          SizedBox(height: 12 * scale),
          PhraseText(title, textAlign: TextAlign.center, style: type.heading),
          SizedBox(height: 8 * scale),
          PhraseText(reason, textAlign: TextAlign.center, style: type.body),
          if (steps.isNotEmpty) ...[
            SizedBox(height: 18 * scale),
            for (final (i, step) in steps.indexed) ...[
              if (i > 0) SizedBox(height: 12 * scale),
              _StepRow(number: i + 1, text: step),
            ],
          ],
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final type = AppType.of(context);
    final size = 34 * scale;
    return Row(
      children: [
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: kBrandGreen, shape: BoxShape.circle),
          child: Text('$number',
              style: TextStyle(
                  color: Colors.white, fontSize: 19 * scale, fontWeight: FontWeight.w900)),
        ),
        SizedBox(width: 12 * scale),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(text,
                maxLines: 1,
                style: type.body.copyWith(color: kInk, fontWeight: FontWeight.w800)),
          ),
        ),
      ],
    );
  }
}

List<String> _settingsSteps(String permission, String last) =>
    defaultTargetPlatform == TargetPlatform.iOS
    ? ['按下面的綠色按鈕', '打開「$permission」的開關', last]
    : ['按下面的綠色按鈕', '點「權限」，再點「$permission」', '選「允許」，$last'];

class _ReturnWatcher {
  _ReturnWatcher(VoidCallback onReturn) {
    _listener = AppLifecycleListener(
      onHide: () => _left = true,
      onResume: () {
        if (!_left) return;
        _left = false;
        onReturn();
      },
    );
  }

  late final AppLifecycleListener _listener;
  bool _left = false;

  void dispose() => _listener.dispose();
}

class CameraPermissionGuide extends StatefulWidget {
  const CameraPermissionGuide({
    super.key,
    required this.onRetry,
    required this.onExit,
    this.exitLabel = '回首頁',
    this.exitIcon = Icons.home_outlined,
  });

  final VoidCallback onRetry;
  final VoidCallback onExit;
  final String exitLabel;
  final IconData exitIcon;

  @override
  State<CameraPermissionGuide> createState() => _CameraPermissionGuideState();
}

class _CameraPermissionGuideState extends State<CameraPermissionGuide> {
  late final _ReturnWatcher _watcher;

  @override
  void initState() {
    super.initState();
    _watcher = _ReturnWatcher(() => widget.onRetry());
  }

  @override
  void dispose() {
    _watcher.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return ColoredBox(
      color: kPageBackground,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(24 * scale),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PermissionGuideCard(
                    icon: Icons.videocam_off_outlined,
                    title: '要先允許使用相機，才能開始',
                    reason: '平安要看著鏡頭，才知道動作做得怎麼樣。',
                    steps: _settingsSteps('相機', '回到這裡，就會自動開始'),
                  ),
                  SizedBox(height: 20 * scale),
                  AppButton(
                    label: '到設定打開相機',
                    icon: Icons.settings_outlined,
                    size: AppButtonSize.big,
                    onPressed: () => unawaited(SystemChannel.openAppSettings()),
                  ),
                  SizedBox(height: 12 * scale),
                  AppButton(
                    label: widget.exitLabel,
                    icon: widget.exitIcon,
                    tone: AppButtonTone.secondary,
                    size: AppButtonSize.mid,
                    onPressed: widget.onExit,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

@visibleForTesting
Future<bool> Function()? debugMicPermissionGuideOverride;

Future<bool> showMicPermissionGuide(
  BuildContext context, {
  required String reason,
  required String fallbackLabel,
}) async {
  final override = debugMicPermissionGuideOverride;
  if (override != null) return override();
  final granted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) =>
        _MicPermissionDialog(reason: reason, fallbackLabel: fallbackLabel),
  );
  return granted ?? false;
}

class _MicPermissionDialog extends StatefulWidget {
  const _MicPermissionDialog({
    required this.reason,
    required this.fallbackLabel,
  });

  final String reason;
  final String fallbackLabel;

  @override
  State<_MicPermissionDialog> createState() => _MicPermissionDialogState();
}

class _MicPermissionDialogState extends State<_MicPermissionDialog> {
  late final _ReturnWatcher _watcher;

  @override
  void initState() {
    super.initState();
    _watcher = _ReturnWatcher(_checkAgain);
  }

  Future<void> _checkAgain() async {
    final granted = await MicStream.hasPermission();
    if (granted && mounted) Navigator.pop(context, true);
  }

  @override
  void dispose() {
    _watcher.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return Dialog(
      backgroundColor: kPageBackground,
      insetPadding: EdgeInsets.all(16 * scale),
      child: SingleChildScrollView(
        padding: EdgeInsets.all(16 * scale),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PermissionGuideCard(
                icon: Icons.mic_off_outlined,
                title: '要先允許使用麥克風，才能用說的',
                reason: widget.reason,
                steps: _settingsSteps('麥克風', '回到這裡就可以用說的'),
              ),
              SizedBox(height: 16 * scale),
              AppButton(
                label: '到設定打開麥克風',
                icon: Icons.settings_outlined,
                size: AppButtonSize.big,
                onPressed: () => unawaited(SystemChannel.openAppSettings()),
              ),
              SizedBox(height: 12 * scale),
              AppButton(
                label: widget.fallbackLabel,
                tone: AppButtonTone.secondary,
                size: AppButtonSize.mid,
                onPressed: () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
