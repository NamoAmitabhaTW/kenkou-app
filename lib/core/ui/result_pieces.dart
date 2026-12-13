import 'package:flutter/material.dart';

import '../media/album_queue.dart';
import '../system_channel.dart';
import 'album_notice.dart';
import 'app_theme.dart';
import 'phrase_text.dart';

class ScoreHeadline extends StatelessWidget {
  const ScoreHeadline({
    super.key,
    required this.prefix,
    required this.value,
    required this.suffix,
  });

  final String prefix;
  final int value;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: prefix),
            TextSpan(
              text: '$value',
              style: const TextStyle(fontSize: 56, color: kAccentGreen),
            ),
            TextSpan(text: suffix),
          ],
        ),
        style: const TextStyle(
            fontSize: 30, fontWeight: FontWeight.w800, color: kInk),
      ),
    );
  }
}

class AlbumFileStatus extends StatelessWidget {
  const AlbumFileStatus({
    super.key,
    required this.label,
    required this.fileName,
    this.skipped,
    this.queue,
    this.centered = true,
  });

  final String label;
  final String? fileName;
  final AlbumFailure? skipped;

  final AlbumQueue? queue;

  final bool centered;

  @override
  Widget build(BuildContext context) {
    if (skipped case final reason?) {
      return _skippedLine(
          '這次$label不會存到相簿：${albumSkipText(reason)}', reason,
          centered: centered);
    }
    final file = fileName;
    if (file == null) return const SizedBox.shrink();
    final queue = this.queue ?? AlbumQueue.shared;
    return ValueListenableBuilder(
      valueListenable: queue.status,
      builder: (context, status, _) {
        final item = status.items[file];
        final text = switch ((item?.state, item?.failure)) {
          (AlbumItemState.held, _) => '離開這個畫面時，$label會存到相簿',
          (AlbumItemState.saved, _) => '$label已存到相簿',
          (AlbumItemState.discarded, _) => _discardedText(label, item?.discardReason),
          (AlbumItemState.failed, AlbumFailure.noAccess) =>
            '$label還沒存到相簿：要到手機的「設定」打開「照片」',
          (AlbumItemState.failed, AlbumFailure.noSpace) => '$label還沒存到相簿：手機空間不夠',
          (AlbumItemState.failed, _) => '$label還沒存到相簿',
          _ => '$label儲存中…',
        };
        if (item?.state != AlbumItemState.failed) {
          return _statusText(text, centered: centered);
        }
        return item?.failure == AlbumFailure.noAccess
            ? _withAction(text, '到設定開啟', SystemChannel.openAppSettings, centered: centered)
            : _withAction(text, '再試一次', queue.drain, centered: centered);
      },
    );
  }
}

String _discardedText(String label, AlbumDiscardReason? reason) {
  final what = '這張$label';
  return switch (reason) {
    AlbumDiscardReason.family => '$what沒有存到相簿，已經刪掉了',
    AlbumDiscardReason.unsupported => '$what存不進相簿，已經刪掉了',
    AlbumDiscardReason.missing || null => '找不到$what，可能沒有存到相簿',
  };
}

CrossAxisAlignment _crossAxis(bool centered) =>
    centered ? CrossAxisAlignment.center : CrossAxisAlignment.start;

Widget _statusText(String text, {bool centered = true}) => PhraseText(
      text,
      textAlign: centered ? TextAlign.center : TextAlign.start,
      style: const TextStyle(fontSize: 20, color: kInkSoft),
    );

Widget _withAction(String text, String action, VoidCallback onPressed,
        {bool centered = true}) =>
    Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: _crossAxis(centered),
      children: [
        _statusText(text, centered: centered),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            backgroundColor: kSurface,
            foregroundColor: kBrandGreen,
            side: const BorderSide(color: kBrandGreen, width: 2),
            minimumSize: const Size(0, 56),
            padding: const EdgeInsets.symmetric(horizontal: 28),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          child: Text(action,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ),
      ],
    );

Widget _skippedLine(String text, AlbumFailure reason, {bool centered = true}) =>
    reason == AlbumFailure.noAccess
        ? _withAction(text, '到設定開啟', SystemChannel.openAppSettings, centered: centered)
        : _statusText(text, centered: centered);
