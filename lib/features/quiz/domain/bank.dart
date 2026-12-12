import 'dart:convert';
import 'dart:math';

import 'question.dart';

const kBankSchemaVersion = 1;

const kDefaultQuestionsPerRound = 5;
const kMinQuestionsPerRound = 1;
const kMaxQuestionsPerRound = 30;

const kDefaultSecondsPerQuestion = 10;

const kMinSecondsPerQuestion = 5;
const kMaxSecondsPerQuestion = 120;

class QuizBank {
  const QuizBank({
    required this.questions,
    this.secondsPerQuestion = kDefaultSecondsPerQuestion,
    this.questionsPerRound = kDefaultQuestionsPerRound,
    this.missingMedia = const {},
  });

  final List<QuizQuestion> questions;
  final int secondsPerQuestion;
  final int questionsPerRound;

  final Set<String> missingMedia;

  factory QuizBank.empty() => const QuizBank(questions: []);

  bool get isEmpty => questions.isEmpty;

  bool imageMissing(QuizQuestion question) =>
      question.imageFile != null && missingMedia.contains(question.imageFile);

  bool audioMissing(QuizQuestion question) =>
      question.audioFile != null && missingMedia.contains(question.audioFile);

  int get questionsMissingMedia => questions
      .where((question) => !question.fromCloud && (imageMissing(question) || audioMissing(question)))
      .length;

  int get cloudCount => questions.where((question) => question.fromCloud).length;

  bool get hasCloud => questions.any((question) => question.fromCloud);

  List<QuizQuestion> get playable =>
      [for (final question in questions) if (question.isComplete && !imageMissing(question)) question];

  bool get canPlay => playable.isNotEmpty;

  int get roundSize => min(questionsPerRound, playable.length);

  List<QuizQuestion> drawRound({Random? random, DateTime? now}) {
    final generator = random ?? Random();
    final today = now ?? DateTime.now();
    final pool = playable;
    if (pool.isEmpty) return const [];

    final keyed = [for (final question in pool) (question, generator.nextDouble())];
    keyed.sort((a, b) {
      final byCount = a.$1.askedCount.compareTo(b.$1.askedCount);
      return byCount != 0 ? byCount : a.$2.compareTo(b.$2);
    });

    final picked = [for (final (question, _) in keyed.take(roundSize)) question];

    picked.shuffle(generator);

    return [
      for (final question in picked)
        audioMissing(question)
            ? question.resolved(now: today, random: generator).copyWith(clearAudio: true)
            : question.resolved(now: today, random: generator),
    ];
  }

  QuizBank adding(QuizQuestion question) =>
      _copy(questions: [...questions, question]);

  QuizBank replacing(QuizQuestion question) => _copy(
        questions: [
          for (final existing in questions) existing.id == question.id ? question : existing,
        ],
      );

  QuizBank removing(String id) =>
      _copy(questions: [for (final question in questions) if (question.id != id) question]);

  QuizBank markAsked(Iterable<String> ids) {
    final asked = ids.toSet();
    return _copy(
      questions: [
        for (final question in questions)
          asked.contains(question.id) ? question.copyWith(askedCount: question.askedCount + 1) : question,
      ],
    );
  }

  QuizBank withSeconds(int seconds) => _copy(secondsPerQuestion: seconds);

  QuizBank withRoundSize(int count) => _copy(questionsPerRound: count);

  QuizBank withMissingMedia(Set<String> missing) => _copy(missingMedia: missing);

  QuizBank withCloud(List<QuizQuestion> cloud) =>
      _copy(questions: [...questions, ...cloud]);

  QuizBank _copy({
    List<QuizQuestion>? questions,
    int? secondsPerQuestion,
    int? questionsPerRound,
    Set<String>? missingMedia,
  }) =>
      QuizBank(
        questions: questions ?? this.questions,
        secondsPerQuestion: secondsPerQuestion ?? this.secondsPerQuestion,
        questionsPerRound: questionsPerRound ?? this.questionsPerRound,
        missingMedia: missingMedia ?? this.missingMedia,
      );

  String encode() => jsonEncode({
        'version': kBankSchemaVersion,
        'secondsPerQuestion': secondsPerQuestion,
        'questionsPerRound': questionsPerRound,
        'questions': questions.map((question) => question.toJson()).toList(),
      });

  factory QuizBank.decode(String source) =>
      QuizBank.fromJson(jsonDecode(source) as Map<String, Object?>);

  factory QuizBank.fromJson(Map<String, Object?> json) {
    final version = (json['version'] as num?)?.toInt();
    if (version != kBankSchemaVersion) {
      throw FormatException('不認得的題庫格式版本:$version');
    }

    final raw = (json['questions'] as List?) ?? const [];
    return QuizBank(
      questions: [
        for (final item in raw) QuizQuestion.fromJson(item as Map<String, Object?>),
      ],
      secondsPerQuestion: (json['secondsPerQuestion'] as num?)?.toInt() ??
          kDefaultSecondsPerQuestion,
      questionsPerRound: (json['questionsPerRound'] as num?)?.toInt() ??
          kDefaultQuestionsPerRound,
    );
  }

}
