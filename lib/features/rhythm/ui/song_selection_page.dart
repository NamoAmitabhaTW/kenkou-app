import 'package:flutter/material.dart';

import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/fit_page.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/phrase_text.dart';
import '../domain/rhythm_song.dart';
import 'rhythm_session_page.dart';

class SongSelectionPage extends StatelessWidget {
  const SongSelectionPage({super.key, this.showSkeleton = true});

  final bool showSkeleton;

  Future<void> _openSong(BuildContext context, RhythmSong song) async {
    final result = await Navigator.push<RhythmSessionResult>(
      context,
      MaterialPageRoute(
        builder: (_) => RhythmSessionPage(song: song, showSkeleton: showSkeleton),
      ),
    );
    if (result == RhythmSessionResult.home && context.mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: HeroLayout(
          gap: 24,
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          header: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '跟著音樂動一動',
                  style: TextStyle(
                    color: kInk,
                    fontSize: 40,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              SizedBox(height: 8),
              PhraseText(
                '選一首，一起動一動',
                textAlign: TextAlign.center,
                style: TextStyle(color: kInkSoft, fontSize: 24),
              ),
            ],
          ),
          actions: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, song) in rhythmSongs.indexed) ...[
                if (i > 0) FitGap(16 * scale),
                _SongButton(
                  song: song,
                  onPressed: () => _openSong(context, song),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SongButton extends StatelessWidget {
  const _SongButton({required this.song, required this.onPressed});

  final RhythmSong song;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: kBigButtonStyle.copyWith(
      minimumSize: WidgetStatePropertyAll(
        Size.fromHeight(104 * ScreenLayout.of(context).scale),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            song.title,
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 6),
        PhraseText(
          song.movements,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            height: 1.35,
          ),
        ),
      ],
    ),
  );
}
