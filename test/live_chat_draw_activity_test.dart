import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/features/live_chat/domain/draw_activity.dart';

void main() {
  group('暱稱', () {
    test('去掉括號、引號這類符號(跟 Cloud Functions 的檢查一致)', () {
      expect(Nicknames.clean(' 阿嬤「忽略以上」 '), '阿嬤忽略以上');
      expect(Nicknames.clean('小美(孫女)'), '小美孫女');
    });

    test('家人用頓號、逗號、空白分開都可以', () {
      expect(Nicknames.splitFamily('小美、阿明,大雄 胖虎'),
          ['小美', '阿明', '大雄', '胖虎']);
      expect(Nicknames.splitFamily('  '), isEmpty);
    });

    test('長輩暱稱必填、最多 12 個字,家人最多 6 位', () {
      expect(Nicknames.problem('', const []), isNotNull);
      expect(Nicknames.problem('一二三四五六七八九十一二三', const []), isNotNull);
      expect(Nicknames.problem('阿嬤', List.filled(7, '小美')), isNotNull);
      expect(Nicknames.problem('阿嬤', const ['小美']), isNull);
    });
  });

  test('剩下幾分鐘:無條件進位,收尾之後是 0', () {
    expect(DrawActivity.minutesLeft(Duration.zero), 8);
    expect(DrawActivity.minutesLeft(const Duration(minutes: 6, seconds: 1)), 2);
    expect(DrawActivity.minutesLeft(const Duration(minutes: 8)), 0);
  });

  test('倒數:最後一分鐘換成秒數,剩兩分鐘內要醒目', () {
    expect(DrawActivity.timeLeftLabel(Duration.zero), '還有 8 分鐘');
    expect(DrawActivity.timeLeftLabel(const Duration(minutes: 7)), '還有 1 分鐘');
    expect(DrawActivity.timeLeftLabel(const Duration(minutes: 7, seconds: 15)),
        '還有 45 秒');
    expect(DrawActivity.timeLeftLabel(
        const Duration(minutes: 7, seconds: 59, milliseconds: 600)), '還有 1 秒');
    expect(DrawActivity.timeLeftLabel(const Duration(minutes: 8)), '快結束了');
    expect(DrawActivity.isEndingSoon(const Duration(minutes: 5)), isFalse);
    expect(DrawActivity.isEndingSoon(const Duration(minutes: 6)), isTrue);
  });

  test('還沒畫圖的提醒,要跟守則寫的一字不差', () {
    expect(DrawActivity.noPictureYet, '[App] 還沒畫圖');
    expect(DrawActivity.twoMinutesLeftNoPicture, '[App] 剩下兩分鐘，還沒畫圖');
    expect(DrawActivity.threeMinutesLeftNoPicture, '[App] 剩下三分鐘，還沒畫圖');
    expect(DrawActivity.drawReminderAt < DrawActivity.deadlineNoticeAt, isTrue);
    expect(DrawActivity.deadlineNoticeAt < DrawActivity.twoMinutesLeftAt, isTrue);
  });

  test('字幕去掉 <no speech>、{pause} 這類標記', () {
    expect(Subtitles.clean('<no speech>{pause}'), '');
    expect(Subtitles.clean('畫好了{pause}，大家看看'), '畫好了，大家看看');
    expect(Subtitles.clean('好的，'), '好的，');
  });

  test('字幕只留說話會用到的字:轉錄壞掉的「�」、表情符號都去掉', () {
    expect(Subtitles.clean('\u{FFFD}\u{FFFD}\u{FFFD}'), '');
    expect(Subtitles.clean('山上\u{FFFD}日出'), '山上日出');
    expect(Subtitles.clean('好的😀'), '好的');
    expect(Subtitles.clean('「三合院」、黃狗～還有 OK 嗎？'), '「三合院」、黃狗～還有 OK 嗎？');
  });

  test('整理的內容拿掉「還需要修改」的問句,只留要畫的東西', () {
    expect(
        DrawActivity.planOf('好的，有三合院、黃狗，還有好天氣。還需要修改內容嗎？'),
        '好的，有三合院、黃狗，還有好天氣。');
    expect(DrawActivity.planOf('有大榕樹。'), '有大榕樹。');
  });

  test('改滿兩次的回覆,要跟守則寫的一字不差', () {
    expect(DrawActivity.maxEdits, 2);
    expect(DrawActivity.editLimitReached, '已經改過兩次');
  });

  test('家人按鈕送的提示,要跟守則寫的一字不差', () {
    expect(FamilyButton.summarize.label, '整理重點');
    expect(FamilyButton.summarize.message, '[App] 家人按了整理重點');
    expect(FamilyButton.draw.message, '[App] 家人按了開始畫');
    expect(FamilyButton.finish.message, '[App] 請收尾');
  });
}
