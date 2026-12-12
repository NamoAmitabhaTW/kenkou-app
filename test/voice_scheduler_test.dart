import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/motion/song_timeline.dart';
import 'package:futuremode2026/core/motion/voice_scheduler.dart';

void main() {
  test('時鐘跨過 at 只播一次，at 為零也能播放', () {
    final first = SongVoice(at: 0, clip: 'v01');
    final second = SongVoice(at: 3, clip: 'v02');
    final scheduler = VoiceScheduler([first, second]);

    scheduler.resume(0);
    expect(scheduler.takeDue(0), same(first));
    expect(scheduler.takeDue(0), isNull);
    expect(scheduler.takeDue(2.9), isNull);
    expect(scheduler.takeDue(3.1), same(second));
    expect(scheduler.takeDue(3.2), isNull);
    expect(scheduler.takeDue(2), isNull);
    expect(scheduler.takeDue(10), isNull);
  });

  test('暫停時不播，恢復後不補播已過口令', () {
    final resumed = SongVoice(at: 8, clip: 'v04');
    final scheduler = VoiceScheduler([
      SongVoice(at: 1, clip: 'v01'),
      SongVoice(at: 3, clip: 'v02'),
      SongVoice(at: 5, clip: 'v03'),
      resumed,
    ]);

    expect(scheduler.takeDue(1)?.clip, 'v01');
    scheduler.pause(2);
    expect(scheduler.isPaused, isTrue);
    expect(scheduler.takeDue(3), isNull);
    scheduler.resume(5);
    expect(scheduler.isPaused, isFalse);
    expect(scheduler.takeDue(5), isNull);
    expect(scheduler.takeDue(8), same(resumed));
  });

  test('背景期間沒有 tick 也不在恢復時補播', () {
    final future = SongVoice(at: 6, clip: 'v03');
    final scheduler = VoiceScheduler([
      SongVoice(at: 1, clip: 'v01'),
      SongVoice(at: 4, clip: 'v02'),
      future,
    ]);

    scheduler.pause(0.5);
    scheduler.resume(5);
    expect(scheduler.takeDue(5), isNull);
    expect(scheduler.takeDue(6), same(future));
  });

  test('暫停後時鐘未前進，不重播上一句並保留下一句', () {
    final next = SongVoice(at: 3, clip: 'v02');
    final scheduler = VoiceScheduler([SongVoice(at: 1, clip: 'v01'), next]);

    expect(scheduler.takeDue(1)?.clip, 'v01');
    scheduler.pause(1.5);
    expect(scheduler.takeDue(1.5), isNull);
    scheduler.resume(1.5);
    expect(scheduler.takeDue(1.5), isNull);
    expect(scheduler.takeDue(3), same(next));
  });

  test('同一 tick 只播最後已到的一句，同時刻採後一筆', () {
    final latest = SongVoice(at: 3, clip: 'v03');
    final scheduler = VoiceScheduler([
      SongVoice(at: 1, clip: 'v01'),
      SongVoice(at: 3, clip: 'v02'),
      latest,
    ]);

    expect(scheduler.takeDue(4), same(latest));
    expect(scheduler.takeDue(4), isNull);
  });

  test('reset 後能重新從頭播放，空清單不播放', () {
    final first = SongVoice(at: 0, clip: 'v01');
    final scheduler = VoiceScheduler([first]);
    expect(scheduler.takeDue(0), same(first));
    scheduler.pause(1);
    scheduler.reset();
    expect(scheduler.isPaused, isFalse);
    expect(scheduler.takeDue(0), same(first));
    expect(VoiceScheduler([]).takeDue(100), isNull);
  });

  test('排程拒絕未排序清單及不合法時鐘值', () {
    expect(
      () => VoiceScheduler([
        SongVoice(at: 2, clip: 'v01'),
        SongVoice(at: 1, clip: 'v02'),
      ]),
      throwsArgumentError,
    );
    final scheduler = VoiceScheduler([]);
    for (final seconds in [-1.0, double.nan, double.infinity]) {
      expect(() => scheduler.takeDue(seconds), throwsArgumentError);
      expect(() => scheduler.pause(seconds), throwsArgumentError);
      expect(() => scheduler.resume(seconds), throwsArgumentError);
    }
  });

  test('背景音量隨口令開始和結束切換 0.85／0.4', () {
    expect(backgroundMusicVolume(voicePlaying: false), 0.85);
    expect(backgroundMusicVolume(voicePlaying: true), 0.4);
    expect(backgroundMusicVolume(voicePlaying: false), 0.85);
  });

  test('背景音樂淡出到零，超過淡出區間仍維持有效音量', () {
    expect(backgroundMusicVolume(voicePlaying: false, fadeProgress: 0.5), 0.425);
    expect(backgroundMusicVolume(voicePlaying: true, fadeProgress: 0.5), 0.2);
    expect(backgroundMusicVolume(voicePlaying: true, fadeProgress: 1), 0);
    expect(backgroundMusicVolume(voicePlaying: false, fadeProgress: 2), 0);
    expect(backgroundMusicVolume(voicePlaying: false, fadeProgress: -1), 0.85);
    expect(
      () =>
          backgroundMusicVolume(voicePlaying: false, fadeProgress: double.nan),
      throwsArgumentError,
    );
  });
}
