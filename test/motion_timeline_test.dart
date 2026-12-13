import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/body_move.dart';
import 'package:futuremode2026/core/motion/cue_judge.dart';
import 'package:futuremode2026/core/motion/motion_thresholds.dart';
import 'package:futuremode2026/core/motion/move_result.dart';
import 'package:futuremode2026/core/motion/song_timeline.dart';

Map<String, Object?> songMap(List<Map<String, Object?>> cues) => {
  'id': 'move1',
  'title': '動一動①',
  'audio': 'assets/music/move1.mp3',
  'cues': cues,
};

Map<String, Object?> cueMap({
  String move = 'raiseLeft',
  num start = 1,
  num end = 2,
  String kind = 'once',
}) => {'move': move, 'start': start, 'end': end, 'kind': kind};

SongTimeline timeline(List<SongCue> cues) =>
    SongTimeline(id: 'test', title: '測試', audio: 'test.mp3', cues: cues);

PersonMotionResult person({
  BodyMove move = BodyMove.raiseLeft,
  MoveStatus status = MoveStatus.achieved,
  int claps = 0,
}) => PersonMotionResult(
  moves: {move: MoveResult(status: status, progress: 1)},
  clapCount: claps,
);

CueJudge singleJudge({
  CueKind kind = CueKind.once,
  BodyMove move = BodyMove.raiseLeft,
  double start = 1,
  double end = 2,
  double? holdSeconds,
  int? count,
  MotionThresholds thresholds = const MotionThresholds(),
}) => CueJudge(
  timeline: timeline([
    SongCue(
      move: move,
      start: start,
      end: end,
      kind: kind,
      holdSeconds: holdSeconds,
      count: count,
    ),
  ]),
  thresholds: thresholds,
);

void main() {
  group('SongTimeline 解析', () {
    test('提示可覆寫顯示文字，未提供或 null 時沿用動作名稱', () {
      final song = SongTimeline.fromMap(
        songMap([
          {...cueMap(), 'text': '慢慢把左手舉高'},
          cueMap(move: 'raiseRight', start: 3, end: 4),
          {...cueMap(move: 'headUp', start: 5, end: 6), 'text': null},
        ]),
      );
      expect(song.cues[0].text, '慢慢把左手舉高');
      expect(song.cues[0].displayText, '慢慢把左手舉高');
      expect(song.cues[1].text, isNull);
      expect(song.cues[1].displayText, BodyMove.raiseRight.label);
      expect(song.cues[2].displayText, BodyMove.headUp.label);
    });

    test('接受三種提示、整數秒數和已排序的重疊提示', () {
      final song = SongTimeline.fromMap(
        songMap([
          cueMap(),
          {...cueMap(move: 'headUp', kind: 'hold'), 'holdSeconds': 0.5},
          {
            ...cueMap(move: 'clap', start: 4, end: 6, kind: 'count'),
            'count': 2,
          },
        ]),
      );
      expect(song.id, 'move1');
      expect(song.title, '動一動①');
      expect(song.audio, 'assets/music/move1.mp3');
      expect(song.cues.map((cue) => cue.kind), CueKind.values);
      expect(song.cues[1].holdSeconds, 0.5);
      expect(song.cues[2].count, 2);
      expect(() => song.cues.clear(), throwsUnsupportedError);
    });

    test('顯示使用名義區間，重疊時採最晚開始者', () {
      final song = SongTimeline.fromMap(
        songMap([
          cueMap(start: 1, end: 5),
          cueMap(move: 'raiseRight', start: 2, end: 3),
        ]),
      );
      expect(song.currentCueAt(0.7), isNull);
      expect(song.currentCueIndexAt(1), 0);
      expect(song.currentCueIndexAt(2), 1);
      expect(song.currentCueIndexAt(3), 1);
      expect(song.currentCueIndexAt(4), 0);
      expect(song.currentCueIndexAt(5), 0);
      expect(song.currentCueAt(5.1), isNull);
    });

    test('不偷偷重排範例中的逆序 cue，錯誤指出索引與 start', () {
      expect(
        () => SongTimeline.fromMap(
          songMap([
            cueMap(start: 12, end: 16),
            {
              ...cueMap(move: 'clap', start: 40, end: 46, kind: 'count'),
              'count': 2,
            },
            {
              ...cueMap(move: 'headUp', start: 8, end: 14, kind: 'hold'),
              'holdSeconds': 2,
            },
          ]),
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            '錯誤位置',
            contains('cues[2].start'),
          ),
        ),
      );
    });

    for (final invalid in <String, Map<String, Object?>>{
      '動作不認得': cueMap(move: 'jump'),
      '種類不認得': cueMap(kind: 'repeat'),
      '起訖相同': cueMap(start: 2),
      '起訖倒置': cueMap(start: 3),
      '負的起點': cueMap(start: -1),
      '無限秒數': cueMap(end: double.infinity),
      'NaN 秒數': cueMap(start: double.nan),
      '秒數字串': {...cueMap(), 'start': '1'},
      'hold 缺秒數': cueMap(kind: 'hold'),
      'hold 非正秒數': {...cueMap(kind: 'hold'), 'holdSeconds': 0},
      'hold NaN 秒數': {...cueMap(kind: 'hold'), 'holdSeconds': double.nan},
      'count 缺次數': cueMap(move: 'clap', kind: 'count'),
      'count 非整數': {...cueMap(move: 'clap', kind: 'count'), 'count': 1.5},
      'count 非正次數': {...cueMap(move: 'clap', kind: 'count'), 'count': 0},
      'count 非拍手': {...cueMap(kind: 'count'), 'count': 2},
      '顯示文字不是字串': {...cueMap(), 'text': 123},
      '顯示文字空白': {...cueMap(), 'text': '  '},
    }.entries) {
      test('拒絕${invalid.key}', () {
        expect(
          () => SongTimeline.fromMap(songMap([invalid.value])),
          throwsA(isA<FormatException>()),
        );
      });
    }

    test('拒絕缺少歌曲欄位、非陣列 cues 和非物件 cue', () {
      for (final map in <Map<String, Object?>>[
        {},
        {...songMap([]), 'title': ' '},
        {...songMap([]), 'cues': 'wrong'},
        {
          ...songMap([]),
          'cues': [3],
        },
        {
          ...songMap([]),
          'cues': [
            {0: 'wrong'},
          ],
        },
      ]) {
        expect(() => SongTimeline.fromMap(map), throwsFormatException);
      }
    });

    test('直接建構也會檢查資料，並複製輸入清單', () {
      final cues = <SongCue>[];
      final song = timeline(cues);
      cues.add(
        SongCue(move: BodyMove.headUp, start: 1, end: 2, kind: CueKind.once),
      );
      expect(song.cues, isEmpty);
      expect(
        () => SongCue(
          move: BodyMove.headUp,
          start: 1,
          end: 1,
          kind: CueKind.once,
        ),
        throwsArgumentError,
      );
      expect(
        () => SongCue(
          move: BodyMove.headUp,
          start: 1,
          end: 2,
          kind: CueKind.once,
          text: ' ',
        ),
        throwsArgumentError,
      );
    });
  });

  group('CueJudge once', () {
    test('容錯兩端都包含，外側不算', () {
      for (final entry in <double, bool>{
        0.699: false,
        0.7: true,
        3: true,
        3.001: false,
      }.entries) {
        final snapshot = singleJudge().update(entry.key, {0: person()});
        expect(
          snapshot.people[0]!.single.achieved,
          entry.value,
          reason: '歌曲秒數 ${entry.key}',
        );
      }
    });

    test('還沒做到、看不清楚或缺少動作都不算', () {
      final judge = singleJudge();
      expect(
        judge.update(1, {
          0: person(status: MoveStatus.notAchieved),
        }).newAchievements,
        isEmpty,
      );
      expect(
        judge.update(1.1, {
          0: person(status: MoveStatus.unclear),
        }).newAchievements,
        isEmpty,
      );
      expect(
        judge.update(1.2, {
          0: person(move: BodyMove.raiseRight),
        }).newAchievements,
        isEmpty,
      );
    });

    test('每人獨立評分，達成事件只回報一格，離鏡仍保留總結', () {
      final judge = singleJudge();
      final first = judge.update(1, {
        0: person(),
        1: person(status: MoveStatus.notAchieved),
      });
      expect(first.currentCueIndex, 0);
      expect(first.currentCue?.move, BodyMove.raiseLeft);
      expect(first.newAchievements.single.personId, 0);
      expect(first.newAchievements.single.cueIndex, 0);
      expect(first.newAchievements.single.songSeconds, 1);
      final second = judge.update(1.1, {0: person(), 1: person()});
      expect(second.newAchievements.single.personId, 1);
      expect(
        judge.update(1.2, {0: person(), 1: person()}).newAchievements,
        isEmpty,
      );
      final end = judge.update(4, {});
      expect(end.currentCue, isNull);
      expect(end.scoringFinished, isTrue);
      expect(end.summary[0]!.achieved, 1);
      expect(end.summary[1]!.total, 1);
      expect(first.people[1]!.single.achieved, isFalse);
      expect(() => first.people.clear(), throwsUnsupportedError);
      expect(() => first.people[0]!.clear(), throwsUnsupportedError);
      expect(() => first.newAchievements.clear(), throwsUnsupportedError);
      expect(() => first.summary.clear(), throwsUnsupportedError);
    });

    test('重疊提示各自打勾，晚結束的早期 cue 決定評分完成時間', () {
      final judge = CueJudge(
        timeline: timeline([
          SongCue(
            move: BodyMove.raiseLeft,
            start: 1,
            end: 8,
            kind: CueKind.once,
          ),
          SongCue(
            move: BodyMove.raiseLeft,
            start: 2,
            end: 3,
            kind: CueKind.once,
          ),
        ]),
      );
      expect(judge.update(2, {0: person()}).newAchievements.length, 2);
      expect(judge.update(9, {}).scoringFinished, isFalse);
      expect(judge.update(9.1, {}).scoringFinished, isTrue);
    });

    test('拍手 once 初始合掌但沒有開合計次時不得分', () {
      final judge = singleJudge(move: BodyMove.clap);
      judge.update(1, {0: person(move: BodyMove.clap)});
      final snapshot = judge.update(1.2, {0: person(move: BodyMove.clap)});

      expect(snapshot.people[0]!.single.achieved, isFalse);
      expect(snapshot.newAchievements, isEmpty);
    });

    test('拍手 once 中途入場已有累計次數也不得分', () {
      final judge = singleJudge(move: BodyMove.clap);
      final snapshot = judge.update(1, {
        0: person(move: BodyMove.clap, claps: 8),
      });

      expect(snapshot.people[0]!.single.achieved, isFalse);
      expect(snapshot.newAchievements, isEmpty);
    });

    test('拍手 once 新增一次拍手即得分，不等待合掌姿態防抖', () {
      final judge = singleJudge(move: BodyMove.clap);
      judge.update(1, {0: person(move: BodyMove.clap, claps: 8)});
      final snapshot = judge.update(1.1, {
        0: person(
          move: BodyMove.clap,
          status: MoveStatus.notAchieved,
          claps: 9,
        ),
      });

      expect(snapshot.people[0]!.single.achieved, isTrue);
      expect(snapshot.newAchievements.single.cue.move, BodyMove.clap);
    });
  });

  group('CueJudge hold', () {
    test('首次達標不預送時間，只有相鄰可見且做到的兩格才累計', () {
      final judge = singleJudge(kind: CueKind.hold, holdSeconds: 0.5);
      expect(judge.update(1, {0: person()}).people[0]!.single.holdSeconds, 0);
      final half = judge.update(1.25, {0: person()});
      expect(half.people[0]!.single.holdSeconds, 0.25);
      expect(half.newAchievements, isEmpty);
      final achieved = judge.update(1.5, {0: person()});
      expect(achieved.people[0]!.single.holdSeconds, 0.5);
      expect(achieved.newAchievements.length, 1);
      expect(judge.update(1.75, {0: person()}).newAchievements, isEmpty);
    });

    test('中斷不清掉既有累積，但看不清楚和沒做到的區間不算', () {
      final judge = singleJudge(kind: CueKind.hold, holdSeconds: 0.5);
      judge.update(1, {0: person()});
      judge.update(1.25, {0: person()});
      judge.update(1.5, {0: person(status: MoveStatus.unclear)});
      judge.update(1.75, {0: person()});
      judge.update(2, {0: person(status: MoveStatus.notAchieved)});
      final resumed = judge.update(2.25, {0: person()});
      expect(resumed.people[0]!.single.holdSeconds, 0.25);
      expect(resumed.newAchievements, isEmpty);
      expect(judge.update(2.5, {0: person()}).newAchievements.length, 1);
    });

    test('人員不見或超過最大影格間隔，不累積缺席時間', () {
      final judge = singleJudge(
        kind: CueKind.hold,
        holdSeconds: 0.5,
        thresholds: const MotionThresholds(maxFrameGapSeconds: 0.25),
      );
      judge.update(1, {0: person()});
      judge.update(1.125, {});
      judge.update(1.25, {0: person()});
      expect(
        judge.update(1.75, {0: person()}).people[0]!.single.holdSeconds,
        0,
      );
      expect(
        judge.update(2, {0: person()}).people[0]!.single.holdSeconds,
        0.25,
      );
    });

    test('累計只取相鄰兩格與容錯視窗的交集，包含末端', () {
      const thresholds = MotionThresholds(cueEarlySeconds: 0.25);
      final early = singleJudge(
        kind: CueKind.hold,
        holdSeconds: 0.25,
        thresholds: thresholds,
      );
      early.update(0.5, {0: person()});
      expect(
        early.update(0.75, {0: person()}).people[0]!.single.holdSeconds,
        0,
      );
      expect(early.update(1, {0: person()}).newAchievements.length, 1);
      final late = singleJudge(kind: CueKind.hold, holdSeconds: 0.25);
      late.update(2.75, {0: person()});
      expect(late.update(3, {0: person()}).newAchievements.length, 1);
      final crossing = singleJudge(kind: CueKind.hold, holdSeconds: 0.25);
      crossing.update(2.875, {0: person()});
      final result = crossing.update(3.125, {0: person()});
      expect(result.people[0]!.single.holdSeconds, 0.125);
      expect(result.newAchievements, isEmpty);
    });
  });

  group('CueJudge count', () {
    test('採拍手增加量，不帶入入場前舊次數，也不等待 achieved 防抖', () {
      final judge = singleJudge(
        kind: CueKind.count,
        move: BodyMove.clap,
        count: 2,
      );
      final first = judge.update(0.5, {
        0: person(move: BodyMove.clap, claps: 8),
      });
      expect(first.people[0]!.single.clapCount, 0);
      final one = judge.update(0.7, {
        0: person(
          move: BodyMove.clap,
          status: MoveStatus.notAchieved,
          claps: 9,
        ),
      });
      expect(one.people[0]!.single.clapCount, 1);
      expect(one.newAchievements, isEmpty);
      expect(
        judge
            .update(0.8, {0: person(move: BodyMove.clap, claps: 9)})
            .people[0]!
            .single
            .clapCount,
        1,
      );
      final two = judge.update(1, {0: person(move: BodyMove.clap, claps: 10)});
      expect(two.people[0]!.single.clapCount, 2);
      expect(two.newAchievements.length, 1);
    });

    test('count 視窗末端包含，超過末端的增加量不算', () {
      for (final seconds in [3.0, 3.001]) {
        final judge = singleJudge(
          kind: CueKind.count,
          move: BodyMove.clap,
          count: 1,
        );
        judge.update(2.9, {0: person(move: BodyMove.clap)});
        expect(
          judge
              .update(seconds, {0: person(move: BodyMove.clap, claps: 1)})
              .people[0]!
              .single
              .achieved,
          seconds == 3,
        );
      }
    });

    test('中途加入、離鏡回來、漏格、計數器歸零都重新建立拍手基準', () {
      final judge = singleJudge(
        kind: CueKind.count,
        move: BodyMove.clap,
        count: 2,
        thresholds: const MotionThresholds(maxFrameGapSeconds: 0.25),
      );
      judge.update(1, {0: person(move: BodyMove.clap, claps: 20)});
      judge.update(1.1, {});
      judge.update(1.2, {0: person(move: BodyMove.clap, claps: 22)});
      judge.update(1.6, {0: person(move: BodyMove.clap, claps: 23)});
      judge.update(1.7, {0: person(move: BodyMove.clap, claps: 0)});
      expect(
        judge
            .update(1.8, {0: person(move: BodyMove.clap, claps: 1)})
            .people[0]!
            .single
            .clapCount,
        1,
      );
      final achieved = judge.update(1.9, {
        0: person(move: BodyMove.clap, claps: 2),
      });
      expect(achieved.newAchievements.length, 1);
    });

    test('看不清楚或缺少拍手動作時，不採計也不延後灌入次數', () {
      final judge = singleJudge(
        kind: CueKind.count,
        move: BodyMove.clap,
        count: 1,
      );
      judge.update(1, {0: person(move: BodyMove.clap)});
      judge.update(1.1, {
        0: person(move: BodyMove.clap, status: MoveStatus.unclear, claps: 1),
      });
      judge.update(1.2, {0: person(claps: 2)});
      expect(
        judge
            .update(1.3, {0: person(move: BodyMove.clap, claps: 2)})
            .people[0]!
            .single
            .clapCount,
        0,
      );
    });

    test('不同 cue 不會帶入前一 cue 的累計拍手次數', () {
      final judge = CueJudge(
        thresholds: const MotionThresholds(
          cueEarlySeconds: 0,
          cueLateSeconds: 0,
        ),
        timeline: timeline([
          SongCue(
            move: BodyMove.clap,
            start: 1,
            end: 2,
            kind: CueKind.count,
            count: 1,
          ),
          SongCue(
            move: BodyMove.clap,
            start: 3,
            end: 4,
            kind: CueKind.count,
            count: 1,
          ),
        ]),
      );
      judge.update(1, {0: person(move: BodyMove.clap)});
      judge.update(1.1, {0: person(move: BodyMove.clap, claps: 1)});
      final second = judge.update(3, {
        0: person(move: BodyMove.clap, claps: 1),
      });
      expect(second.people[0]![1].clapCount, 0);
      expect(
        judge
            .update(3.1, {0: person(move: BodyMove.clap, claps: 2)})
            .summary[0]!
            .achieved,
        2,
      );
    });
  });

  group('CueJudge 生命週期', () {
    test('拒絕倒退、負數和非有限時間；reset 後可以重播', () {
      final judge = singleJudge();
      judge.update(1, {0: person()});
      for (final time in [0.9, -1.0, double.nan, double.infinity]) {
        expect(() => judge.update(time, {0: person()}), throwsArgumentError);
      }
      expect(judge.update(1.1, {0: person()}).newAchievements, isEmpty);
      judge.reset();
      expect(judge.update(0, {}).summary, isEmpty);
      expect(judge.update(1, {0: person()}).newAchievements.length, 1);
    });

    test('暫停時重複相同秒數不會累積 hold', () {
      final judge = singleJudge(kind: CueKind.hold, holdSeconds: 0.5);
      for (var frame = 0; frame < 20; frame++) {
        expect(judge.update(1, {0: person()}).people[0]!.single.holdSeconds, 0);
      }
    });

    test('resetPerson 清除被重新分配編號的舊人分數', () {
      final judge = singleJudge();
      judge.update(1, {0: person(), 1: person()});
      judge.resetPerson(0);
      final result = judge.update(1.1, {
        0: person(status: MoveStatus.notAchieved),
      });
      expect(result.summary[0]!.achieved, 0);
      expect(result.summary[1]!.achieved, 1);
    });

    test('空時間軸可立即取得零分總結', () {
      final snapshot = CueJudge(
        timeline: timeline([]),
      ).update(0, {0: person()});
      expect(snapshot.currentCue, isNull);
      expect(snapshot.summary[0]!.total, 0);
      expect(snapshot.scoringFinished, isTrue);
    });
  });
}
