import 'package:flutter/material.dart';

import '../../../core/history/activity_log.dart';
import '../../../core/history/activity_record.dart';
import '../../../core/history/week_summary.dart';
import '../../../core/storage/activity_logs.dart';
import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/app_type.dart';
import '../../../core/ui/fit_page.dart';
import '../../../core/ui/kit/common_widgets.dart';
import '../../../core/ui/kit/buttons.dart';
import '../../../core/ui/kit/navigation.dart';
import '../../../core/ui/kit/week_strip.dart';
import '../../../core/ui/pingan_image.dart';
import '../data/settings_store.dart';
import '../domain/home_text.dart';
import '../domain/settings.dart';
import 'session_page.dart';
import 'warmup_page.dart';

class KenkouHomePage extends StatefulWidget {
  const KenkouHomePage({
    super.key,
    this.settingsStore,
    this.activityLog,
    this.now,
  });

  final KenkouSettingsStore? settingsStore;

  final ActivityLog? activityLog;

  final DateTime Function()? now;

  @override
  State<KenkouHomePage> createState() => _KenkouHomePageState();
}

class _KenkouHomePageState extends State<KenkouHomePage> with WidgetsBindingObserver {
  late final _store = widget.settingsStore ?? const KenkouSettingsStore();
  KenkouSettings? _settings;
  WeekSummary? _week;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadWeek();
  }

  Future<void> _reload() async {
    final settings = await _store.load();
    if (mounted) setState(() => _settings = settings);
    await _loadWeek();
  }

  Future<void> _loadWeek() async {
    final day = today(_now());
    final monday = mondayOf(day);
    final records = await (widget.activityLog ?? ActivityLogs.shared).between(
      monday,
      monday.add(const Duration(days: 6)),
    );
    if (mounted) setState(() => _week = WeekSummary.of(day, records));
  }

  Future<void> _start() async {
    final settings = _settings;
    if (settings == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => KenkouSessionPage(settings: settings)),
    );
    if (mounted) await _loadWeek();
  }

  Future<void> _startWarmup() async {
    final settings = _settings;
    if (settings == null) return;
    final route = MaterialPageRoute<bool>(
      builder: (_) => WarmupPage(showSkeleton: settings.showSkeleton),
    );
    final continueToKenkou = await Navigator.push(context, route);
    if (!mounted) return;
    if (continueToKenkou != true) {
      await _loadWeek();
      return;
    }
    await route.completed;
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) await _start();
  }

  @override
  Widget build(BuildContext context) {
    final layout = ScreenLayout.of(context);
    final scale = layout.scale;
    return Scaffold(
      backgroundColor: kPageBackground,
      body: Stack(
        children: [
          Positioned(
            top: -160 * scale,
            right: -160 * scale,
            child: Container(
              width: 340 * scale,
              height: 340 * scale,
              decoration: const BoxDecoration(color: kApricotSoft, shape: BoxShape.circle),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final landscape = box.maxWidth > box.maxHeight && box.maxWidth >= 700;
                final padding = centeredListPadding(
                  box.maxWidth,
                  maxWidth: landscape ? 1200 : 820,
                  padding: 20 * scale,
                ).copyWith(top: 16 * scale, bottom: 28 * scale);
                return FitPage(
                  padding: padding,
                  child: landscape
                      ? _landscape(context, scale)
                      : _portrait(context, layout),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _portrait(BuildContext context, ScreenLayout layout) {
    final scale = layout.scale;
    final phone = !layout.isTablet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context),
        FitGap(18 * scale),
        const _PinganCard(text: HomeText.pingan),
        FitGap(22 * scale),
        _weekCard(short: phone),
        FitGap(18 * scale),
        _buttons(scale),
      ],
    );
  }

  Widget _landscape(BuildContext context, double scale) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context),
        FitGap(18 * scale),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _PinganCard(text: HomeText.pingan),
                  FitGap(18 * scale),
                  _weekCard(short: false),
                ],
              ),
            ),
            SizedBox(width: 28 * scale),
            Expanded(child: _buttons(scale)),
          ],
        ),
      ],
    );
  }

  Widget _header(BuildContext context) {
    final type = AppType.of(context);
    final now = _now();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(HomeText.date(now), style: type.caption.copyWith(color: kInkSoft, fontSize: 19)),
        ),
        const FamilySettingsButton(),
      ],
    );
  }

  Widget _weekCard({required bool short}) {
    final week = _week;
    if (week == null) return const SizedBox.shrink();
    final scope = AppShellScope.maybeOf(context);
    return _ThisWeekCard(
      week: week,
      today: today(_now()),
      message: HomeText.week(week, today(_now()), short: short),
      onOpen: scope?.showRecords,
    );
  }

  Widget _buttons(double scale) {
    final ready = _settings != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          label: '開始健口操',
          icon: Icons.play_arrow_rounded,
          size: AppButtonSize.big,
          onPressed: ready ? _start : null,
        ),
        FitGap(14 * scale),
        AppButton(
          label: '先做暖身',
          icon: Icons.accessibility_new,
          tone: AppButtonTone.secondary,
          size: AppButtonSize.big,
          onPressed: ready ? _startWarmup : null,
        ),
      ],
    );
  }
}

class _PinganCard extends StatelessWidget {
  const _PinganCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return SoftCard(
      color: kApricotSoft,
      padding: EdgeInsets.fromLTRB(12 * scale, 12 * scale, 18 * scale, 12 * scale),
      child: Row(
        children: [
          FitShrink(child: PinganImage(height: 150 * scale)),
          SizedBox(width: 6 * scale),
          Expanded(child: SpeechBubble(text)),
        ],
      ),
    );
  }
}

class _ThisWeekCard extends StatelessWidget {
  const _ThisWeekCard({
    required this.week,
    required this.today,
    required this.message,
    required this.onOpen,
  });

  final WeekSummary week;
  final DateTime today;
  final String message;

  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final type = AppType.of(context);
    final card = Container(
      padding: EdgeInsets.all(18 * scale),
      decoration: panelDecoration(radius: 24 * scale),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('這一週', style: type.subheading),
              SizedBox(width: 12 * scale),
              Expanded(
                child: Text(
                  message,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: kInkSoft,
                  ),
                ),
              ),
              if (onOpen != null) Icon(Icons.chevron_right, size: 28 * scale, color: kInkSoft),
            ],
          ),
          SizedBox(height: 14 * scale),
          WeekStrip(week: week, today: today),
        ],
      ),
    );
    if (onOpen == null) return card;
    return Semantics(
      button: true,
      label: '這一週，$message，看紀錄',
      excludeSemantics: true,
      onTap: onOpen,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onOpen, child: card),
    );
  }
}
