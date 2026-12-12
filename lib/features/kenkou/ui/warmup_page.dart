import 'package:flutter/material.dart';

import '../../../core/history/activity_record.dart';
import '../../../core/motion/song_timeline.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/motion_session_page.dart';
import '../../../core/ui/phrase_text.dart';
import '../data/warmup_timeline.dart';

class WarmupPage extends StatefulWidget {
  const WarmupPage({super.key, this.showSkeleton = true});

  final bool showSkeleton;

  @override
  State<WarmupPage> createState() => _WarmupPageState();
}

class _WarmupPageState extends State<WarmupPage> {
  late Future<SongTimeline> _timeline;

  @override
  void initState() {
    super.initState();
    _timeline = loadWarmupTimeline();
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
                            '暖身資料暫時讀不到',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: kInk, fontSize: 26),
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: () => setState(() {
                              _timeline = loadWarmupTimeline();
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
          timeline: timeline,
          title: '暖身動作',
          introduction: '先放鬆肩膀和脖子，再一起做健口操。',
          isWarmup: true,
          showSkeleton: widget.showSkeleton,
          activityType: ActivityType.warmup,
          completionActions: [
            MotionCompletionAction(
              label: '接著做健口操',
              onPressed: () => Navigator.pop(context, true),
            ),
            MotionCompletionAction(
              label: '回首頁',
              onPressed: () => Navigator.pop(context, false),
              secondary: true,
            ),
          ],
        );
      },
    );
  }
}
