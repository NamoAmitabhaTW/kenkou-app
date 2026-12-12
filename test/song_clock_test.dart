import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/media/song_clock.dart';

void main() {
  test('補值不倒退，暫停不累計，完成後另計一秒寬限', () {
    var now = 0.0;
    final clock = SongClock(now: () => now)..resume();
    now = 0.7;
    expect(clock.seconds, 0.7);
    clock.synchronize(0.5);
    expect(clock.seconds, 0.7);
    now = 0.9;
    clock.pause();
    now = 10;
    expect(clock.seconds, closeTo(0.7, 0.00001));
    clock.resume();
    now = 10.3;
    expect(clock.seconds, closeTo(1, 0.00001));
    clock.complete(duration: 2);
    expect(clock.seconds, 2);
    now = 10.8;
    expect(clock.graceSeconds, closeTo(0.5, 0.00001));
    clock.pause();
    now = 20;
    clock.synchronize(0);
    expect(clock.graceSeconds, closeTo(0.5, 0.00001));
    clock.resume();
    now = 20.5;
    expect(clock.graceSeconds, closeTo(1, 0.00001));
  });

  test('播放器落後時重新錨定位置，補值超前不會逐格累積', () {
    var now = 0.0;
    final clock = SongClock(now: () => now)..resume();
    now = 1;
    expect(clock.seconds, 1);
    clock.synchronize(0.5);
    now = 1.2;
    expect(clock.seconds, 1);
    clock.synchronize(0.5);
    now = 1.4;
    expect(clock.seconds, 1);
    clock.synchronize(0.6);
    now = 1.8;
    expect(clock.seconds, closeTo(1, 0.00001));
    now = 1.9;
    expect(clock.seconds, closeTo(1.1, 0.00001));
    clock.synchronize(1.3);
    expect(clock.seconds, 1.3);
  });

  test('暫停不把輸出下限當成真實播放器位置', () {
    var now = 0.0;
    final clock = SongClock(now: () => now)..resume();
    now = 2;
    expect(clock.seconds, 2);
    clock.synchronize(1);
    clock.pause();
    now = 10;
    clock.resume();
    now = 10.5;
    expect(clock.seconds, 2);
    now = 11.2;
    expect(clock.seconds, closeTo(2.2, 0.00001));
  });

  test('最後補值已超前時仍只從完成事件累計一秒寬限', () {
    var now = 0.0;
    final clock = SongClock(now: () => now)..resume();
    now = 10.4;
    expect(clock.seconds, 10.4);
    clock.complete(duration: 10);
    expect(clock.seconds, 10.4);
    expect(clock.graceSeconds, 0);
    now = 10.6;
    expect(clock.seconds, 10.4);
    expect(clock.graceSeconds, closeTo(0.2, 0.00001));
    clock.pause();
    now = 30;
    expect(clock.graceSeconds, closeTo(0.2, 0.00001));
    clock.resume();
    now = 30.8;
    expect(clock.graceSeconds, closeTo(1, 0.00001));
    expect(clock.seconds, closeTo(11, 0.00001));
  });

  test('完成事件重複或暫停中收到，不重算寬限起點', () {
    var now = 0.0;
    final clock = SongClock(now: () => now)..resume();
    now = 2;
    clock.pause();
    clock.complete(duration: 2);
    now = 10;
    expect(clock.graceSeconds, 0);
    clock.resume();
    now = 10.4;
    clock.complete(duration: 2);
    clock.synchronize(0);
    expect(clock.graceSeconds, closeTo(0.4, 0.00001));
  });
}
