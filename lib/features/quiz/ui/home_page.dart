import 'package:flutter/material.dart';

import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/number_setting_row.dart';
import '../data/quiz_cloud_source.dart';
import '../data/quiz_store.dart';
import '../domain/bank.dart';
import '../domain/question.dart';
import 'play_page.dart';
import 'question_bank_page.dart';
import 'question_editor_page.dart';

enum _FamilyAction { setup, bank }

class QuizHomePage extends StatefulWidget {
  const QuizHomePage({super.key, this.store, this.cloud});

  final QuizStore? store;
  final QuizCloudSource? cloud;

  @override
  State<QuizHomePage> createState() => _QuizHomePageState();
}

class _QuizHomePageState extends State<QuizHomePage> {
  late final _store = widget.store ?? QuizStore();
  late final QuizCloudSource _cloud = widget.cloud ?? WorkerQuizCloud();

  QuizBank? _bank;

  bool _syncing = true;

  bool _syncFailed = false;

  double? _downloadProgress;

  @override
  void initState() {
    super.initState();
    _reload();
    _sync();
  }

  Future<void> _sync() async {
    final result = await _store.updateFromCloud(
      _cloud,
      onImageProgress: (done, total) {
        if (mounted) setState(() => _downloadProgress = done / total);
      },
    );
    if (!mounted) return;
    if (result == QuizCloudUpdate.updated) await _reload();
    if (!mounted) return;
    setState(() {
      _syncing = false;
      _syncFailed = result == QuizCloudUpdate.failed;
    });
  }

  Future<void> _retry() async {
    if (_syncing) return;
    setState(() {
      _syncing = true;
      _syncFailed = false;
      _downloadProgress = null;
    });
    await _sync();
  }

  Future<void> _reload() async {
    final bank = await _store.load();
    if (mounted) setState(() => _bank = bank);
  }

  Future<void> _addQuestion() async {
    await Navigator.push<QuizQuestion>(
      context,
      MaterialPageRoute(
        builder: (_) => QuestionEditorPage(
          store: _store,
          question: QuizQuestion.create(),
          isNew: true,
        ),
      ),
    );
    await _reload();
  }

  Future<void> _openBank() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => QuestionBankPage(store: _store)),
    );
    await _reload();
  }

  Future<void> _start() async {
    final bank = await _store.load();
    final round = bank.drawRound();
    if (round.isEmpty || !mounted) return;

    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => QuizPlayPage(
          store: _store,
          questions: round,
          secondsPerQuestion: bank.secondsPerQuestion,
        ),
      ),
    );

    await _reload();
  }

  Future<void> _setSeconds(int seconds) async {
    await _store.setSeconds(seconds);
    await _reload();
  }

  Future<void> _setRoundSize(int count) async {
    await _store.setRoundSize(count);
    await _reload();
  }

  Future<void> _openFamilyMenu() async {
    final bank = _bank;
    if (bank == null) return;

    final action = await showModalBottomSheet<_FamilyAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(
                  '設定',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
              ),
              _MenuTile(
                icon: Icons.mic_none,
                title: '設置題目',
                onTap: () => Navigator.pop(context, _FamilyAction.setup),
              ),
              _MenuTile(
                icon: Icons.folder_copy_outlined,
                title: '題庫',
                onTap: () => Navigator.pop(context, _FamilyAction.bank),
              ),
              NumberSettingRow(
                icon: Icons.casino_outlined,
                label: '每輪出題:',
                unit: '題',
                value: bank.questionsPerRound,
                min: kMinQuestionsPerRound,
                max: kMaxQuestionsPerRound,
                onChanged: _setRoundSize,
              ),
              NumberSettingRow(
                icon: Icons.timer_outlined,
                label: '每題答題限時:',
                unit: '秒',
                value: bank.secondsPerQuestion,
                min: kMinSecondsPerQuestion,
                max: kMaxSecondsPerQuestion,
                onChanged: _setSeconds,
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );

    if (action == null || !mounted) return;
    switch (action) {
      case _FamilyAction.setup:
        await _addQuestion();
      case _FamilyAction.bank:
        await _openBank();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bank = _bank;
    final ready = bank?.canPlay ?? false;
    final noCloud = bank != null && !bank.hasCloud;
    final downloading = noCloud && _syncing;
    final offline = noCloud && _syncFailed;
    final updating =
        bank != null && bank.hasCloud && _syncing && _downloadProgress != null;
    final scale = ScreenLayout.of(context).scale;
    final buttonStyle = kBigButtonStyle.copyWith(
      minimumSize: WidgetStatePropertyAll(Size.fromHeight(56 * scale)),
    );

    Widget bigButton(
      String label,
      VoidCallback onPressed, {
      bool tonal = false,
    }) {
      final text = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
        ),
      );
      return tonal
          ? FilledButton.tonal(
              onPressed: onPressed,
              style: buttonStyle,
              child: text,
            )
          : FilledButton(onPressed: onPressed, style: buttonStyle, child: text);
    }

    final Widget action;
    if (bank == null || (downloading && !ready) || updating) {
      action = ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          value: bank == null ? null : _downloadProgress,
          minHeight: 12,
          backgroundColor: kBorder,
          valueColor: const AlwaysStoppedAnimation(kAccentGreen),
        ),
      );
    } else if (ready) {
      action = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          bigButton('開始', _start),
          if (offline) ...[
            const SizedBox(height: 14),
            bigButton('再試一次', _retry, tonal: true),
          ],
        ],
      );
    } else if (offline) {
      action = bigButton('再試一次', _retry);
    } else {
      action = bigButton('建立題目', _addQuestion, tonal: true);
    }

    final String? note;
    if (offline) {
      note = '要連上網路才能下載題目';
    } else if (downloading && !ready) {
      note = '正在下載題目…';
    } else if (updating) {
      note = '正在更新題目…';
    } else if (bank != null && !ready) {
      note = '還沒有題目,請家人先加入題目';
    } else {
      note = null;
    }

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            HeroLayout(
              gap: 56,
              header: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '快問快答',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 52,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  if (note != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      note,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ],
                ],
              ),
              actions: action,
            ),
            Positioned(
              top: 4,
              right: 8,
              child: CornerSettingsButton(
                onPressed: bank == null ? null : _openFamilyMenu,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      leading: Icon(icon, size: 30),
      title: Text(
        title,
        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
      ),
    );
  }
}
