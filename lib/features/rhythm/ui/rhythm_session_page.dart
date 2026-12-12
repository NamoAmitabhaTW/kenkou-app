import 'package:flutter/material.dart';

import '../../../core/history/activity_record.dart';
import '../../../core/motion/song_timeline.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/motion_session_page.dart';
import '../../../core/ui/phrase_text.dart';
import '../data/song_timeline_repository.dart';
import '../domain/rhythm_song.dart';

enum RhythmSessionResult { changeSong, home }

class RhythmSessionPage extends StatefulWidget {
  const RhythmSessionPage({
    super.key,
    required this.song,
    this.showSkeleton = true,
  });

  final RhythmSong song;
  final bool showSkeleton;

  @override
  State<RhythmSessionPage> createState() => _RhythmSessionPageState();
}

class _RhythmSessionPageState extends State<RhythmSessionPage> {
  late Future<SongTimeline> _timeline;
  int _round = 0;

  @override
  void initState() {
    super.initState();
    _timeline = const SongTimelineRepository().load(widget.song);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SongTimeline>(
      future: _timeline,
      builder: (context, snapshot) {
        final timeline = snapshot.data;
        if (timeline == null) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: snapshot.hasError
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const PhraseText(
                            '歌曲資料暫時讀不到',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: kInk, fontSize: 26),
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: () => setState(() {
                              _timeline = const SongTimelineRepository().load(
                                widget.song,
                              );
                            }),
                            style: kBigButtonStyle,
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('再試一次',
                                  style: TextStyle(fontSize: 24)),
                            ),
                          ),
                        ],
                      ),
                    )
                  : const CircularProgressIndicator(color: kAccentGreen),
            ),
          );
        }
        return MotionSessionPage(
          key: ValueKey(_round),
          timeline: timeline,
          title: widget.song.title,
          introduction: '坐著跟著音樂，慢慢做動作。',
          showSkeleton: widget.showSkeleton,
          activityType: ActivityType.rhythm,
          completionActions: [
            MotionCompletionAction(
              label: '再玩一次',
              onPressed: () => setState(() => _round++),
            ),
            MotionCompletionAction(
              label: '換一首',
              onPressed: () =>
                  Navigator.pop(context, RhythmSessionResult.changeSong),
            ),
            MotionCompletionAction(
              label: '回首頁',
              onPressed: () => Navigator.pop(context, RhythmSessionResult.home),
              secondary: true,
            ),
          ],
        );
      },
    );
  }
}
