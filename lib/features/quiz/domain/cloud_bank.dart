import 'question.dart';

class CloudQuestion {
  const CloudQuestion({
    required this.id,
    required this.image,
    required this.text,
    required this.optionA,
    required this.optionB,
    required this.correct,
  });

  final String id;

  final String? image;

  final String text;

  final String optionA;
  final String optionB;

  final int correct;

  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  static final _fileName = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$');

  static CloudQuestion? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final image = raw['image'];
    final text = raw['text'];
    final optionA = raw['optionA'];
    final optionB = raw['optionB'];
    final correct = raw['correct'];
    if (id is! String || !_id.hasMatch(id)) return null;
    if (image != null && (image is! String || !_fileName.hasMatch(image))) return null;
    if (text != null && text is! String) return null;
    if (optionA is! String || optionA.trim().isEmpty) return null;
    if (optionB is! String || optionB.trim().isEmpty) return null;
    if (correct != 1 && correct != 2) return null;
    final prompt = (text as String?) ?? '';
    if (image == null && prompt.trim().isEmpty) return null;
    return CloudQuestion(
      id: id,
      image: image as String?,
      text: prompt,
      optionA: optionA,
      optionB: optionB,
      correct: correct as int,
    );
  }

  QuizQuestion toQuestion({int askedCount = 0}) => QuizQuestion(
        id: id,
        imageFile: image,
        questionText: text,
        optionA: optionA,
        optionB: optionB,
        correctOption: correct,
        askedCount: askedCount,
        fromCloud: true,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'image': image,
        'text': text,
        'optionA': optionA,
        'optionB': optionB,
        'correct': correct,
      };
}

class CloudBank {
  const CloudBank({required this.version, required this.questions});

  final int version;
  final List<CloudQuestion> questions;

  Set<String> get imageFiles => {
        for (final question in questions)
          if (question.image != null) question.image!,
      };

  factory CloudBank.fromJson(Map<Object?, Object?> json, {void Function(int skipped)? onSkipped}) {
    final version = json['version'];
    if (version is! int || version < 0) {
      throw FormatException('雲端題庫的版本號不對:$version');
    }
    final raw = json['questions'];
    if (raw is! List) throw const FormatException('雲端題庫沒有 questions');
    final seen = <String>{};
    final questions = <CloudQuestion>[];
    for (final item in raw) {
      final question = CloudQuestion.tryParse(item);
      if (question != null && seen.add(question.id)) questions.add(question);
    }
    final skipped = raw.length - questions.length;
    if (skipped > 0) onSkipped?.call(skipped);
    return CloudBank(version: version, questions: questions);
  }

  Map<String, Object?> toJson() => {
        'version': version,
        'questions': [for (final question in questions) question.toJson()],
      };
}
