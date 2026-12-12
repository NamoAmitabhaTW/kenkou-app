import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show LazyDatabase, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/media/album_queue.dart';
import 'package:futuremode2026/core/storage/app_database.dart';

import 'support/fake_album.dart';

void main() {
  late Directory root;
  late FakeAlbum album;
  late AlbumQueue queue;

  final png = Uint8List.fromList([137, 80, 78, 71]);

  setUp(() async {
    root = Directory('${(await Directory.systemTemp.createTemp('album_test')).path}/media');
    album = FakeAlbum();
    queue = AlbumQueue(saver: album, root: () async => root);
  });

  tearDown(() async {
    if (root.parent.existsSync()) await root.parent.delete(recursive: true);
  });

  Directory pendingDir() => Directory('${root.path}/pending');
  List<String> pendingFiles() => pendingDir().existsSync()
      ? [for (final entity in pendingDir().listSync()) entity.path.split('/').last]
      : [];

  Future<File> workFile(String name) async {
    final file = File('${(await queue.workDirectory()).path}/$name');
    await file.writeAsBytes([1, 2, 3], flush: true);
    return file;
  }

  Future<String> seed(String name) async {
    await pendingDir().create(recursive: true);
    await File('${pendingDir().path}/$name').writeAsBytes(png, flush: true);
    return name;
  }

  AlbumItem item(String name) => queue.status.value.items[name]!;

  test('存好才刪檔', () async {
    final first = await queue.addFile(await workFile('raw.png'), recordId: 'aiDraw_1');
    final second = await queue.addBytes(png, recordId: 'aiDraw_2', extension: 'png');
    await queue.drain();

    expect(album.saved, unorderedEquals([first, second]));
    expect(pendingFiles(), isEmpty);
    expect(item(first).state, AlbumItemState.saved);
    expect(queue.status.value.items.values.where((item) => item.recordId == 'aiDraw_1').single.fileName, first);
    expect(queue.status.value.pendingCount, 0);
    expect(Directory('${root.path}/work').listSync(), isEmpty, reason: 'work/ 的檔改名進 pending/');
  });

  test('沒權限:問一次,拒絕就整輪停下,檔案留著', () async {
    album
      ..access = false
      ..grantOnRequest = false;
    final name = await queue.addBytes(png, recordId: 'aiMemory_1', extension: 'png');
    await queue.drain();

    expect(album.requests, greaterThan(0));
    expect(album.saved, isEmpty);
    expect(pendingFiles(), [name]);
    expect(item(name).failure, AlbumFailure.noAccess);
    expect(queue.status.value.blocked, AlbumFailure.noAccess);
    expect(await queue.canProduce(), AlbumFailure.noAccess);

    album.access = true;
    await queue.drain();
    expect(album.saved, [name]);
    expect(queue.status.value.blocked, isNull);
  });

  test('空間不夠:整輪停下,後面的不試;之後加了新的檔再試一輪', () async {
    album.outcomes.add(AlbumFailure.noSpace);
    final first = await seed('a_1_100.png');
    final second = await seed('a_2_200.png');
    await queue.start();

    expect(album.saved, isEmpty);
    expect(album.outcomes, isEmpty, reason: '只試了第一個');
    expect(pendingFiles(), unorderedEquals([first, second]));
    expect(item(second).failure, AlbumFailure.noSpace);
    expect(queue.status.value.pendingCount, 2);

    await queue.addBytes(png, recordId: 'a_3', extension: 'png');
    await queue.drain();
    expect(album.saved, hasLength(3));
    expect(queue.status.value.blocked, isNull);
  });

  test('格式不對:刪掉,換下一個', () async {
    album.outcomes.add(AlbumFailure.unsupported);
    final bad = await seed('a_1_100.png');
    final good = await seed('a_2_200.png');
    await queue.start();

    expect(pendingFiles(), isEmpty);
    expect(album.saved, [good]);
    expect(item(bad).failure, AlbumFailure.unsupported);
    expect(queue.status.value.pendingCount, 0);
  });

  test('其他錯誤:留在待存區,換下一個,下一輪再試', () async {
    album.outcomes.add(AlbumFailure.unexpected);
    final stuck = await seed('a_1_100.png');
    final good = await seed('a_2_200.png');
    await queue.start();

    expect(album.saved, [good]);
    expect(pendingFiles(), [stuck]);
    expect(item(stuck).state, AlbumItemState.failed);

    await queue.drain();
    expect(album.saved, [good, stuck]);
    expect(pendingFiles(), isEmpty);
  });

  test('兩個同時存:一次只存一個,進行中加的做完再跑一輪', () async {
    final gate = album.gate = Completer();
    final first = await queue.addBytes(png, recordId: 'a_1', extension: 'png');
    for (var i = 0; i < 100 && item(first).state != AlbumItemState.saving; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(item(first).state, AlbumItemState.saving);

    final second = await queue.addFile(await workFile('raw.png'), recordId: 'aiDraw_2');
    expect(item(second).state, AlbumItemState.waiting);

    gate.complete();
    await queue.drain();
    expect(album.maxInFlight, 1);
    expect(album.saved, [first, second]);
  });

  test('同一毫秒加兩個檔也不會撞名', () async {
    final names = await Future.wait([
      for (var i = 0; i < 3; i++) queue.addBytes(png, recordId: 'a_1', extension: 'png'),
    ]);
    expect(names.toSet(), hasLength(3));
    await queue.drain();
    expect(album.saved, hasLength(3));
  });

  test('上次存到一半被關:開 App 存待存區、刪掉 work/ 的殘檔', () async {
    album.outcomes.add(AlbumFailure.unexpected);
    final left = await queue.addBytes(png, recordId: 'a_1', extension: 'png');
    await queue.drain();
    await workFile('aiDraw_3.raw.png');
    await workFile('aiDraw_3.tmp');

    final reopened = AlbumQueue(saver: album, root: () async => root);
    await reopened.start();

    expect(album.saved, [left]);
    expect(album.saved, [left], reason: '殘檔不送相簿');
    expect(Directory('${root.path}/work').listSync(), isEmpty);
    expect(pendingFiles(), isEmpty);
    expect(reopened.status.value.items[left]!.state, AlbumItemState.saved);
  });

  test('開 App 讀到待存區但存不進去:數量算得出來', () async {
    album.outcomes.add(AlbumFailure.unexpected);
    await queue.addBytes(png, recordId: 'a_1', extension: 'png');
    await queue.drain();

    album.outcomes.add(AlbumFailure.unexpected);
    final reopened = AlbumQueue(saver: album, root: () async => root);
    await reopened.start();
    expect(reopened.status.value.pendingCount, 1);
  });

  group('活動開始前的 canProduce', () {
    test('沒有待存的就可以', () async {
      expect(await queue.canProduce(), isNull);
    });

    test('第一次在這裡問權限', () async {
      album.access = false;
      expect(await queue.canProduce(), isNull);
      expect(album.requests, 1);
    });

    test('被拒絕之後,這次開 App 不再問(Android 舊版每問一次就跳一次視窗)', () async {
      album
        ..access = false
        ..grantOnRequest = false;
      expect(await queue.canProduce(), AlbumFailure.noAccess);
      expect(await queue.canProduce(), AlbumFailure.noAccess);
      expect(album.requests, 1);
      album.access = true;
      expect(await queue.canProduce(), isNull);
    });

    test('上次沒存進去的先再存一次,存進去了就可以', () async {
      album.outcomes.add(AlbumFailure.unexpected);
      await queue.addBytes(png, recordId: 'a_1', extension: 'png');
      await queue.drain();

      expect(await queue.canProduce(), isNull);
      expect(pendingFiles(), isEmpty);
    });

    test('再存一次還是不行,這次就不產生新的檔', () async {
      album.outcomes.addAll([AlbumFailure.unexpected, AlbumFailure.unexpected]);
      await queue.addBytes(png, recordId: 'a_1', extension: 'png');
      await queue.drain();

      expect(await queue.canProduce(), AlbumFailure.unexpected);
    });

    test('空間不夠就說空間不夠', () async {
      album.outcomes.addAll([AlbumFailure.noSpace, AlbumFailure.noSpace]);
      await queue.addBytes(png, recordId: 'a_1', extension: 'png');
      await queue.drain();

      expect(await queue.canProduce(), AlbumFailure.noSpace);
    });

    test('剩餘空間不夠存一張圖:不產生新的圖', () async {
      queue = AlbumQueue(
        saver: album,
        root: () async => root,
        freeBytes: () async => AlbumQueue.pictureFreeBytes - 1,
      );
      expect(await queue.canProduce(), AlbumFailure.noSpace);
    });

    test('查不到剩餘空間就不擋', () async {
      queue = AlbumQueue(saver: album, root: () async => root, freeBytes: () async => null);
      expect(await queue.canProduce(), isNull);
    });
  });

  test('家人按「刪掉」:檔案刪掉、狀態改成已刪不算還沒存,之後可以產生新的', () async {
    album.outcomes.addAll([AlbumFailure.unexpected, AlbumFailure.unexpected]);
    final stuck = await queue.addBytes(png, recordId: 'a_1', extension: 'png');
    await queue.drain();

    expect(await queue.discard(stuck), AlbumDiscardResult.discarded);
    expect(pendingFiles(), isEmpty);
    expect(item(stuck).state, AlbumItemState.discarded);
    expect(item(stuck).discardReason, AlbumDiscardReason.family);
    expect(queue.status.value.pendingCount, 0);
    expect(queue.status.value.stuck, isEmpty);
    expect(await queue.canProduce(), isNull);
    expect(item(stuck).state, AlbumItemState.discarded, reason: '下一輪清理也留著,紀錄頁才看得到已刪');
    expect(album.outcomes, hasLength(1), reason: '刪掉的不再存');
  });

  test('正在存的時候家人按「刪掉」:不刪,存好就好', () async {
    final gate = album.gate = Completer();
    final name = await queue.addBytes(png, recordId: 'a_1', extension: 'png');
    for (var i = 0; i < 100 && item(name).state != AlbumItemState.saving; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(item(name).state, AlbumItemState.saving);

    expect(await queue.discard(name), AlbumDiscardResult.saving);
    expect(pendingFiles(), [name], reason: '正在存,檔案不能被刪');

    gate.complete();
    await queue.drain();
    expect(album.saved, [name]);
    expect(pendingFiles(), isEmpty);
    final row = (await AppDatabase.shared.select(AppDatabase.shared.mediaItems).get()).single;
    expect(row.savedAt, isNotNull);
    expect(row.discardedAt, isNull, reason: '資料庫不會同時記存好和刪掉');
  });

  test('家人按「刪掉」之後輪到它:不會被存進相簿', () async {
    final gate = album.gate = Completer();
    final first = await queue.addBytes(png, recordId: 'a_1', extension: 'png');
    final second = await seed('a_2_200.png');
    for (var i = 0; i < 100 && item(first).state != AlbumItemState.saving; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final discarding = queue.discard(second);
    gate.complete();
    await queue.drain();
    expect(await discarding, AlbumDiscardResult.discarded);

    expect(album.saved, [first]);
    expect(pendingFiles(), isEmpty);
  });

  group('先不存(好時光卡片)', () {
    test('放行之前不存,canProduce 不算它;放行才存', () async {
      final card = await queue.addBytes(png, recordId: 'aiMemory_1', extension: 'png', hold: true);
      await queue.drain();

      expect(album.saved, isEmpty);
      expect(pendingFiles(), [card]);
      expect(item(card).state, AlbumItemState.held);
      expect(await queue.canProduce(), isNull);

      queue.release(card);
      await queue.drain();
      expect(album.saved, [card]);
      expect(pendingFiles(), isEmpty);
    });

    test('改字:換掉內容、檔名不變;放行之後不再換', () async {
      final card = await queue.addBytes(png, recordId: 'aiMemory_1', extension: 'png', hold: true);
      final edited = Uint8List.fromList([9, 9, 9]);

      expect(await queue.replaceHeld(card, edited), isTrue);
      expect(File('${pendingDir().path}/$card').readAsBytesSync(), edited);

      queue.release(card);
      await queue.drain();
      expect(await queue.replaceHeld(card, png), isFalse);
      expect(album.saved, [card]);
    });

    test('沒放行就被關掉:下次開 App 照常存', () async {
      final card = await queue.addBytes(png, recordId: 'aiMemory_1', extension: 'png', hold: true);

      final next = AlbumQueue(saver: album, root: () async => root);
      await next.start();
      expect(album.saved, [card]);
      expect(pendingFiles(), isEmpty);
    });
  });

  group('資料庫記的結果(media_items)', () {
    Future<AlbumItem?> stored(String name) async => (await queue.stored([name]))[name];

    test('放進來寫一筆;失敗記原因、存好記時間;家人刪掉記原因', () async {
      album.outcomes.add(AlbumFailure.unexpected);
      final picture = await queue.addFile(await workFile('raw.png'),
          recordId: 'aiDraw_1', kind: AlbumKind.picture);
      await queue.drain();
      expect((await stored(picture))!.state, AlbumItemState.failed);
      expect((await stored(picture))!.failure, AlbumFailure.unexpected);

      await queue.drain();
      expect((await stored(picture))!.state, AlbumItemState.saved);

      album.outcomes.add(AlbumFailure.unexpected);
      final card = await queue.addBytes(png,
          recordId: 'aiMemory_2', extension: 'png', kind: AlbumKind.card);
      await queue.drain();
      await queue.discard(card);
      final discarded = (await stored(card))!;
      expect(discarded.state, AlbumItemState.discarded);
      expect(discarded.discardReason, AlbumDiscardReason.family);

      final db = AppDatabase.shared;
      final rows = await db.select(db.mediaItems).get();
      expect({for (final row in rows) row.fileName: (row.recordId, row.kind)},
          {picture: ('aiDraw_1', 'picture'), card: ('aiMemory_2', 'card')});
    });

    test('相簿不收的格式:記成壞檔刪掉', () async {
      album.outcomes.add(AlbumFailure.unsupported);
      final bad = await queue.addBytes(png, recordId: 'aiDraw_1', extension: 'png');
      await queue.drain();

      final item = (await stored(bad))!;
      expect(item.state, AlbumItemState.discarded);
      expect(item.discardReason, AlbumDiscardReason.unsupported);
      expect(queue.status.value.items[bad]!.state, AlbumItemState.discarded);
    });

    test('開 App 時和待存區對一次:沒做完的刪檔做完、其他以檔案為準修資料庫', () async {
      final db = AppDatabase.shared;
      final now = DateTime.now().millisecondsSinceEpoch;
      final saved = await seed('a_1_100.png');
      await db.into(db.mediaItems).insert(MediaItemsCompanion.insert(
          fileName: saved, kind: 'picture', createdAt: now, savedAt: Value(now)));
      final discarded = await seed('a_4_400.png');
      await db.into(db.mediaItems).insert(MediaItemsCompanion.insert(
          fileName: discarded,
          kind: 'picture',
          createdAt: now,
          discardedAt: Value(now),
          discardReason: Value(AlbumDiscardReason.family.name)));
      await db.into(db.mediaItems).insert(
          MediaItemsCompanion.insert(fileName: 'a_2_200.png', kind: 'picture', createdAt: now));
      final unknown = await seed('a_3_300.png');
      album
        ..access = false
        ..grantOnRequest = false;

      await queue.start();

      expect(File('${pendingDir().path}/$saved').existsSync(), isFalse);
      expect(File('${pendingDir().path}/$discarded').existsSync(), isFalse);
      expect(queue.status.value.items.keys, [unknown]);
      expect((await stored(saved))!.state, AlbumItemState.saved);
      expect((await stored(discarded))!.discardReason, AlbumDiscardReason.family);
      expect((await stored('a_2_200.png'))!.discardReason, AlbumDiscardReason.missing);
      expect((await stored(unknown))!.failure, AlbumFailure.noAccess);
      expect((await db.select(db.mediaItems).get()).firstWhere((row) => row.fileName == unknown).kind,
          'picture');

      album.access = true;
      await queue.drain();
      expect(album.saved, [unknown]);
    });

    test('上次的失敗原因:開 App 一讀出待存區就看得到(這一輪還沒存之前)', () async {
      album.outcomes.add(AlbumFailure.unexpected);
      final stuck = await queue.addBytes(png, recordId: 'a_1', extension: 'png');
      await queue.drain();

      final reopened = AlbumQueue(saver: album, root: () async => root);
      final seen = <(AlbumItemState, AlbumFailure?)>[];
      reopened.status.addListener(() {
        if (reopened.status.value.items[stuck] case final item?) {
          seen.add((item.state, item.failure));
        }
      });
      await reopened.start();

      expect(seen.first, (AlbumItemState.failed, AlbumFailure.unexpected));
      expect(seen.last, (AlbumItemState.saved, null));
    });

    test('資料庫開不起來:開 App 那一輪不存待存區的舊檔,新加進來的照存', () async {
      final broken = AppDatabase(LazyDatabase(() async => throw const FileSystemException('壞了')));
      queue = AlbumQueue(saver: album, root: () async => root, database: broken);
      final old = await seed('a_0_100.png');
      await queue.start();

      expect(album.saved, isEmpty, reason: '對不起來資料庫,不知道舊檔是不是家人刪掉的');
      expect(pendingFiles(), [old]);
      expect(item(old).state, AlbumItemState.waiting);
      expect(queue.status.value.pendingCount, 1);

      final name = await queue.addBytes(png, recordId: 'a_1', extension: 'png');
      await queue.drain();

      expect(album.saved, [name]);
      expect(item(name).state, AlbumItemState.saved);
      expect(item(old).state, AlbumItemState.waiting);
      expect(await queue.stored([name]), isEmpty);
    });

    test('對帳讀資料庫失敗:沒對上的舊檔不擋 canProduce,新的存不進去照擋', () async {
      final broken = AppDatabase(LazyDatabase(() async => throw const FileSystemException('壞了')));
      queue = AlbumQueue(saver: album, root: () async => root, database: broken);
      final old = await seed('a_0_100.png');
      await queue.start();
      expect(item(old).state, AlbumItemState.waiting);

      expect(await queue.canProduce(), isNull, reason: '舊檔等資料庫好了再處理,不擋新的圖');
      expect(album.saved, isEmpty);

      album.outcomes.addAll([AlbumFailure.unexpected, AlbumFailure.unexpected]);
      await queue.addBytes(png, recordId: 'a_1', extension: 'png');
      await queue.drain();
      expect(await queue.canProduce(), AlbumFailure.unexpected);
    });

    test('對帳讀資料庫失敗:舊檔先不動,資料庫好了的下一輪照規則處理', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final good = AppDatabase.memory();
      addTearDown(good.close);
      final saved = await seed('a_1_100.png');
      final discarded = await seed('a_2_200.png');
      final plain = await seed('a_3_300.png');
      await good.into(good.mediaItems).insert(MediaItemsCompanion.insert(
          fileName: saved, kind: 'picture', createdAt: now, savedAt: Value(now)));
      await good.into(good.mediaItems).insert(MediaItemsCompanion.insert(
          fileName: discarded,
          kind: 'picture',
          createdAt: now,
          discardedAt: Value(now),
          discardReason: Value(AlbumDiscardReason.family.name)));
      await good.into(good.mediaItems).insert(MediaItemsCompanion.insert(
          fileName: plain,
          kind: 'picture',
          createdAt: now,
          failure: Value(AlbumFailure.noSpace.name)));

      AppDatabase.shared = AppDatabase(LazyDatabase(() async => throw const FileSystemException('壞了')));
      await queue.start();
      expect(album.saved, isEmpty);
      expect(pendingFiles(), unorderedEquals([saved, discarded, plain]));
      expect(queue.status.value.pendingCount, 3, reason: '畫面看得到還沒存');

      final fresh = await queue.addBytes(png, recordId: 'a_9', extension: 'png');
      await queue.drain();
      expect(album.saved, [fresh], reason: '這次開 App 加進來的照存');
      expect(item(plain).state, AlbumItemState.waiting, reason: '資料庫還是壞的:舊檔先不動');

      AppDatabase.shared = good;
      await queue.drain();
      expect(album.saved, [fresh, plain], reason: '記著存好、刪掉的只刪檔,其他照存');
      expect(pendingFiles(), isNot(anyOf(contains(saved), contains(discarded), contains(plain))));
      expect(queue.status.value.items.keys, unorderedEquals([fresh, plain]));
    });
  });

  group('資料庫寫不進去', () {
    AppDatabase db() => AppDatabase.shared;

    Future<void> failUpdates(String column) => db().customStatement(
        "CREATE TRIGGER fail_update BEFORE UPDATE OF $column ON media_items "
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END");

    Future<void> repair() => db().customStatement('DROP TRIGGER fail_update');

    Future<List<MediaItemRow>> rows() => db().select(db().mediaItems).get();

    test('存好了卻記不進去:檔留著不刪,同一次開 App 不再存,下次開 App 再存一次', () async {
      await failUpdates('saved_at');
      final name = await queue.addBytes(png, recordId: 'a_1', extension: 'png');
      await queue.drain();

      expect(album.saved, [name]);
      expect(pendingFiles(), [name], reason: '沒記到存好:下次開 App 寧可相簿多一份');
      expect(item(name).state, AlbumItemState.saved);
      expect(queue.status.value.pendingCount, 0);

      await queue.drain();
      expect(await queue.canProduce(), isNull);
      expect(album.saved, [name], reason: '同一次開 App 不會再存');

      await repair();
      final reopened = AlbumQueue(saver: album, root: () async => root);
      await reopened.start();
      expect(album.saved, [name, name]);
      expect(pendingFiles(), isEmpty);
      expect((await rows()).single.savedAt, isNotNull);
    });

    test('家人刪掉卻記不進去:檔照刪', () async {
      album.outcomes.add(AlbumFailure.unexpected);
      final name = await queue.addBytes(png, recordId: 'a_1', extension: 'png');
      await queue.drain();
      await failUpdates('discarded_at');

      expect(await queue.discard(name), AlbumDiscardResult.discarded);
      expect(pendingFiles(), isEmpty);
      expect(item(name).state, AlbumItemState.discarded);

      await repair();
      final reopened = AlbumQueue(saver: album, root: () async => root);
      await reopened.start();
      expect(album.saved, isEmpty, reason: '家人不要的不會跑進相簿');
    });

    test('相簿不收卻記不進去:檔照刪', () async {
      album.outcomes.add(AlbumFailure.unsupported);
      await failUpdates('discarded_at');
      final name = await queue.addBytes(png, recordId: 'a_1', extension: 'png');
      await queue.drain();

      expect(pendingFiles(), isEmpty);
      expect(item(name).state, AlbumItemState.discarded);
      expect(item(name).discardReason, AlbumDiscardReason.unsupported);
    });

    test('放進來那一筆沒寫進去:之後存好、刪掉的狀態補一筆', () async {
      final held = await queue.addBytes(png, recordId: 'aiMemory_1', extension: 'png', hold: true);
      await db().delete(db().mediaItems).go();
      queue.release(held);
      await queue.drain();

      var row = (await rows()).single;
      expect((row.fileName, row.recordId, row.kind), (held, 'aiMemory_1', 'picture'));
      expect(row.savedAt, isNotNull);
      expect(row.createdAt, isPositive);

      album.outcomes.add(AlbumFailure.unexpected);
      final stuck = await queue.addBytes(png, recordId: 'a_2', extension: 'png');
      await queue.drain();
      await db().delete(db().mediaItems).go();
      await queue.discard(stuck);

      row = (await rows()).single;
      expect((row.fileName, row.recordId), (stuck, 'a_2'));
      expect(row.discardReason, AlbumDiscardReason.family.name);
      expect((await queue.stored([stuck]))[stuck]!.state, AlbumItemState.discarded);
    });
  });

  test('檔名拿得回活動紀錄 id', () {
    expect(AlbumQueue.recordIdOf('kenkou_1761234567890123_1761234567999.png'),
        'kenkou_1761234567890123');
  });
}
