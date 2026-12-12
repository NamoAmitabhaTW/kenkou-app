import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/ui/adaptive_layout.dart';
import '../../../core/ui/app_theme.dart';
import '../../../core/ui/scroll_more_hint.dart';
import 'dialogs.dart';
import '../domain/question.dart';
import '../domain/bank.dart';
import 'question_editor_page.dart';
import 'question_viewer_page.dart';
import '../data/quiz_store.dart';

class QuestionBankPage extends StatefulWidget {
  const QuestionBankPage({super.key, required this.store});

  final QuizStore store;

  @override
  State<QuestionBankPage> createState() => _QuestionBankPageState();
}

class _QuestionBankPageState extends State<QuestionBankPage> {
  QuizBank? _bank;
  QuizMediaDirs? _dirs;

  @override
  void initState() {
    super.initState();
    widget.store.load().then((bank) {
      if (mounted) setState(() => _bank = bank);
    });
    widget.store.mediaDirs().then((dirs) {
      if (mounted) setState(() => _dirs = dirs);
    });
  }

  Future<void> _reload() async {
    final bank = await widget.store.load();
    if (mounted) setState(() => _bank = bank);
  }

  Future<void> _add() async {
    await Navigator.push<QuizQuestion>(
      context,
      MaterialPageRoute(
        builder: (_) => QuestionEditorPage(
          store: widget.store,
          question: QuizQuestion.create(),
          isNew: true,
        ),
      ),
    );
    await _reload();
  }

  Future<void> _view(QuizQuestion question) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => QuestionViewerPage(
          question: question,
          imagePath: _dirs?.imagePath(question),
          imageMissing: _bank?.imageMissing(question) ?? false,
        ),
      ),
    );
  }

  Future<void> _edit(QuizQuestion question) async {
    await Navigator.push<QuizQuestion>(
      context,
      MaterialPageRoute(
        builder: (_) => QuestionEditorPage(
          store: widget.store,
          question: question,
        ),
      ),
    );
    await _reload();
  }

  Future<void> _delete(QuizQuestion question) async {
    if (!await confirmDeleteQuestion(context, question)) return;
    await widget.store.deleteQuestion(question.id);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final bank = _bank;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          bank == null ? '題庫' : '題庫 (${bank.questions.length} 題)',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 26),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: bank == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (bank.questionsMissingMedia > 0)
                  _MissingMediaNotice(count: bank.questionsMissingMedia),
                Expanded(
                  child: ScrollMoreHint(
                    child: bank.isEmpty
                        ? const _EmptyBank()
                        : ListView.separated(
                            padding: centeredListPadding(
                              MediaQuery.sizeOf(context).width,
                              padding: 20,
                            ),
                            itemCount: bank.questions.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) => _QuestionCard(
                              question: bank.questions[index],
                              imagePath: _dirs?.imagePath(bank.questions[index]),
                              imageMissing: bank.imageMissing(bank.questions[index]),
                              audioMissing: bank.audioMissing(bank.questions[index]),
                              onTap: () => bank.questions[index].fromCloud
                                  ? _view(bank.questions[index])
                                  : _edit(bank.questions[index]),
                              onDelete: () => _delete(bank.questions[index]),
                            ),
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: SafeArea(
                    top: false,
                    child: ContentWidth(
                      maxWidth: 760,
                      child: FilledButton.tonalIcon(
                        onPressed: _add,
                        style: kBigButtonStyle,
                        icon: const Icon(Icons.add, size: 26),
                        label: Text(
                          bank.isEmpty ? '建立第一題' : '新增題目',
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.question,
    required this.imagePath,
    required this.onTap,
    required this.onDelete,
    this.imageMissing = false,
    this.audioMissing = false,
  });

  final QuizQuestion question;
  final String? imagePath;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final bool imageMissing;
  final bool audioMissing;

  String? get _missingText => switch ((imageMissing, audioMissing)) {
        _ when question.fromCloud =>
          imageMissing ? '圖片還沒下載好,連上網路再進快問快答就會補上' : null,
        (true, true) => '圖片和錄音不見了,請點進去重新放',
        (true, false) => '圖片不見了,請點進去重新放一張',
        (false, true) => '錄音不見了,請點進去重錄',
        (false, false) => null,
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final imagePath = this.imagePath;
    final missingText = _missingText;
    final missingIcon =
        Icon(Icons.image_not_supported_outlined, size: 26, color: scheme.error);

    return Material(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 2, 12),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: question.isComplete && !imageMissing
                        ? scheme.primary
                        : scheme.error,
                    width: 2,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: imageMissing
                    ? missingIcon
                    : imagePath != null
                    ? Image.file(File(imagePath),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => missingIcon)
                    : question.hasText
                        ? Padding(
                            padding: const EdgeInsets.all(4),
                            child: Center(
                              child: Text(
                                question.questionText.trim(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.2,
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                          )
                        : Icon(Icons.help_outline,
                            size: 26, color: scheme.outline),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      question.isComplete
                          ? question.optionsLabel
                          : '未填完的題目',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: question.isComplete ? null : scheme.error,
                      ),
                    ),
                    if (question.isComplete && !question.isAuto) ...[
                      const SizedBox(height: 4),
                      Text('正解:${question.correctText}',
                          style:
                              TextStyle(fontSize: 15, color: scheme.primary)),
                    ],
                    if (question.fromCloud) ...[
                      const SizedBox(height: 6),
                      const _CloudTag(),
                    ],
                    if (missingText != null) ...[
                      const SizedBox(height: 4),
                      Text(missingText,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: scheme.error)),
                    ],
                  ],
                ),
              ),
              if (question.fromCloud)
                const Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: Icon(Icons.chevron_right, size: 28),
                )
              else ...[
                IconButton(
                  onPressed: onTap,
                  tooltip: '編輯',
                  iconSize: 26,
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  onPressed: onDelete,
                  tooltip: '刪除',
                  iconSize: 26,
                  color: scheme.error,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CloudTag extends StatelessWidget {
  const _CloudTag();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '雲端題目',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: scheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

class _MissingMediaNotice extends StatelessWidget {
  const _MissingMediaNotice({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: ContentWidth(
        maxWidth: 760,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.errorContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            '有 $count 題的圖片或錄音不見了,下面用紅字標出來。\n'
            '圖片不見的題目,重新放圖之前不會出題。',
            style: TextStyle(
                fontSize: 17, height: 1.4, color: scheme.onErrorContainer),
          ),
        ),
      ),
    );
  }
}

class _EmptyBank extends StatelessWidget {
  const _EmptyBank();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.quiz_outlined,
                size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            const Text(
              '題庫還是空的\n按下面的按鈕加入第一題',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }
}
