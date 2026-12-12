abstract final class MemoryActivity {
  static const id = 'memory';
  static const title = '我們的好時光';

  static const makeCardAt = Duration(minutes: 5);
  static const twoMinutesLeftAt = Duration(minutes: 6);
  static const wrapUpAt = Duration(minutes: 8);

  static const giveUpAt = Duration(minutes: 9, seconds: 20);

  static const finishTimeout = Duration(seconds: 25);

  static const quietAfter = Duration(seconds: 7);

  static const start = '[App] 活動開始';
  static const quiet = '[App] 大家安靜下來了';
  static const canMakeCard = '[App] 可以整理今天的故事了';
  static const twoMinutesLeft = '[App] 剩下兩分鐘';
  static const twoMinutesLeftNoCard = '[App] 剩下兩分鐘，還沒整理今天的故事';
  static const wrapUp = '[App] 請收尾';

  static const askPhrase = '好時光卡片';

  static const made = '做好了';
  static const madeWithoutPicture = '做好了，這次沒有插畫';
  static const notConfirmed = '還沒確認';
  static const alreadyMade = '已經做好了';
}

enum MemoryButton {
  rephrase('換一句說', '[App] 家人按了換一句說'),
  story('整理故事', '[App] 家人按了整理今天的故事'),
  finish('結束', MemoryActivity.wrapUp);

  const MemoryButton(this.label, this.message);

  final String label;
  final String message;
}

class MemoryPlan {
  const MemoryPlan({
    required this.description,
    this.note = '',
    this.avoid = '',
    this.firstChoice = const [],
    this.questions = const [],
    this.askFamily = '',
  });

  static const descriptionLimit = 300;
  static const noteLimit = 60;
  static const choiceLimit = 20;
  static const questionLimit = 60;
  static const maxQuestions = 3;

  final String description;

  final String note;

  final String avoid;

  final List<String> firstChoice;
  final List<String> questions;

  final String askFamily;

  String? get problem {
    if (description.trim().isEmpty) return '請寫照片的內容';
    if (description.runes.length > descriptionLimit) {
      return '照片的內容最多 $descriptionLimit 個字';
    }
    if (note.runes.length > noteLimit || avoid.runes.length > noteLimit) {
      return '每一格最多 $noteLimit 個字';
    }
    if (firstChoice.length == 1) return '二選一要填兩個';
    if (firstChoice.any((choice) => choice.runes.length > choiceLimit)) {
      return '二選一每個最多 $choiceLimit 個字';
    }
    if (questions.length > maxQuestions) return '問題最多 $maxQuestions 個';
    if ([...questions, askFamily].any((question) => question.runes.length > questionLimit)) {
      return '問題最多 $questionLimit 個字';
    }
    return null;
  }

  Map<String, Object?> toJson() => {
        'description': description,
        'note': note,
        'avoid': avoid,
        if (firstChoice.length == 2) 'firstChoice': firstChoice,
        'questions': questions,
        'askFamily': askFamily,
      };
}

class MemoryCardText {
  const MemoryCardText({required this.title, required this.story});

  factory MemoryCardText.fromTool(String title, String story) => MemoryCardText(
        title: clipTitle(title),
        story: _clip(story.trim(), storyLimit),
      );

  bool get hasTitle => title.trim().isNotEmpty;

  MemoryCardText withTitle(String title) =>
      MemoryCardText(title: clipTitle(title), story: story);

  static String clipTitle(String title) => _clip(title.trim(), titleLimit);

  static const titleLimit = 16;
  static const storyLimit = 150;

  final String title;
  final String story;

  String? get problem {
    if (title.trim().isEmpty) return '請寫標題';
    if (title.runes.length > titleLimit) return '標題最多 $titleLimit 個字';
    if (story.trim().isEmpty) return '請寫今天的故事';
    if (story.runes.length > storyLimit) return '故事最多 $storyLimit 個字';
    return null;
  }

  static String _clip(String text, int limit) {
    final runes = text.runes.toList();
    return runes.length <= limit
        ? text
        : String.fromCharCodes(runes.take(limit));
  }
}
