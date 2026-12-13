import 'dart:math' as math;

import 'body_move.dart';
import 'motion_thresholds.dart';
import 'move_result.dart';
import 'song_timeline.dart';

class CueProgress {
  const CueProgress({
    required this.achieved,
    required this.holdSeconds,
    required this.clapCount,
  });

  final bool achieved;
  final double holdSeconds;
  final int clapCount;
}

class CueAchievement {
  const CueAchievement({
    required this.personId,
    required this.cueIndex,
    required this.cue,
    required this.songSeconds,
  });

  final int personId;
  final int cueIndex;
  final SongCue cue;
  final double songSeconds;
}

class PersonCueSummary {
  const PersonCueSummary({required this.achieved, required this.total});

  final int achieved;
  final int total;
}

class CueJudgeSnapshot {
  CueJudgeSnapshot._({
    required this.songSeconds,
    required this.currentCue,
    required this.currentCueIndex,
    required Map<int, List<CueProgress>> people,
    required List<CueAchievement> newAchievements,
    required Map<int, PersonCueSummary> summary,
    required this.scoringFinished,
  }) : people = Map.unmodifiable({
         for (final entry in people.entries)
           entry.key: List<CueProgress>.unmodifiable(entry.value),
       }),
       newAchievements = List.unmodifiable(newAchievements),
       summary = Map.unmodifiable(summary);

  final double songSeconds;
  final SongCue? currentCue;
  final int? currentCueIndex;

  final Map<int, List<CueProgress>> people;
  final List<CueAchievement> newAchievements;
  final Map<int, PersonCueSummary> summary;

  final bool scoringFinished;
}

class CueJudge {
  CueJudge({
    required this.timeline,
    this.thresholds = const MotionThresholds(),
  }) {
    if (!thresholds.cueEarlySeconds.isFinite ||
        thresholds.cueEarlySeconds < 0 ||
        !thresholds.cueLateSeconds.isFinite ||
        thresholds.cueLateSeconds < 0 ||
        !thresholds.maxFrameGapSeconds.isFinite ||
        thresholds.maxFrameGapSeconds <= 0) {
      throw ArgumentError('評分容錯需為非負有限秒數，影格間隔需為正有限秒數');
    }
  }

  final SongTimeline timeline;
  final MotionThresholds thresholds;
  final Map<int, _PersonScore> _people = {};
  double? _lastSongSeconds;

  void reset() {
    _people.clear();
    _lastSongSeconds = null;
  }

  void resetPerson(int personId) => _people.remove(personId);

  CueJudgeSnapshot update(
    double songSeconds,
    Map<int, PersonMotionResult> people,
  ) {
    if (!songSeconds.isFinite || songSeconds < 0) {
      throw ArgumentError.value(songSeconds, 'songSeconds', '必須是非負有限秒數');
    }
    if (_lastSongSeconds != null && songSeconds < _lastSongSeconds!) {
      throw ArgumentError('歌曲時間不可倒退；重播或向後跳播前請先 reset()');
    }
    for (final entry in people.entries) {
      if (entry.key < 0 || entry.value.clapCount < 0) {
        throw ArgumentError('人員編號和累計拍手次數必須非負');
      }
    }

    final achievements = <CueAchievement>[];
    for (final entry in people.entries) {
      final personId = entry.key;
      final result = entry.value;
      final score = _people.putIfAbsent(
        personId,
        () => _PersonScore(timeline.cues.length),
      );
      final previous = score.previous;
      final adjacent =
          previous != null &&
          songSeconds - previous.songSeconds <= thresholds.maxFrameGapSeconds;
      final clapDelta =
          previous != null && adjacent && result.clapCount >= previous.clapCount
          ? result.clapCount - previous.clapCount
          : 0;

      for (var index = 0; index < timeline.cues.length; index++) {
        final cue = timeline.cues[index];
        final progress = score.cues[index];
        if (progress.achieved) continue;
        final windowStart = cue.start - thresholds.cueEarlySeconds;
        final windowEnd = cue.end + thresholds.cueLateSeconds;
        final inside = songSeconds >= windowStart && songSeconds <= windowEnd;
        final moveStatus = result.moves[cue.move]?.status;
        switch (cue.kind) {
          case CueKind.once:
            progress.achieved =
                inside &&
                (cue.move == BodyMove.clap
                    ? moveStatus != null &&
                          moveStatus != MoveStatus.unclear &&
                          clapDelta > 0
                    : moveStatus == MoveStatus.achieved);
          case CueKind.hold:
            if (previous != null &&
                adjacent &&
                moveStatus == MoveStatus.achieved &&
                previous.achievedMoves.contains(cue.move)) {
              final from = math.max(previous.songSeconds, windowStart);
              final to = math.min(songSeconds, windowEnd);
              if (to > from) progress.holdSeconds += to - from;
              progress.achieved = progress.holdSeconds >= cue.holdSeconds!;
            }
          case CueKind.count:
            if (inside &&
                moveStatus != null &&
                moveStatus != MoveStatus.unclear) {
              progress.clapCount += clapDelta;
              progress.achieved = progress.clapCount >= cue.count!;
            }
        }
        if (progress.achieved) {
          achievements.add(
            CueAchievement(
              personId: personId,
              cueIndex: index,
              cue: cue,
              songSeconds: songSeconds,
            ),
          );
        }
      }
      score.previous = _PreviousFrame(
        songSeconds: songSeconds,
        clapCount: result.clapCount,
        achievedMoves: {
          for (final move in result.moves.entries)
            if (move.value.status == MoveStatus.achieved) move.key,
        },
      );
    }
    for (final entry in _people.entries) {
      if (!people.containsKey(entry.key)) entry.value.previous = null;
    }
    _lastSongSeconds = songSeconds;

    final currentIndex = timeline.currentCueIndexAt(songSeconds);
    final lastWindowEnd = timeline.cues.fold<double>(
      double.negativeInfinity,
      (end, cue) => math.max(end, cue.end + thresholds.cueLateSeconds),
    );
    return CueJudgeSnapshot._(
      songSeconds: songSeconds,
      currentCueIndex: currentIndex,
      currentCue: currentIndex == null ? null : timeline.cues[currentIndex],
      people: {
        for (final entry in _people.entries)
          entry.key: [for (final cue in entry.value.cues) cue.snapshot()],
      },
      newAchievements: achievements,
      summary: {
        for (final entry in _people.entries)
          entry.key: PersonCueSummary(
            achieved: entry.value.cues.where((cue) => cue.achieved).length,
            total: timeline.cues.length,
          ),
      },
      scoringFinished: songSeconds > lastWindowEnd,
    );
  }
}

class _PersonScore {
  _PersonScore(int cueCount)
    : cues = List.generate(cueCount, (_) => _MutableCueProgress());

  final List<_MutableCueProgress> cues;
  _PreviousFrame? previous;
}

class _MutableCueProgress {
  bool achieved = false;
  double holdSeconds = 0;
  int clapCount = 0;

  CueProgress snapshot() => CueProgress(
    achieved: achieved,
    holdSeconds: holdSeconds,
    clapCount: clapCount,
  );
}

class _PreviousFrame {
  _PreviousFrame({
    required this.songSeconds,
    required this.clapCount,
    required this.achievedMoves,
  });

  final double songSeconds;
  final int clapCount;
  final Set<BodyMove> achievedMoves;
}
