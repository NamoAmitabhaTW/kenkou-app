import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/history/activity_details.dart';
import 'package:futuremode2026/core/history/activity_record.dart';
import 'package:futuremode2026/core/history/week_summary.dart';
import 'package:futuremode2026/features/records/domain/record_text.dart';

ActivityRecord rec(
  ActivityType type, {
  DateTime? at,
  Duration duration = Duration.zero,
  bool finished = true,
  int done = 0,
  int total = 0,
  Map<String, Object?> details = const {},
}) {
  final wall = at ?? DateTime.utc(2026, 10, 22, 15, 20);
  const offset = Duration(hours: 8);
  final startedAt = wall.subtract(offset);
  return ActivityRecord(
    id: ActivityRecord.idFor(type, startedAt),
    type: type,
    startedAt: startedAt,
    utcOffset: offset,
    duration: duration,
    finished: finished,
    done: done,
    total: total,
    details: details,
  );
}

void main() {
  final today = DateTime.utc(2026, 10, 22);

  group('details 的欄位', () {
    test('型別不對當作沒有', () {
      const details = {
        'a': 3,
        'b': 2.6,
        'c': '5',
        'd': '  小狗 ',
        'e': '   ',
        'f': ['茶壺', 3, ' ', ' 老照片'],
        'g': 'not a list',
      };
      expect(ActivityDetails.intOf(details, 'a'), 3);
      expect(ActivityDetails.intOf(details, 'b'), 3);
      expect(ActivityDetails.intOf(details, 'c'), isNull);
      expect(ActivityDetails.intOf(details, 'missing'), isNull);
      expect(ActivityDetails.textOf(details, 'd'), '小狗');
      expect(ActivityDetails.textOf(details, 'e'), isNull);
      expect(ActivityDetails.textOf(details, 'a'), isNull);
      expect(ActivityDetails.textsOf(details, 'f'), ['茶壺', '老照片']);
      expect(ActivityDetails.textsOf(details, 'g'), isEmpty);
    });

    test('健口操每一段:存成 JSON 再讀回來一樣;壞掉的那一段跳過', () {
      const stages = [StageResult('嘴唇臉頰', 4, 4), StageResult('發音', 3, 8)];
      final stored =
          jsonDecode(
                jsonEncode({
                  ActivityDetails.stages: [for (final stage in stages) stage.toJson()],
                }),
              )
              as Map<String, Object?>;
      expect(ActivityDetails.stagesOf(stored), stages);
      expect(stages.first.complete, isTrue);
      expect(stages.last.complete, isFalse);

      final broken = {
        ActivityDetails.stages: [
          {'name': '按摩', 'done': 2, 'total': 3},
          {'name': '', 'done': 1, 'total': 1},
          {'name': '吞嚥', 'done': '1', 'total': 2},
          'oops',
          null,
        ],
      };
      expect(ActivityDetails.stagesOf(broken), [const StageResult('按摩', 2, 3)]);
      expect(
        ActivityDetails.stagesOf({
          ActivityDetails.stages: [4, 8, 3, 5, 4],
        }),
        isEmpty,
        reason: '只有數字、沒有段名的舊寫法不畫',
      );
      expect(const StageResult('舌頭', 0, 0).complete, isFalse);
    });
  });

  group('名稱', () {
    test('動一動寫歌名,其他寫活動名稱', () {
      expect(RecordText.title(rec(ActivityType.rhythm, details: {'title': '動一動①'})), '動一動①');
      expect(RecordText.title(rec(ActivityType.rhythm)), '跟著音樂動一動');
      expect(RecordText.title(rec(ActivityType.warmup, details: {'title': '暖身動作'})), '暖身');
      expect(RecordText.title(rec(ActivityType.kenkou)), '健口操');
    });
  });

  group('清單上的一行', () {
    const nine = Duration(minutes: 9);

    test('健口操:全部做完寫完成;有跳過寫跳過幾個;都寫幾分鐘', () {
      expect(
        RecordText.summary(rec(ActivityType.kenkou, done: 24, total: 24, duration: nine)),
        '完成 24 個動作 · 9 分鐘',
      );
      expect(
        RecordText.summary(
          rec(ActivityType.kenkou, done: 22, total: 24, duration: nine, details: {'skipped': 2}),
        ),
        '做了 22 個動作，跳過 2 個 · 9 分鐘',
      );
      expect(
        RecordText.summary(
          rec(ActivityType.kenkou, finished: false, done: 10, total: 24, duration: nine),
        ),
        '做了 10 個動作 · 9 分鐘',
      );
    });

    test('成績都是 0 的:不寫 0', () {
      expect(RecordText.summary(rec(ActivityType.kenkou, duration: nine)), '9 分鐘');
      expect(RecordText.summary(rec(ActivityType.quiz)), '');
      expect(RecordText.summary(rec(ActivityType.warmup, duration: nine)), '9 分鐘');
    });

    test('暖身、動一動:做到幾個', () {
      expect(
        RecordText.summary(
          rec(ActivityType.warmup, done: 6, total: 8, duration: const Duration(minutes: 3)),
        ),
        '做到 6 個動作 · 3 分鐘',
      );
      expect(
        RecordText.summary(rec(ActivityType.rhythm, done: 7, total: 20, duration: nine)),
        '做到 7 個動作 · 9 分鐘',
      );
    });

    test('快問快答:答對幾題;中途結束寫答了幾題;不寫時間', () {
      expect(
        RecordText.summary(rec(ActivityType.quiz, done: 4, total: 5, duration: nine)),
        '答對 4 / 5 題',
      );
      expect(
        RecordText.summary(
          rec(ActivityType.quiz, finished: false, done: 2, total: 5, details: {'answered': 3}),
        ),
        '答了 3 題，答對 2 題',
      );
    });

    test('遊戲:分數加金幣、消掉的列;不寫時間', () {
      expect(
        RecordText.summary(
          rec(
            ActivityType.pacman,
            done: 130,
            details: {'coins': 13, 'cleared': false},
            duration: nine,
          ),
        ),
        '130 分 · 吃到 13 顆金幣',
      );
      expect(
        RecordText.summary(rec(ActivityType.tetris, done: 1200, details: {'lines': 5})),
        '1200 分 · 消掉 5 列',
      );
      expect(
        RecordText.summary(rec(ActivityType.pacman, done: 40, details: {'coins': 'x'})),
        '40 分',
        reason: '欄位型別不對就不寫,不會出錯',
      );
    });

    test('玩AI:寫做了什麼,沒畫完、沒找到也不說沒有', () {
      const eight = Duration(minutes: 8);
      expect(
        RecordText.summary(
          rec(ActivityType.aiDraw, done: 1, total: 1, duration: eight, details: {'title': '小狗'}),
        ),
        '畫了「小狗」 · 8 分鐘',
      );
      String summary(ActivityType type, {int done = 0, int total = 0, Map<String, Object?>? details}) =>
          RecordText.summary(
            rec(type, done: done, total: total, duration: eight, details: details ?? const {}),
          );
      expect(summary(ActivityType.aiDraw, done: 1, total: 1), '畫了一張圖 · 8 分鐘');
      expect(summary(ActivityType.aiDraw, total: 1), '和平安一起聊 · 8 分鐘');
      expect(
        summary(ActivityType.aiMemory, done: 1, details: {'title': '去淡水'}),
        '做了卡片「去淡水」 · 8 分鐘',
      );
      expect(summary(ActivityType.aiMemory), '一起看照片、聊往事 · 8 分鐘');
      expect(summary(ActivityType.aiTreasure, done: 1, total: 2), '找到 1 / 2 個寶物 · 8 分鐘');
      expect(summary(ActivityType.aiTreasure, total: 2), '一起找寶物 · 8 分鐘');
    });
  });

  group('單次紀錄的大數字與小標籤', () {
    test('大數字', () {
      expect(RecordText.highlight(rec(ActivityType.kenkou, done: 24, total: 24)), (
        lead: '',
        value: '24',
        tail: '/ 24 個動作',
      ));
      expect(RecordText.highlight(rec(ActivityType.kenkou, done: 22, total: 24)), (
        lead: '做了',
        value: '22',
        tail: '個動作',
      ));
      expect(RecordText.highlight(rec(ActivityType.quiz, done: 4, total: 5)), (
        lead: '答對',
        value: '4',
        tail: '/ 5 題',
      ));
      expect(RecordText.highlight(rec(ActivityType.quiz, finished: false, done: 2, total: 5)), (
        lead: '答對',
        value: '2',
        tail: '題',
      ));
      expect(RecordText.highlight(rec(ActivityType.tetris, done: 1200)), (
        lead: '',
        value: '1200',
        tail: '分',
      ));
      expect(RecordText.highlight(rec(ActivityType.aiTreasure, done: 1, total: 2)), (
        lead: '找到',
        value: '1',
        tail: '/ 2 個寶物',
      ));
      expect(RecordText.highlight(rec(ActivityType.kenkou)), isNull, reason: '不知道成績');
      expect(RecordText.highlight(rec(ActivityType.aiDraw, done: 1, total: 1)), isNull);
      expect(RecordText.highlight(rec(ActivityType.aiTreasure, total: 2)), isNull);
    });

    test('小標籤', () {
      expect(
        RecordText.notes(rec(ActivityType.kenkou, done: 22, total: 24, details: {'skipped': 2})),
        ['跳過 2 個'],
      );
      expect(RecordText.notes(rec(ActivityType.kenkou, done: 24, total: 24)), isEmpty);
      expect(
        RecordText.notes(
          rec(ActivityType.pacman, done: 130, details: {'coins': 13, 'cleared': true}),
        ),
        ['吃到 13 顆金幣', '金幣全部吃完'],
      );
      expect(
        RecordText.notes(
          rec(ActivityType.quiz, finished: false, done: 2, total: 5, details: {'answered': 3}),
        ),
        ['答了 3 題'],
      );
      expect(
        RecordText.notes(
          rec(
            ActivityType.aiTreasure,
            done: 2,
            total: 2,
            details: {
              'found': ['茶壺', '老照片'],
            },
          ),
        ),
        ['茶壺', '老照片'],
      );
      expect(RecordText.notes(rec(ActivityType.aiTreasure, total: 2)), ['一起找寶物']);
      expect(RecordText.notes(rec(ActivityType.aiDraw, details: {'title': '小狗'})), ['畫了「小狗」']);
    });
  });

  group('時間與日期', () {
    test('幾分鐘、做了多久', () {
      expect(RecordText.minutes(const Duration(seconds: 25)), '不到 1 分鐘');
      expect(RecordText.minutes(const Duration(seconds: 89)), '1 分鐘');
      expect(RecordText.minutes(const Duration(minutes: 9, seconds: 40)), '10 分鐘');
      expect(RecordText.length(Duration.zero), '1 秒');
      expect(RecordText.length(const Duration(seconds: 40)), '40 秒');
      expect(RecordText.length(const Duration(minutes: 9, seconds: 40)), '9 分 40 秒');
      expect(RecordText.length(const Duration(minutes: 9)), '9 分鐘');
      expect(RecordText.length(const Duration(minutes: 65)), '1 小時 5 分');
      expect(RecordText.length(const Duration(hours: 1)), '1 小時');
    });

    test('當時當地的時間', () {
      String at(int hour, int minute) => RecordText.clock(DateTime(2026, 10, 22, hour, minute));
      expect(at(0, 30), '凌晨 12:30');
      expect(at(9, 40), '上午 9:40');
      expect(at(12, 5), '中午 12:05');
      expect(at(15, 20), '下午 3:20');
      expect(at(20, 5), '晚上 8:05');
      expect(RecordText.time(rec(ActivityType.kenkou)), '下午 3:20');
    });

    test('日期:今天、昨天、其他日子;不是今年寫年份', () {
      expect(RecordText.date(DateTime.utc(2026, 10, 20), today), '10 月 20 日（二）');
      expect(RecordText.date(DateTime.utc(2025, 10, 20), today), '2025 年 10 月 20 日（一）');
      expect(RecordText.dayHeading(today, today), '今天　10 月 22 日（四）');
      expect(RecordText.dayHeading(DateTime.utc(2026, 10, 21), today), '昨天　10 月 21 日（三）');
      expect(RecordText.dayHeading(DateTime.utc(2026, 10, 20), today), '10 月 20 日（二）');
    });

    test('這一週、這個月', () {
      final week = WeekSummary.of(today, const []);
      expect(RecordText.weekRange(week), '10 月 19 日～25 日');
      expect(
        RecordText.weekRange(WeekSummary.of(DateTime.utc(2026, 10, 28), const [])),
        '10 月 26 日～11 月 1 日',
      );
      expect(RecordText.weekMessage(0), '這週還沒開始，今天一起動一動吧！');
      expect(RecordText.weekMessage(3), '這週動了 3 天，很棒！');
      expect(RecordText.weekMessage(7), '這週天天都有動，太厲害了！');
      expect(RecordText.monthTitle(DateTime.utc(2026, 10)), '2026 年 10 月');
      expect(RecordText.monthMessage(0), '這個月還沒有紀錄');
      expect(RecordText.monthMessage(13), '這個月動了 13 天');
    });
  });
}
