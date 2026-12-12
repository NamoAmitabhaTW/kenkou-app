import 'activity_time.dart';
import '../../../core/text/traditional_chinese.dart';

abstract final class DrawActivity {
  static const id = 'draw';
  static const title = '一起說畫';

  static const drawReminderAt = Duration(minutes: 4);

  static const deadlineNoticeAt = Duration(minutes: 5);
  static const twoMinutesLeftAt = Duration(minutes: 6);
  static const wrapUpAt = Duration(minutes: 8);

  static const giveUpAt = Duration(minutes: 9, seconds: 20);

  static const finishTimeout = Duration(seconds: 25);

  static const maxEdits = 2;

  static const editLimitReached = '已經改過兩次';

  static const start = '[App] 活動開始';
  static const twoMinutesLeft = '[App] 剩下兩分鐘';
  static const noPictureYet = '[App] 還沒畫圖';
  static const threeMinutesLeftNoPicture = '[App] 剩下三分鐘，還沒畫圖';
  static const twoMinutesLeftNoPicture = '[App] 剩下兩分鐘，還沒畫圖';
  static const wrapUp = '[App] 請收尾';

  static int minutesLeft(Duration elapsed) =>
      ActivityTime.minutesLeft(elapsed, wrapUpAt);

  static String timeLeftLabel(Duration elapsed) =>
      ActivityTime.timeLeftLabel(elapsed, wrapUpAt);

  static bool isEndingSoon(Duration elapsed) =>
      ActivityTime.isEndingSoon(elapsed, wrapUpAt);

  static final _sentence = RegExp(r'[^。！？!?]*[。！？!?]?');

  static String planOf(String subtitle) => _sentence
      .allMatches(subtitle)
      .map((match) => match.group(0)!)
      .where((sentence) => !sentence.contains('還需要修改'))
      .join()
      .trim();
}

abstract final class Subtitles {
  static final _markers = RegExp(r'<[^>]*>|\{[^}]*\}');

  static final _notSpeech = RegExp(
    r'[^\u{4E00}-\u{9FFF}\u{3400}-\u{4DBF}\u{20000}-\u{2FA1F}\u{F900}-\u{FAFF}'
    r'\u{3000}-\u{303F}\u{FF01}-\u{FF5E}\u{3100}-\u{312F}'
    r"A-Za-z0-9\s.,!?;:%'()~…—–‘’“”·・\-]",
    unicode: true,
  );

  static String clean(String text) {
    final shown = text.replaceAll(_markers, '').replaceAll(_notSpeech, '');
    return shown.trim().isEmpty ? '' : TraditionalChinese.convert(shown);
  }
}

enum FamilyButton {
  summarize('整理重點', '[App] 家人按了整理重點'),
  draw('開始畫', '[App] 家人按了開始畫'),
  finish('結束', DrawActivity.wrapUp);

  const FamilyButton(this.label, this.message);

  final String label;
  final String message;
}

abstract final class Nicknames {
  static const maxLength = 12;
  static const maxFamily = 6;

  static final _symbols = RegExp('[「」『』\\[\\]{}<>()（）`#*"\'\\\\/:：]');

  static String clean(String value) =>
      value.replaceAll(_symbols, '').replaceAll(RegExp(r'\s+'), ' ').trim();

  static List<String> splitFamily(String value) => value
      .split(RegExp(r'[、,，\s]+'))
      .map(clean)
      .where((name) => name.isNotEmpty)
      .toList();

  static String? problem(String elderName, List<String> familyNames) {
    if (elderName.isEmpty) return '請填使用者的暱稱';
    if (elderName.runes.length > maxLength) return '暱稱最多 $maxLength 個字';
    if (familyNames.length > maxFamily) return '家人最多 $maxFamily 位';
    if (familyNames.any((name) => name.runes.length > maxLength)) {
      return '暱稱最多 $maxLength 個字';
    }
    return null;
  }
}
