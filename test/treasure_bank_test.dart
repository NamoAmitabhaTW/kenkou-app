import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:futuremode2026/core/storage/app_database.dart';
import 'package:futuremode2026/features/live_chat/data/treasure_bank_store.dart';
import 'package:futuremode2026/features/live_chat/domain/treasure_bank.dart';

SavedTreasure t(String id, {int used = 0}) =>
    SavedTreasure(id: id, name: '寶物$id', timesUsed: used);

void main() {
  group('抽題', () {
    test('少找過的先抽;全部找過一輪,才會有寶物出第二次', () {
      var bank = TreasureBank([for (var i = 0; i < 5; i++) t('$i')]);
      final counts = <String, int>{};
      for (var round = 0; round < 10; round++) {
        final picked = bank.draw(random: Random(round));
        expect(picked, hasLength(2));
        expect(picked.map((p) => p.id).toSet(), hasLength(2), reason: '同一場不重複');
        bank = bank.markUsed(picked.map((p) => p.id));
        for (final p in picked) {
          counts[p.id] = (counts[p.id] ?? 0) + 1;
        }
        final used = bank.items.map((i) => i.timesUsed);
        expect(used.reduce(max) - used.reduce(min), lessThanOrEqualTo(1));
      }
      expect(counts.values, everyElement(4));
    });

    test('題庫只有一個寶物時只抽一個;空的題庫抽不到', () {
      expect(TreasureBank([t('a')]).draw(), hasLength(1));
      expect(const TreasureBank.empty().draw(), isEmpty);
    });
  });

  group('存讀', () {
    test('JSON 來回一樣;壞掉、不安全、重複的寶物讀的時候丟掉', () {
      final bank = TreasureBank([
        const SavedTreasure(id: 'a', name: '老相機', look: '黑色、有皮套', photoFile: 'a.jpg', timesUsed: 2),
        t('b'),
      ]);
      final back = TreasureBank.fromJson(bank.toJson());
      expect(back.items.map((i) => i.toJson()), bank.items.map((i) => i.toJson()));

      final messy = TreasureBank.fromJson({
        'schemaVersion': kTreasureBankSchemaVersion,
        'items': [
          {'id': 'x', 'name': '剪刀'},
          {'id': 'y', 'name': ''},
          {'id': 'z'},
          {'id': 'a', 'name': '茶杯', 'timesUsed': -3},
          {'id': 'a', 'name': '重複的茶杯'},
          'oops',
        ],
      });
      expect(messy.items.map((i) => i.name), ['茶杯']);
      expect(messy.items.single.timesUsed, 0);
      expect(TreasureBank.fromJson({'schemaVersion': 99, 'items': []}).isEmpty, isTrue);
    });

    test('put 新增排最前、同一個 id 更新;byName 找同名的', () {
      var bank = TreasureBank([t('a')]).put(t('b'));
      expect(bank.items.map((i) => i.id), ['b', 'a']);
      bank = bank.put(t('a').copyWith(name: '扇子'));
      expect(bank.items.map((i) => i.name), ['寶物b', '扇子']);
      expect(bank.byName('扇子')?.id, 'a');
      expect(bank.remove('a').items.map((i) => i.id), ['b']);
    });

    test('store:照片存在題庫資料夾、刪寶物連照片一起刪;資料庫裡壞掉的一列丟掉', () async {
      final temp = await Directory.systemTemp.createTemp('treasure_bank_test');
      addTearDown(() => temp.delete(recursive: true));
      final store = TreasureBankStore(support: () async => temp);

      expect((await store.load()).isEmpty, isTrue);
      final saved = await store.save(t('a'), photo: Uint8List.fromList([1, 2, 3]));
      final item = saved.items.single;
      expect(item.photoFile, 'a.jpg');
      expect(await (await store.photo(item))!.readAsBytes(), [1, 2, 3]);

      await store.markUsed(['a']);
      expect((await store.load()).items.single.timesUsed, 1);

      await store.save(item, removePhoto: true);
      expect((await store.load()).items.single.photoFile, isNull);
      expect(File('${temp.path}/ai/treasures/a.jpg').existsSync(), isFalse);

      await store.save(t('b'), photo: Uint8List.fromList([9]));
      final b = (await store.load()).byId('b')!;
      await store.delete(b);
      expect((await store.load()).byId('b'), isNull);
      expect(File('${temp.path}/ai/treasures/b.jpg').existsSync(), isFalse);

      final db = AppDatabase.shared;
      await db.into(db.treasures).insert(
          TreasuresCompanion.insert(id: 'broken', position: 9, json: '{壞掉'));
      expect((await TreasureBankStore(support: () async => temp).load()).items.map((i) => i.id),
          ['a']);
    });

    test('store:兩個地方同時改,一個都不少', () async {
      final temp = await Directory.systemTemp.createTemp('treasure_bank_test');
      addTearDown(() => temp.delete(recursive: true));
      final a = TreasureBankStore(support: () async => temp);
      final b = TreasureBankStore(support: () async => temp);

      await Future.wait([
        for (var i = 0; i < 10; i++) (i.isEven ? a : b).save(t('$i')),
      ]);

      expect((await a.load()).items.map((i) => i.id),
          unorderedEquals([for (var i = 0; i < 10; i++) '$i']));
    });
  });
}
