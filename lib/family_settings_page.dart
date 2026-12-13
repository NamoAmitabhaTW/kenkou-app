import 'dart:async';

import 'package:flutter/material.dart';

import 'core/game_settings.dart';
import 'core/media/album_queue.dart';
import 'core/system_channel.dart';
import 'core/ui/adaptive_layout.dart';
import 'core/ui/app_theme.dart';
import 'core/ui/app_type.dart';
import 'core/ui/kit/buttons.dart';
import 'core/ui/number_setting_row.dart';
import 'core/ui/phrase_text.dart';
import 'core/ui/privacy_policy.dart';
import 'core/ui/scroll_more_hint.dart';
import 'features/kenkou/data/settings_store.dart';
import 'features/kenkou/domain/settings.dart';
import 'features/kenkou/ui/settings_sheet.dart';
import 'features/live_chat/data/live_chat_settings_store.dart';
import 'features/live_chat/data/treasure_bank_store.dart';
import 'features/live_chat/ui/live_chat_settings_sheet.dart';
import 'features/live_chat/ui/treasure_bank_page.dart';
import 'features/pacman/data/settings_store.dart';
import 'features/pacman/ui/settings_sheet.dart';
import 'features/quiz/data/quiz_store.dart';
import 'features/quiz/domain/bank.dart';
import 'features/quiz/ui/question_bank_page.dart';

class FamilySettingsPage extends StatefulWidget {
  const FamilySettingsPage({super.key});

  @override
  State<FamilySettingsPage> createState() => _FamilySettingsPageState();
}

class _FamilySettingsPageState extends State<FamilySettingsPage> {
  final _kenkouStore = const KenkouSettingsStore();
  final _gameStore = const GameSettingsStore();
  final _quizStore = QuizStore();
  final _liveChatStore = const LiveChatSettingsStore();
  final _treasureStore = TreasureBankStore();

  KenkouSettings? _kenkou;
  GameSettings? _games;
  QuizBank? _bank;
  String? _elderName;
  int? _treasures;

  @override
  void initState() {
    super.initState();
    AlbumQueue.shared.status.addListener(_onAlbum);
    _reload();
  }

  @override
  void dispose() {
    AlbumQueue.shared.status.removeListener(_onAlbum);
    super.dispose();
  }

  void _onAlbum() {
    if (mounted) setState(() {});
  }

  Future<void> _reload() async {
    final kenkou = await _kenkouStore.load();
    final games = await _gameStore.load();
    final bank = await _quizStore.load();
    final liveChat = await _liveChatStore.load();
    final treasures = await _treasureStore.load();
    if (!mounted) return;
    setState(() {
      _kenkou = kenkou;
      _games = games;
      _bank = bank;
      _elderName = liveChat.elderName;
      _treasures = treasures.items.length;
    });
  }

  Future<void> _openKenkou() async {
    final settings = _kenkou;
    if (settings == null) return;
    await showKenkouSettingsSheet(context, settings: settings, store: _kenkouStore);
    await _reload();
  }

  Future<void> _openGames(
      Future<void> Function(BuildContext,
              {required GameSettings settings, required GameSettingsStore store})
          show) async {
    final settings = _games;
    if (settings == null) return;
    await show(context, settings: settings, store: _gameStore);
    await _reload();
  }

  Future<void> _openQuizBank() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => QuestionBankPage(store: _quizStore)),
    );
    await _reload();
  }

  Future<void> _openQuiz() async {
    final bank = _bank;
    if (bank == null) return;
    final editBank = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(
                  '快問快答設定',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
              ),
              NumberSettingRow(
                icon: Icons.casino_outlined,
                label: '每輪出題：',
                unit: '題',
                value: bank.questionsPerRound,
                min: kMinQuestionsPerRound,
                max: kMaxQuestionsPerRound,
                onChanged: _quizStore.setRoundSize,
              ),
              NumberSettingRow(
                icon: Icons.timer_outlined,
                label: '每題答題限時：',
                unit: '秒',
                value: bank.secondsPerQuestion,
                min: kMinSecondsPerQuestion,
                max: kMaxSecondsPerQuestion,
                onChanged: _quizStore.setSeconds,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                child: AppButton(
                  label: '編輯題庫',
                  icon: Icons.folder_copy_outlined,
                  size: AppButtonSize.small,
                  onPressed: () => Navigator.pop(context, true),
                ),
              ),
              const SizedBox(height: kSheetBottomGap),
            ],
          ),
        ),
      ),
    );
    if (editBank == true && mounted) {
      await _openQuizBank();
    } else {
      await _reload();
    }
  }

  Future<void> _openAi() async {
    await showLiveChatSettingsSheet(context, store: _liveChatStore);
    await _reload();
  }

  Future<void> _openTreasures() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => TreasureBankPage(store: _treasureStore)),
    );
    await _reload();
  }

  Future<void> _openStuck() async {
    await showDialog<void>(context: context, builder: (_) => const _StuckAlbumDialog());
  }

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final type = AppType.of(context);
    final kenkou = _kenkou;
    final games = _games;
    final bank = _bank;

    final groups = [
      _Group(icon: Icons.face_retouching_natural, title: '健口操', rows: [
        _Row(
          title: '動作的次數與時間',
          value: kenkou == null
              ? null
              : '口唇 ${kenkou.faceReps} 組 · 發音 ${kenkou.patakaReps} 次 · 維持 ${_seconds(kenkou.holdMillis / 1000)} 秒',
          onTap: _openKenkou,
        ),
      ]),
      _Group(icon: Icons.videogame_asset, title: '小遊戲', rows: [
        _Row(
          title: '跟著音樂動一動',
          value: games == null ? null : (games.showSkeleton ? '顯示骨架線' : '不顯示骨架線'),
          onTap: () => _openGames(showRhythmSettingsSheet),
        ),
        _Row(
          title: '快問快答',
          value: bank == null
              ? null
              : '每輪 ${bank.questionsPerRound} 題 · 每題 ${bank.secondsPerQuestion} 秒 · 題庫 ${bank.questions.length} 題',
          onTap: _openQuiz,
        ),
        _Row(
          title: '小精靈吃金幣',
          value: games == null
              ? null
              : '${games.gameSeconds} 秒 · 念一次走 ${games.cellsPerCommand} 格 · ${games.monsterCount == 0 ? '不放小怪獸' : '小怪獸 ${games.monsterCount} 隻'}',
          onTap: () => _openGames(showPacmanSettingsSheet),
        ),
        _Row(
          title: '俄羅斯方塊',
          value: games == null
              ? null
              : '${games.tetrisUnlimited ? '不限時' : '一場 ${games.tetrisMinutes} 分鐘'} · ${_seconds(games.tetrisFallSeconds)} 秒掉一格',
          onTap: () => _openGames(showTetrisSettingsSheet),
        ),
      ]),
      _Group(icon: Icons.auto_awesome, title: '玩AI', rows: [
        _Row(
          title: '使用者的暱稱',
          value: switch (_elderName) {
            null => null,
            '' => '還沒填',
            final name => name,
          },
          onTap: _openAi,
        ),
        _Row(
          title: '寶物題庫',
          value: _treasures == null ? null : '$_treasures 個',
          onTap: _openTreasures,
        ),
      ]),
      if (AlbumQueue.shared.status.value.stuck.toList() case final stuck when stuck.isNotEmpty)
        _Group(icon: Icons.calendar_month, title: '紀錄', rows: [
          _Row(title: '還有 ${_stuckWhat(stuck)}沒存到相簿', value: '再試一次或刪除', onTap: _openStuck),
        ]),
      _Group(icon: Icons.info_outline, title: '關於', rows: [
        _Row(title: '隱私權政策', value: null, onTap: () => unawaited(showPrivacyPolicy(context))),
      ]),
    ];

    return Scaffold(
      backgroundColor: kPageBackground,
      body: SafeArea(
        child: ScrollMoreHint(
          child: LayoutBuilder(builder: (context, box) {
            final twoColumns = box.maxWidth >= 900;
            final header = Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: PillButton.back(onPressed: () => Navigator.maybePop(context)),
                  ),
                ),
                SizedBox(width: 8 * scale),
                Text('設定', style: type.title),
                SizedBox(width: 8 * scale),
                const Expanded(child: SizedBox()),
              ],
            );
            final padding = centeredListPadding(box.maxWidth,
                maxWidth: twoColumns ? 1100 : 760, padding: 20 * scale);
            if (!twoColumns) {
              return ListView(
                padding: padding,
                children: [header, for (final g in groups) g],
              );
            }
            return ListView(
              padding: padding,
              children: [
                header,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Column(children: [groups[0], groups[2]])),
                    SizedBox(width: 24 * scale),
                    Expanded(child: Column(children: [groups[1], ...groups.skip(3)])),
                  ],
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.icon, required this.title, required this.rows});

  final IconData icon;
  final String title;
  final List<_Row> rows;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return Padding(
      padding: EdgeInsets.only(top: 20 * scale),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.only(left: 4 * scale, bottom: 8 * scale),
            child: Row(children: [
              Icon(icon, size: 24 * scale, color: kBrandGreen),
              SizedBox(width: 8 * scale),
              Text(title,
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w900, color: kBrandGreen)),
            ]),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(22 * scale),
              boxShadow: kSoftShadow,
            ),
            child: Column(
              children: [
                for (final (i, row) in rows.indexed) ...[
                  if (i > 0) const Divider(height: 2, thickness: 2, color: kSurfaceMuted),
                  row,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.value, required this.onTap});

  final String title;

  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22 * scale),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 64 * scale),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 18 * scale, vertical: 10 * scale),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800, color: kInk)),
                    if (value != null) ...[
                      const SizedBox(height: 2),
                      Text(value!,
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w700, color: kInkSoft)),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 30 * scale, color: kInkMuted),
            ],
          ),
        ),
      ),
    );
  }
}

String _seconds(double seconds) =>
    seconds == seconds.roundToDouble() ? '${seconds.round()}' : '$seconds';

String _stuckWhat(List<AlbumItem> stuck) => '${stuck.length} 張圖';

class _StuckAlbumDialog extends StatefulWidget {
  const _StuckAlbumDialog();

  @override
  State<_StuckAlbumDialog> createState() => _StuckAlbumDialogState();
}

class _StuckAlbumDialogState extends State<_StuckAlbumDialog> {
  static const _buttonText = TextStyle(fontSize: 20, fontWeight: FontWeight.w800);

  bool _notDeleted = false;

  static bool _isSaving(AlbumStatus status) =>
      status.stuck.any((item) => item.state == AlbumItemState.saving);

  @override
  void initState() {
    super.initState();
    AlbumQueue.shared.status.addListener(_onAlbum);
  }

  @override
  void dispose() {
    AlbumQueue.shared.status.removeListener(_onAlbum);
    super.dispose();
  }

  void _onAlbum() {
    if (_notDeleted && !_isSaving(AlbumQueue.shared.status.value)) {
      setState(() => _notDeleted = false);
    }
  }

  static String _reason(AlbumFailure? failure) => switch (failure) {
        AlbumFailure.noAccess => '還沒允許存到相簿。到設定打開「照片」，回來就會再存。',
        AlbumFailure.noSpace => '手機空間不夠。清出一些空間，再按「再試一次」。',
        _ => '存到相簿時出了問題，可以再試一次。',
      };

  Future<void> _discard(List<AlbumItem> items) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('不要了，刪掉？', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        content: const Text(
          '刪掉後找不回來。活動的紀錄會留著。',
          style: TextStyle(fontSize: 19, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('先不要', style: TextStyle(fontSize: 20)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: kWrongRed),
            child: const Text('刪掉', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    var saving = false;
    for (final item in items) {
      if (await AlbumQueue.shared.discard(item.fileName) == AlbumDiscardResult.saving) {
        saving = true;
      }
    }
    if (saving && mounted && _isSaving(AlbumQueue.shared.status.value)) {
      setState(() => _notDeleted = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final queue = AlbumQueue.shared;
    return ValueListenableBuilder(
      valueListenable: queue.status,
      builder: (context, status, _) {
        final stuck = status.stuck.toList();
        final saving = _isSaving(status);
        final failure = stuck.isEmpty ? null : status.blocked ?? stuck.first.failure;
        return AlertDialog(
          title: Text(
            stuck.isEmpty ? '都存到相簿了' : '還有 ${_stuckWhat(stuck)}沒存到相簿',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          content: SizedBox(
            width: 440,
            child: PhraseText(
              stuck.isEmpty
                  ? '可以到手機的相簿看。'
                  : saving
                      ? (_notDeleted ? '正在存到相簿，存好就不用刪了。' : '正在存到相簿…')
                      : _reason(failure),
              style: const TextStyle(fontSize: 19, height: 1.5),
            ),
          ),
          actions: [
            if (stuck.isNotEmpty) ...[
              TextButton(
                onPressed: saving ? null : () => _discard(stuck),
                style: TextButton.styleFrom(foregroundColor: kWrongRed),
                child: const Text('不要了，刪掉', style: _buttonText),
              ),
              if (failure == AlbumFailure.noAccess)
                const TextButton(
                  onPressed: SystemChannel.openAppSettings,
                  child: Text('到設定開啟', style: _buttonText),
                )
              else
                TextButton(
                  onPressed: saving ? null : queue.drain,
                  child: const Text('再試一次', style: _buttonText),
                ),
            ],
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('關閉', style: _buttonText),
            ),
          ],
        );
      },
    );
  }
}
