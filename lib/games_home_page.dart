import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'core/debug_log.dart';
import 'core/game_settings.dart';
import 'core/ui/adaptive_layout.dart';
import 'core/ui/fit_page.dart';
import 'core/ui/app_theme.dart';
import 'core/ui/app_type.dart';
import 'core/ui/kit/common_widgets.dart';
import 'core/ui/kit/navigation.dart';
import 'core/ui/pingan_image.dart';
import 'features/angpiau/domain/angpiau_game.dart';
import 'features/angpiau/ui/angpiau_page.dart';
import 'features/angpiau/ui/players_dialog.dart';
import 'features/pacman/data/settings_store.dart';
import 'features/pacman/domain/maze_game.dart';
import 'features/pacman/ui/game_page.dart';
import 'features/pacman/ui/maze_painter.dart';
import 'features/quiz/data/quiz_store.dart';
import 'features/quiz/domain/bank.dart';
import 'features/quiz/ui/home_page.dart';
import 'features/rhythm/ui/song_selection_page.dart';
import 'features/tetris/domain/tetris_game.dart';
import 'features/tetris/ui/tetris_page.dart';
import 'features/tetris/ui/tetris_painter.dart';

class GamesHomePage extends StatefulWidget {
  const GamesHomePage({super.key});

  @override
  State<GamesHomePage> createState() => _GamesHomePageState();
}

class _GamesHomePageState extends State<GamesHomePage> {
  final _store = GameSettingsStore();
  GameSettings? _settings;

  int? _quizRound;

  late final MazeGame _mazeDemo = _buildMazeDemo();
  late final TetrisGame _tetrisDemo = _buildTetrisDemo();

  @override
  void initState() {
    super.initState();
    _reload();
    _loadQuizRound();
  }

  Future<void> _reload() async {
    final settings = await _store.load();
    if (mounted) setState(() => _settings = settings);
  }

  Future<void> _loadQuizRound() async {
    try {
      final count = await QuizStore().peekQuestionsPerRound();
      if (mounted) setState(() => _quizRound = count);
    } catch (error) {
      debugLog('GAMES', '讀不到快問快答每輪題數:$error');
    }
  }

  static MazeGame _buildMazeDemo() {
    final game = MazeGame()..turn(MoveDirection.right);
    for (var i = 0; i < 30; i++) {
      game.update(0.05);
    }
    return game;
  }

  static TetrisGame _buildTetrisDemo() {
    final game = TetrisGame(random: math.Random(5));
    for (final shift in const [-3, 3, 1, -2, 2, 0]) {
      final count = game.pieceCount;
      for (var i = 0; i < shift.abs(); i++) {
        shift < 0 ? game.moveLeft() : game.moveRight();
      }
      for (var guard = 0; game.pieceCount == count && guard < 60; guard++) {
        game.update(game.fallSeconds);
      }
    }
    return game;
  }

  Future<void> _startQuiz() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(appBar: AppBar(), body: const QuizHomePage()),
      ),
    );
  }

  Future<void> _startRhythm() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            SongSelectionPage(showSkeleton: _settings?.showSkeleton ?? true),
      ),
    );
  }

  Future<void> _start() async {
    final settings = _settings;
    if (settings == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => PacmanGamePage(settings: settings)),
    );
  }

  Future<void> _startTetris() async {
    final settings = _settings;
    if (settings == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => TetrisPage(
          fallSeconds: settings.tetrisFallSeconds,
          limitSeconds: settings.tetrisLimitSeconds,
        ),
      ),
    );
  }

  Future<void> _startAngpiau() async {
    final names = await showPlayersDialog(context);
    if (names == null || !mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => AngpiauPage(names: names)),
    );
  }

  static String _durationText(int seconds) {
    if (seconds < 60) return '$seconds 秒';
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    return rest == 0 ? '$minutes 分鐘' : '$minutes 分 $rest 秒';
  }

  List<_GameEntry> _entries() {
    final settings = _settings;
    return [
      _GameEntry(
        background: const Color(0xFFFFF3E6),
        title: '跟著音樂動一動',
        description: '跟著歌舉手拍手',
        time: '約 2 分鐘',
        picture: (height) => _MusicPicture(height: height),
        onTap: _startRhythm,
      ),
      _GameEntry(
        background: const Color(0xFFF3F7F1),
        title: '快問快答',
        description: '看圖片選答案',
        time: '${_quizRound ?? kDefaultQuestionsPerRound} 題',
        picture: (height) => SizedBox.expand(
          child: Image.asset(
            'assets/games/quiz_card.jpg',
            fit: BoxFit.cover,
            cacheWidth: 700,
            excludeFromSemantics: true,
          ),
        ),
        onTap: _startQuiz,
      ),
      _GameEntry(
        background: const Color(0xFFEEF3FC),
        title: '小精靈吃金幣',
        description: '念「怕踏卡啦」走迷宮',
        time: _durationText(
          settings?.gameSeconds ?? const GameSettings().gameSeconds,
        ),
        picture: (height) => SizedBox(
          width: height * 0.88 * _mazeDemo.width / _mazeDemo.height,
          height: height * 0.88,
          child: CustomPaint(
            painter: MazePainter(game: _mazeDemo, mouth: 0.6, pulse: 0.5),
          ),
        ),
        onTap: settings == null ? null : _start,
      ),
      _GameEntry(
        background: const Color(0xFFF7F1FB),
        title: '俄羅斯方塊',
        description: '念「怕踏卡啦」排方塊',
        time: switch ((settings ?? const GameSettings()).tetrisLimitSeconds) {
          final seconds? => _durationText(seconds),
          null => '不限時',
        },
        picture: (height) => Container(
          width: height * 0.88 * _tetrisDemo.columns / _tetrisDemo.rows,
          height: height * 0.88,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: kSoftShadow,
          ),
          child: CustomPaint(painter: TetrisPainter(game: _tetrisDemo)),
        ),
        onTap: settings == null ? null : _startTetris,
      ),
      _GameEntry(
        background: const Color(0xFFFFF6DE),
        title: '尪仔標',
        description: '念「怕踏卡啦」壓尪仔標',
        time: '$kMinPlayers～$kMaxPlayers 人',
        timeIcon: Icons.groups_outlined,
        picture: (height) => _AngpiauPicture(height: height),
        onTap: _startAngpiau,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final layout = ScreenLayout.of(context);
    final scale = layout.scale;
    final tablet = layout.isTablet;
    final scope = AppShellScope.maybeOf(context);
    final familyShown = scope != null && !scope.familyInRail;
    final entries = _entries();

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: tablet
                  ? EdgeInsets.fromLTRB(40 * scale, 30 * scale, 40 * scale, 26 * scale)
                  : const EdgeInsets.fromLTRB(17, 12, 17, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(right: familyShown ? 110 : 0),
                    child: _header(tablet),
                  ),
                  SizedBox(height: (tablet ? 20 : 14) * scale),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => tablet
                          ? _grid(entries, box, layout)
                          : _list(entries, box),
                    ),
                  ),
                ],
              ),
            ),
            const Positioned(top: 4, right: 8, child: FamilySettingsButton()),
          ],
        ),
      ),
    );
  }

  Widget _header(bool tablet) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '小遊戲',
            style: TextStyle(
              fontSize: tablet ? 41 : 33,
              fontWeight: FontWeight.w900,
              color: kInk,
              height: 1.15,
            ),
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            tablet ? '動動身體、動動腦，挑一個來玩' : '動動身體、動動腦',
            style: TextStyle(
              fontSize: tablet ? 20 : 17,
              fontWeight: FontWeight.w700,
              color: kInkSoft,
            ),
          ),
        ),
      ],
    );
  }

  Widget _grid(
    List<_GameEntry> entries,
    BoxConstraints box,
    ScreenLayout layout,
  ) {
    final scale = layout.scale;
    final gap = 17 * scale;
    final textHeight = 146 * scale;
    final columns = layout.isLandscape ? 3 : 2;
    final rows = [
      for (var i = 0; i < entries.length; i += columns)
        entries.sublist(i, math.min(i + columns, entries.length)),
    ];
    final minPicture = (layout.isLandscape ? 123 : 140) * scale;
    final rowHeight = (box.maxHeight - gap * (rows.length - 1)) / rows.length;
    final pictureHeight = (rowHeight - textHeight).clamp(
      minPicture,
      minPicture * 1.45,
    );

    final cardWidth = (box.maxWidth - gap * (columns - 1)) / columns;

    Widget row(List<_GameEntry> items) => SizedBox(
      height: pictureHeight + textHeight,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final (i, entry) in items.indexed) ...[
            if (i > 0) SizedBox(width: gap),
            SizedBox(
              width: cardWidth,
              child: _GameCard.tablet(
                entry: entry,
                pictureHeight: pictureHeight,
                textHeight: textHeight,
              ),
            ),
          ],
        ],
      ),
    );
    return FitPage(
      child: Column(
        children: [
          for (final (i, items) in rows.indexed) ...[
            if (i > 0) SizedBox(height: gap),
            row(items),
          ],
        ],
      ),
    );
  }

  Widget _list(List<_GameEntry> entries, BoxConstraints box) {
    const gap = 11.0;
    final entryCount = entries.length;
    final cardHeight = ((box.maxHeight - gap * (entryCount - 1)) / entryCount).clamp(96.0, 126.0);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
        child: FitPage(
          child: Column(
            children: [
              for (final (i, entry) in entries.indexed) ...[
                if (i > 0) const SizedBox(height: gap),
                _GameCard.phone(entry: entry, height: cardHeight),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GameEntry {
  const _GameEntry({
    required this.background,
    required this.title,
    required this.description,
    required this.time,
    required this.picture,
    required this.onTap,
    this.timeIcon = Icons.schedule,
  });

  final Color background;
  final String title;
  final String description;

  final String time;
  final IconData timeIcon;

  final Widget Function(double height) picture;

  final VoidCallback? onTap;
}

class _GameCard extends StatelessWidget {
  const _GameCard.tablet({
    required this.entry,
    required double pictureHeight,
    required double textHeight,
  }) : _phone = false,
       _pictureHeight = pictureHeight,
       _textHeight = textHeight,
       _height = 0;

  const _GameCard.phone({required this.entry, required double height})
    : _phone = true,
      _pictureHeight = 0,
      _textHeight = 0,
      _height = height;

  final _GameEntry entry;
  final bool _phone;
  final double _pictureHeight;
  final double _textHeight;
  final double _height;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final radius = BorderRadius.circular((_phone ? 21 : 26) * scale);

    Widget picture(double height) => ColoredBox(
      color: entry.background,
      child: ClipRect(child: Center(child: entry.picture(height))),
    );

    final text = Padding(
      padding: _phone
          ? const EdgeInsets.fromLTRB(14, 11, 12, 10)
          : EdgeInsets.fromLTRB(20 * scale, 16 * scale, 20 * scale, 17 * scale),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.5,
        child: _FitBlock(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  entry.title,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: _phone ? 21 : 26,
                    fontWeight: FontWeight.w900,
                    color: kInk,
                    height: 1.2,
                  ),
                ),
              ),
              SizedBox(height: (_phone ? 2 : 4) * scale),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  entry.description,
                  softWrap: false,
                  style: AppType.of(context).caption,
                ),
              ),
              SizedBox(height: (_phone ? 6 : 8) * scale),
              Row(
                children: [
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: InfoChip(
                          entry.time,
                          tone: ChipTone.neutral,
                          icon: entry.timeIcon,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 8 * scale),
                  CircleIcon(
                    Icons.play_arrow_rounded,
                    size: 44 * scale,
                    background: kBrandGreen,
                    color: Colors.white,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    final body = _phone
        ? Row(
            children: [
              SizedBox(width: 117, height: _height, child: picture(_height)),
              Expanded(child: text),
            ],
          )
        : Column(
            children: [
              SizedBox(
                height: _pictureHeight,
                width: double.infinity,
                child: picture(_pictureHeight),
              ),
              SizedBox(height: _textHeight, child: text),
            ],
          );

    return Container(
      height: _phone ? _height : null,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: kSoftShadow,
        color: kSurface,
      ),
      child: Material(
        color: kSurface,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: entry.onTap, child: body),
      ),
    );
  }
}

class _FitBlock extends StatelessWidget {
  const _FitBlock({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topLeft,
      child: SizedBox(width: box.maxWidth, child: child),
    ),
  );
}

class _MusicPicture extends StatelessWidget {
  const _MusicPicture({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: height * 0.12),
            child: Icon(
              Icons.music_note,
              size: height * 0.2,
              color: kPersimmon,
            ),
          ),
          SizedBox(width: height * 0.04),
          PinganImage(look: PinganLook.wave, height: height * 0.92),
          SizedBox(width: height * 0.04),
          Padding(
            padding: EdgeInsets.only(top: height * 0.3),
            child: Icon(
              Icons.music_note,
              size: height * 0.14,
              color: kPersimmon,
            ),
          ),
        ],
      ),
    ),
  );
}

class _AngpiauPicture extends StatelessWidget {
  const _AngpiauPicture({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final size = height * 0.52;
    return ExcludeSemantics(
      child: SizedBox(
        width: size * 2.1,
        height: size * 1.55,
        child: Stack(
          children: [
            Positioned(left: 0, bottom: 0, child: TokenImage(number: 1, size: size)),
            Positioned(right: 0, bottom: size * 0.08, child: TokenImage(number: 6, size: size)),
            Positioned(left: size * 0.55, top: 0, child: TokenImage(number: 4, size: size)),
          ],
        ),
      ),
    );
  }
}
