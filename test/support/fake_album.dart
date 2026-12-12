import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/media/album_queue.dart';

class FakeAlbum implements AlbumSaver {
  bool access = true;
  bool grantOnRequest = true;
  int requests = 0;

  final outcomes = <AlbumFailure?>[];

  Completer<void>? gate;

  final saved = <String>[];
  int _inFlight = 0;
  int maxInFlight = 0;

  @override
  Future<bool> hasAccess() async => access;

  @override
  Future<bool> requestAccess() async {
    requests++;
    if (grantOnRequest) access = true;
    return access;
  }

  @override
  Future<void> saveImage(String path) => _save(path);

  Future<void> _save(String path) async {
    _inFlight++;
    if (_inFlight > maxInFlight) maxInFlight = _inFlight;
    try {
      final wait = gate;
      gate = null;
      if (wait != null) await wait.future;
      expect(File(path).existsSync(), isTrue, reason: '存的時候檔案要在');
      final failure = outcomes.isEmpty ? null : outcomes.removeAt(0);
      if (failure != null) throw AlbumSaveException(failure);
      saved.add(path.split('/').last);
    } finally {
      _inFlight--;
    }
  }
}
