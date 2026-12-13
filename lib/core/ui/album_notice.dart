import 'package:flutter/material.dart';

import '../media/album_queue.dart';
import 'app_theme.dart';
import 'phrase_text.dart';

String albumSkipText(AlbumFailure failure) => switch (failure) {
      AlbumFailure.noAccess => '還沒允許存到相簿',
      AlbumFailure.noSpace => '手機空間不夠',
      AlbumFailure.unsupported || AlbumFailure.unexpected => '上次的還沒存到相簿',
    };

class AlbumSkipNotice {
  static bool _shownThisLaunch = false;

  static Future<void> showIfNeeded(BuildContext context, AlbumFailure failure) async {
    if (_shownThisLaunch) return;
    _shownThisLaunch = true;

    final lines = [
      '這次平安畫的圖不會存到相簿，',
      '因為${albumSkipText(failure)}。',
      if (failure == AlbumFailure.noAccess) '到手機的「設定」打開「照片」就可以存。',
      '活動照常進行。',
    ];
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.hide_image_outlined, size: 44),
        content: SizedBox(
          width: 440,
          child: PhraseText(
            lines.join(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, height: 1.5, color: kInk),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: kBigButtonStyle,
            child: const Text('知道了',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  @visibleForTesting
  static void debugReset() => _shownThisLaunch = false;
}
