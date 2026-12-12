import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/ui/adaptive_layout.dart';
import '../domain/question.dart';

class QuestionViewerPage extends StatelessWidget {
  const QuestionViewerPage({
    super.key,
    required this.question,
    required this.imagePath,
    this.imageMissing = false,
  });

  final QuizQuestion question;

  final String? imagePath;

  final bool imageMissing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final imagePath = this.imagePath;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 26),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          '雲端題目',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: ContentWidth(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '這一題來自雲端題庫,只能看,不能修改或刪除。',
                  style: TextStyle(fontSize: 16, height: 1.4, color: scheme.outline),
                ),
                const SizedBox(height: 16),
                if (question.hasImage) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      height: 260,
                      child: imageMissing || imagePath == null
                          ? _MissingImage(color: scheme.error)
                          : Image.file(
                              File(imagePath),
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => _MissingImage(color: scheme.error),
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (question.hasText) ...[
                  Text(
                    question.questionText.trim(),
                    style: const TextStyle(fontSize: 24, height: 1.4, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 16),
                ],
                _OptionRow(number: 1, text: question.optionA, correct: question.correctOption == 1),
                const SizedBox(height: 10),
                _OptionRow(number: 2, text: question.optionB, correct: question.correctOption == 2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.number, required this.text, required this.correct});

  final int number;
  final String text;
  final bool correct;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: correct ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: correct ? Border.all(color: scheme.primary, width: 2) : null,
      ),
      child: Row(
        children: [
          Text('$number', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(width: 14),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          ),
          if (correct)
            Text('正解',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: scheme.primary)),
        ],
      ),
    );
  }
}

class _MissingImage extends StatelessWidget {
  const _MissingImage({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.image_not_supported_outlined, size: 40, color: color),
            const SizedBox(height: 8),
            Text('圖片還沒下載好', style: TextStyle(fontSize: 17, color: color)),
          ],
        ),
      ),
    );
  }
}
