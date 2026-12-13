abstract final class TreasureActivity {
  static const id = 'treasure';
  static const title = '家中尋寶';

  static const count = 2;

  static const twoMinutesLeftAt = Duration(minutes: 6);
  static const wrapUpAt = Duration(minutes: 8);

  static const giveUpAt = Duration(minutes: 9, seconds: 20);

  static const finishTimeout = Duration(seconds: 25);

  static const quietAfter = Duration(seconds: 25);

  static const start = '[App] 活動開始';
  static const quiet = '[App] 大家安靜下來了';

  static const lookAgain = '再看一次';
  static const twoMinutesLeft = '[App] 剩下兩分鐘';
  static const wrapUp = '[App] 請收尾';

  static const unsafeWords = [
    '刀', '剪', '針', '藥', '熱水', '開水', '瓦斯', '打火機', '火柴', '插頭',
    '電線', '玻璃',
  ];

  static const nameLimit = 12;

  static const lookLimit = 40;

  static String? nameProblem(String name) {
    if (name.isEmpty) return '請填寶物的名稱';
    if (name.runes.length > nameLimit) return '寶物名稱最多 $nameLimit 個字';
    if (unsafeWords.any(name.contains)) return '請換一個安全、好拿的東西';
    return null;
  }
}

class TreasureChoice {
  const TreasureChoice({required this.name, this.look = ''});

  final String name;
  final String look;

  Map<String, Object?> toJson() =>
      {'name': name, if (look.isNotEmpty) 'look': look};
}

enum TreasureButton {
  show('拍照', '[App] 家人按了給平安看'),
  next('下一個寶物', '[App] 家人按了下一個寶物'),
  finish('結束', TreasureActivity.wrapUp);

  const TreasureButton(this.label, this.message);

  final String label;
  final String message;
}
