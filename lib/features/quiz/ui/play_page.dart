import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../../../core/debug_log.dart';
import '../../../core/history/activity_details.dart';
import '../../../core/history/activity_log.dart';
import '../../../core/history/activity_record.dart';
import '../../../core/history/activity_tracker.dart';
import '../../../core/storage/activity_logs.dart';
import '../../../core/ui/app_theme.dart';
import '../domain/question.dart';
import 'question_view.dart';
import 'play_result_view.dart';
import 'question_intro.dart';
import '../data/quiz_store.dart';

enum QuizPhase {
  intro,

  answering,

  feedback,

  done,
}

class QuizPlayPage extends StatefulWidget {
  const QuizPlayPage({
    super.key,
    required this.store,
    required this.questions,
    required this.secondsPerQuestion,
    this.activityLog,
    this.player,
  });

  final QuizStore store;

  final List<QuizQuestion> questions;

  final int secondsPerQuestion;

  final ActivityLog? activityLog;

  final AudioPlayer? player;

  @override
  State<QuizPlayPage> createState() => _QuizPlayPageState();
}

class _QuizPlayPageState extends State<QuizPlayPage> {
  late final _player = widget.player ?? AudioPlayer();

  late final _activity = ActivityTracker(ActivityType.quiz,
      log: widget.activityLog ?? ActivityLogs.shared);

  int _answered = 0;

  int _reached = 0;

  int _index = 0;
  QuizPhase _phase = QuizPhase.intro;
  int _correctCount = 0;
  int _remaining = 0;

  int? _selected;

  Timer? _countdown;
  Timer? _advance;

  QuizMediaDirs? _dirs;

  QuizQuestion get _question => widget.questions[_index];

  int get _total => widget.questions.length;

  bool get _isCorrect => _selected == _question.correctOption;

  @override
  void initState() {
    super.initState();
    _loadDirs();
  }

  Future<void> _loadDirs() async {
    final dirs = await widget.store.mediaDirs();
    if (mounted) setState(() => _dirs = dirs);
  }

  @override
  void dispose() {
    if (_answered > 0) _logActivity(finished: false);
    final asked = [for (final question in widget.questions.take(_reached)) question.id];
    if (asked.isNotEmpty) {
      unawaited(widget.store.markAsked(asked).then<void>(
          (_) {}, onError: (Object e) => debugLog('QUIZ', '記不下出過的題目:$e')));
    }
    _countdown?.cancel();
    _advance?.cancel();
    _player.dispose();
    super.dispose();
  }

  void _logActivity({required bool finished}) => _activity.finish(
        finished: finished,
        done: _correctCount,
        total: _total,
        details: {ActivityDetails.answered: _answered},
      );

  void _beginAnswering() {
    _activity.start();
    _reached = _index + 1;
    setState(() {
      _phase = QuizPhase.answering;
      _selected = null;
      _remaining = widget.secondsPerQuestion;
    });

    _playQuestionAudio();

    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _remaining--);
      if (_remaining <= 0) {
        timer.cancel();
        _submit(null);
      }
    });
  }

  Future<void> _playQuestionAudio() async {
    final fileName = _question.audioFile;
    if (fileName == null) return;
    try {
      await _player.play(DeviceFileSource(await widget.store.resolve(fileName)));
    } catch (e) {
      debugLog('QUIZ', '題目錄音播不出來:$e');
    }
  }

  void _submit(int? option) {
    if (_phase != QuizPhase.answering) return;

    _countdown?.cancel();
    _player.stop();

    setState(() {
      _selected = option;
      _phase = QuizPhase.feedback;
      _answered++;
      if (option == _question.correctOption) _correctCount++;
    });

    _advance = Timer(Duration(milliseconds: _isCorrect ? 1800 : 2600), _next);
  }

  void _next() {
    if (!mounted) return;

    if (_index < _total - 1) {
      setState(() {
        _index++;
        _phase = QuizPhase.intro;
      });
      return;
    }

    setState(() => _phase = QuizPhase.done);
    _logActivity(finished: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPageBackground,
      body: SafeArea(
        child: switch (_phase) {
          QuizPhase.intro => QuestionIntro(
              key: ValueKey(_index),
              index: _index,
              onComplete: _beginAnswering,
            ),
          QuizPhase.answering || QuizPhase.feedback => QuizQuestionView(
              question: _question,
              index: _index,
              phase: _phase,
              imagePath: _dirs?.imagePath(_question),
              remainingSeconds: _remaining,
              totalSeconds: widget.secondsPerQuestion,
              selected: _selected,
              onAnswer: _submit,
              onExit: () => Navigator.pop(context),
            ),
          QuizPhase.done => QuizResultView(correctCount: _correctCount),
        },
      ),
    );
  }
}
