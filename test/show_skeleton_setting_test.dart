import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/game_settings.dart';
import 'package:futuremode2026/features/kenkou/domain/settings.dart';

void main() {
  test('骨架開關：舊設定沒有這個欄位時預設開', () {
    expect(KenkouSettings.fromJson(const {}).showSkeleton, isTrue);
    expect(GameSettings.fromJson(const {}).showSkeleton, isTrue);
    final off = const KenkouSettings().copyWith(showSkeleton: false);
    expect(KenkouSettings.fromJson(off.toJson()).showSkeleton, isFalse);
    final gameOff = const GameSettings().copyWith(showSkeleton: false);
    expect(GameSettings.fromJson(gameOff.toJson()).showSkeleton, isFalse);
  });
}
