import 'package:flutter/material.dart';

import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/fit_page.dart';
import '../../../core/ui/kit/navigation.dart';
import '../data/live_chat_settings_store.dart';
import '../domain/draw_activity.dart';
import '../domain/memory_activity.dart';
import '../domain/pingan_pose.dart';
import '../domain/treasure_activity.dart';
import 'draw_session_page.dart';
import 'memory_prep_page.dart';
import 'memory_session_page.dart';
import 'participants_sheet.dart';
import 'pingan_figure.dart';
import 'treasure_prep_sheet.dart';
import 'treasure_session_page.dart';

class LiveChatHomePage extends StatefulWidget {
  const LiveChatHomePage({super.key});

  @override
  State<LiveChatHomePage> createState() => _LiveChatHomePageState();
}

class _LiveChatHomePageState extends State<LiveChatHomePage> {
  final _store = const LiveChatSettingsStore();

  Future<void> _startDraw() async {
    final participants = await showParticipantsSheet(context, store: _store);
    if (participants == null || !mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => DrawSessionPage(
          elderName: participants.elderName,
          familyNames: participants.familyNames,
        ),
      ),
    );
  }

  Future<void> _startMemory() async {
    final participants = await showParticipantsSheet(context, store: _store);
    if (participants == null || !mounted) return;
    final prep = await Navigator.push<MemoryPrep>(
      context,
      MaterialPageRoute(builder: (_) => const MemoryPrepPage()),
    );
    if (prep == null || !mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => MemorySessionPage(
          elderName: participants.elderName,
          familyNames: participants.familyNames,
          photo: prep.photo,
          plan: prep.plan,
        ),
      ),
    );
  }

  Future<void> _startTreasure() async {
    final participants = await showParticipantsSheet(context, store: _store);
    if (participants == null || !mounted) return;
    final treasures = await showTreasurePrepSheet(context);
    if (treasures == null || !mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => TreasureSessionPage(
          elderName: participants.elderName,
          familyNames: participants.familyNames,
          treasures: treasures,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outline;
    final scale = ScreenLayout.of(context).scale;
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            HeroLayout(
              gap: 20,
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
              header: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FitShrink(
                    child: SizedBox(height: 170 * scale, child: const _Greeting()),
                  ),
                  FitGap(8 * scale),
                  const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '和平安一起玩',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 40, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              actions: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ActivityButton(
                    title: DrawActivity.title,
                    caption: '大家說,平安來畫(約 8 分鐘)',
                    onPressed: _startDraw,
                  ),
                  FitGap(18 * scale),
                  Text(
                    '時光寶盒',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: outline),
                  ),
                  FitGap(8 * scale),
                  _ActivityButton(
                    title: MemoryActivity.title,
                    caption: '一起看照片、聊往事(約 8 分鐘)',
                    onPressed: _startMemory,
                  ),
                  FitGap(12 * scale),
                  _ActivityButton(
                    title: TreasureActivity.title,
                    caption: '一起找家裡的寶物(約 8 分鐘)',
                    onPressed: _startTreasure,
                  ),
                ],
              ),
            ),
            Positioned(
              top: 4,
              right: 8,
              child: const FamilySettingsButton(),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityButton extends StatelessWidget {
  const _ActivityButton({
    required this.title,
    required this.caption,
    required this.onPressed,
  });

  final String title;
  final String caption;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        style: kBigButtonStyle.copyWith(
          minimumSize: WidgetStatePropertyAll(
              Size.fromHeight(84 * ScreenLayout.of(context).scale)),
          padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(caption,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
}

class _Greeting extends StatelessWidget {
  const _Greeting();

  static const _bubbleColor = Color(0xFFFFE9C2);

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final bubble = Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: _bubbleColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Text(
            '我是平安～\n祝福大家平平安安！',
            style: TextStyle(
              color: kInk,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              height: 1.3,
            ),
          ),
        ),
        Positioned(
          right: 26,
          bottom: -12,
          child: CustomPaint(
            size: const Size(22, 14),
            painter: _TailPainter(_bubbleColor),
          ),
        ),
      ],
    );
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 320,
          height: 256,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              const Positioned(
                right: 16,
                bottom: 0,
                child: PinganFigure(pose: PinganPose.wave, height: 170),
              ),
              Positioned(
                left: 0,
                top: 0,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: still
                      ? Duration.zero
                      : const Duration(milliseconds: 700),
                  curve: const Interval(0.45, 1, curve: Curves.easeOutBack),
                  builder: (context, progress, child) => Opacity(
                    opacity: progress.clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: 0.7 + 0.3 * progress,
                      alignment: Alignment.bottomRight,
                      child: child,
                    ),
                  ),
                  child: bubble,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TailPainter extends CustomPainter {
  const _TailPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width * 0.85, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TailPainter oldDelegate) => oldDelegate.color != color;
}
