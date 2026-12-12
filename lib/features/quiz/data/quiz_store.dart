import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/debug_log.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/storage/safe_file.dart';
import '../domain/bank.dart';
import '../domain/cloud_bank.dart';
import '../domain/question.dart';
import 'quiz_cloud_source.dart';

enum QuizCloudUpdate {
  updated,

  current,

  empty,

  failed,
}

class QuizMediaDirs {
  const QuizMediaDirs({required this.family, required this.cloud});

  final String family;
  final String cloud;

  String folderOf(QuizQuestion question) => question.fromCloud ? cloud : family;

  String? imagePath(QuizQuestion question) {
    final fileName = question.imageFile;
    return fileName == null ? null : '${folderOf(question)}/$fileName';
  }
}

class QuizStore {
  QuizStore({AppDatabase? database}) : _database = database;

  static const _folder = 'quiz';
  static const _cloudFolder = 'quiz_cloud';

  final AppDatabase? _database;
  AppDatabase get _db => _database ?? AppDatabase.shared;

  Directory? _cachedDir;
  Directory? _cachedCloudDir;

  Future<Directory> directory() async {
    final cached = _cachedDir;
    if (cached != null) return cached;
    return _cachedDir = await _folderIn(_folder);
  }

  Future<Directory> cloudDirectory() async {
    final cached = _cachedCloudDir;
    if (cached != null) return cached;
    return _cachedCloudDir = await _folderIn(_cloudFolder);
  }

  Future<Directory> _folderIn(String name) async {
    final support = await getApplicationSupportDirectory();
    final folder = Directory('${support.path}/$name');
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    return folder;
  }

  Future<QuizMediaDirs> mediaDirs() async => QuizMediaDirs(
        family: (await directory()).path,
        cloud: (await cloudDirectory()).path,
      );

  Future<String> resolve(String fileName) async =>
      '${(await directory()).path}/$fileName';

  Future<QuizBank> load() async {
    final family = await _read();
    final bank = family.withCloud(await _readCloudQuestions());
    return bank.withMissingMedia(await missingFiles(bank.questions));
  }

  Future<int> peekQuestionsPerRound() async => (await _read()).questionsPerRound;

  Future<QuizBank> _mutateFamily(QuizBank Function(QuizBank bank) change) =>
      _db.transaction(() async {
        final stored = await _read();
        final bank = change(stored);
        if (!identical(bank, stored)) await _write(bank);
        return bank;
      });

  Future<QuizBank> _mutate(QuizBank Function(QuizBank bank) change) async {
    final family = await _mutateFamily(change);
    return family.withCloud(await _readCloudQuestions());
  }

  Future<QuizBank> _read() async {
    final meta = await _db.readKv(KvKeys.quiz);
    final rows = await (_db.select(_db.quizQuestions)
          ..orderBy([(table) => OrderingTerm(expression: table.position)]))
        .get();
    final questions = <QuizQuestion>[];
    for (final row in rows) {
      try {
        questions.add(QuizQuestion.fromJson(jsonDecode(row.json) as Map<String, Object?>));
      } catch (e) {
        debugLog('STORE', '題目 ${row.id} 讀不出來,略過:$e');
      }
    }
    final settings = meta is Map<String, Object?> ? meta : const <String, Object?>{};
    final base = QuizBank.fromJson({...settings, 'version': kBankSchemaVersion});
    return QuizBank(
      questions: questions,
      secondsPerQuestion: base.secondsPerQuestion,
      questionsPerRound: base.questionsPerRound,
    );
  }

  Future<void> _write(QuizBank bank) async {
    await _db.writeKv(KvKeys.quiz, {
      'secondsPerQuestion': bank.secondsPerQuestion,
      'questionsPerRound': bank.questionsPerRound,
    });
    await _db.delete(_db.quizQuestions).go();
    await _db.batch((batch) => batch.insertAll(
          _db.quizQuestions,
          [
            for (final (i, question) in bank.questions.indexed)
              QuizQuestionsCompanion.insert(
                id: question.id,
                position: i,
                json: jsonEncode(question.toJson()),
              ),
          ],
          mode: InsertMode.insertOrReplace,
        ));
  }

  Future<QuizBank> save(QuizQuestion question) => _mutate((bank) {
        final exists = bank.questions.any((existing) => existing.id == question.id);
        return exists ? bank.replacing(question) : bank.adding(question);
      });

  Future<QuizBank> deleteQuestion(String id) async {
    final removed = <QuizQuestion>[];
    final bank = await _mutate((bank) {
      removed.addAll(bank.questions.where((question) => question.id == id));
      return bank.removing(id);
    });
    for (final question in removed) {
      for (final fileName in question.mediaFiles) {
        await deleteFile(fileName);
      }
    }
    return bank;
  }

  Future<QuizBank> markAsked(Iterable<String> ids) async {
    final asked = ids.toSet();
    await _markCloudAsked(asked);
    return _mutate((bank) => bank.markAsked(asked));
  }

  Future<QuizBank> setSeconds(int seconds) =>
      _mutate((bank) => bank.withSeconds(seconds));

  Future<QuizBank> setRoundSize(int count) =>
      _mutate((bank) => bank.withRoundSize(count));

  Future<String> importImage(File source, String questionId) async {
    final fileName = imageFileNameFor(questionId);
    await SafeFile(await resolve(fileName)).copyFrom(source);
    return fileName;
  }

  String imageFileNameFor(String questionId) => '${questionId}_image.jpg';

  Future<String> audioPathFor(String questionId) async =>
      '${(await directory()).path}/${audioFileNameFor(questionId)}';

  String audioFileNameFor(String questionId) => '${questionId}_audio.m4a';

  Future<void> deleteFile(String fileName) async {
    final file = File(await resolve(fileName));
    if (await file.exists()) await file.delete();
  }

  Future<Set<String>> missingFiles(Iterable<QuizQuestion> questions) async {
    final dirs = await mediaDirs();
    return {
      for (final question in questions)
        for (final fileName in question.mediaFiles)
          if (!await File('${dirs.folderOf(question)}/$fileName').exists()) fileName,
    };
  }

  Future<QuizCloudUpdate> updateFromCloud(
    QuizCloudSource source, {
    void Function(int done, int total)? onImageProgress,
  }) async {
    try {
      final stored = await _readCloud();
      final remote = await source.version();
      if (remote == null) return QuizCloudUpdate.failed;

      final cloudPath = (await cloudDirectory()).path;
      if (stored != null &&
          remote <= stored.version &&
          (await _missingCloudImages(cloudPath, stored)).isEmpty) {
        return QuizCloudUpdate.current;
      }
      if (stored == null && remote == 0) return QuizCloudUpdate.empty;

      final bank = await source.bank();
      if (bank == null) return QuizCloudUpdate.failed;

      final missing = await _missingCloudImages(cloudPath, bank);
      if (missing.isNotEmpty) onImageProgress?.call(0, missing.length);
      for (final (i, name) in missing.indexed) {
        final bytes = await source.image(name);
        if (bytes == null || bytes.isEmpty) {
          debugLog('QUIZ', '雲端題庫的圖 $name 下載不到,這次不更新');
          return QuizCloudUpdate.failed;
        }
        await SafeFile('$cloudPath/$name').writeBytes(bytes);
        onImageProgress?.call(i + 1, missing.length);
      }

      await _db.transaction(() async {
        await _db.writeKv(KvKeys.quizCloud, bank.toJson());
        final ids = {for (final question in bank.questions) question.id};
        final asked = await _readAsked();
        await _db.writeKv(KvKeys.quizCloudAsked, {
          for (final entry in asked.entries)
            if (ids.contains(entry.key)) entry.key: entry.value,
        });
      });
      await _pruneCloudFiles(cloudPath, bank.imageFiles);
      debugLog('QUIZ', '雲端題庫更新到第 ${bank.version} 版(${bank.questions.length} 題)');
      return QuizCloudUpdate.updated;
    } catch (e) {
      debugLog('QUIZ', '更新雲端題庫失敗:$e');
      return QuizCloudUpdate.failed;
    }
  }

  Future<List<String>> _missingCloudImages(String cloudPath, CloudBank bank) async => [
        for (final name in bank.imageFiles)
          if (!await _hasFile('$cloudPath/$name')) name,
      ];

  Future<bool> _hasFile(String path) async {
    final file = File(path);
    return await file.exists() && await file.length() > 0;
  }

  Future<void> _pruneCloudFiles(String cloudPath, Set<String> keep) async {
    await for (final entity in Directory(cloudPath).list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (keep.contains(name)) continue;
      try {
        await entity.delete();
      } catch (e) {
        debugLog('QUIZ', '雲端題庫的舊檔 $name 刪不掉:$e');
      }
    }
  }

  Future<CloudBank?> _readCloud() async {
    final raw = await _db.readKv(KvKeys.quizCloud);
    if (raw is! Map) return null;
    try {
      return CloudBank.fromJson(raw);
    } catch (e) {
      debugLog('STORE', '雲端題庫讀不出來,當作沒下載過:$e');
      return null;
    }
  }

  Future<Map<String, int>> _readAsked() async {
    final raw = await _db.readKv(KvKeys.quizCloudAsked);
    if (raw is! Map) return {};
    return {
      for (final entry in raw.entries)
        if (entry.key is String && entry.value is int) entry.key as String: entry.value as int,
    };
  }

  Future<List<QuizQuestion>> _readCloudQuestions() async {
    final bank = await _readCloud();
    if (bank == null) return const [];
    final asked = await _readAsked();
    return [for (final question in bank.questions) question.toQuestion(askedCount: asked[question.id] ?? 0)];
  }

  Future<void> _markCloudAsked(Set<String> ids) => _db.transaction(() async {
        final bank = await _readCloud();
        if (bank == null) return;
        final cloudIds = {for (final question in bank.questions) question.id};
        final hit = ids.intersection(cloudIds);
        if (hit.isEmpty) return;
        final asked = await _readAsked();
        for (final id in hit) {
          asked[id] = (asked[id] ?? 0) + 1;
        }
        await _db.writeKv(KvKeys.quizCloudAsked, asked);
      });
}
