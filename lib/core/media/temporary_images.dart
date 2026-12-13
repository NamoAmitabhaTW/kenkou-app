import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path_provider/path_provider.dart';

import '../debug_log.dart';

const kTemporaryImageMinAge = Duration(hours: 1);

const _uuidPattern = r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
const _imageExtensions = r'(?:jpe?g|png|gif|webp|heic|heif)';

final _uuidName = RegExp('^$_uuidPattern\$', caseSensitive: false);
final _imageFileName = RegExp('\\.$_imageExtensions\$', caseSensitive: false);

final _leftoverFileNames = <RegExp>[
  RegExp(r'^image_picker_.+\.(?:jpe?g|png|gif)$', caseSensitive: false),
  RegExp('^scaled_.+\\.$_imageExtensions\$', caseSensitive: false),
  RegExp(r'^CAP\d+\.jpg$'),
  RegExp('^$_uuidPattern\\d+\\.(?:jpe?g|png)\$', caseSensitive: false),
];

final _cameraPictureName = RegExp('^CAP_$_uuidPattern\\.\\w+\$', caseSensitive: false);

Future<List<Directory>> temporaryRoots() async {
  final roots = <Directory>[];
  final seen = <String>{};
  void add(Directory directory) {
    if (seen.add(directory.path)) roots.add(directory);
  }

  try {
    add(await getTemporaryDirectory());
  } catch (error) {
    debugLog('TEMP', '取不到暫存資料夾:$error');
  }
  add(Directory.systemTemp);
  return roots;
}

String _baseName(String path) => path.split('/').last;

bool _isWithin(String rootPath, String path) =>
    path.startsWith(rootPath.endsWith('/') ? rootPath : '$rootPath/');

Future<bool> _isInsideAny(Iterable<Directory> roots, String path) async {
  for (final root in roots) {
    if (_isWithin(root.path, path)) return true;
    try {
      final realRoot = await root.resolveSymbolicLinks();
      final realParent = await File(path).parent.resolveSymbolicLinks();
      if (_isWithin(realRoot, '$realParent/${_baseName(path)}')) return true;
    } catch (_) {
    }
  }
  return false;
}

Future<Uint8List> readAndDeleteTemporaryImage(XFile photo, {Iterable<Directory>? roots}) async {
  try {
    return await photo.readAsBytes();
  } finally {
    await deleteTemporaryImage(photo.path, roots: roots);
  }
}

Future<void> deleteTemporaryImage(String path, {Iterable<Directory>? roots}) async {
  try {
    final searchRoots = roots ?? await temporaryRoots();
    if (!await _isInsideAny(searchRoots, path)) {
      debugLog('TEMP', '不在暫存資料夾,不刪:${_baseName(path)}');
      return;
    }
    final file = File(path);
    if (await file.exists()) await file.delete();
    final parent = file.parent;
    if (_uuidName.hasMatch(_baseName(parent.path)) &&
        await _isInsideAny(searchRoots, parent.path) &&
        await parent.exists() &&
        await parent.list().isEmpty) {
      await parent.delete();
    }
  } catch (error) {
    debugLog('TEMP', '暫存照片刪不掉:$error');
  }
}

Future<int> sweepTemporaryImages({
  Iterable<Directory>? roots,
  Iterable<RegExp> extraFileNames = const [],
  Duration minAge = kTemporaryImageMinAge,
  DateTime? now,
}) async {
  final cutoff = (now ?? DateTime.now()).subtract(minAge);
  final fileNames = [..._leftoverFileNames, ...extraFileNames];
  var deleted = 0;
  for (final root in roots ?? await temporaryRoots()) {
    try {
      if (!await root.exists()) continue;
      await for (final entity in root.list(followLinks: false)) {
        deleted += await _sweepEntity(entity, fileNames, extraFileNames.toList(), cutoff);
      }
    } catch (error) {
      debugLog('TEMP', '掃暫存資料夾失敗:$error');
    }
  }
  if (deleted > 0) debugLog('TEMP', '補刪 $deleted 個暫存照片');
  return deleted;
}

Future<int> _sweepEntity(
  FileSystemEntity entity,
  List<RegExp> fileNames,
  List<RegExp> extraFileNames,
  DateTime cutoff,
) async {
  final name = _baseName(entity.path);
  try {
    if (entity is File) {
      if (!fileNames.any((pattern) => pattern.hasMatch(name))) return 0;
      if ((await entity.stat()).modified.isAfter(cutoff)) return 0;
      await entity.delete();
      return 1;
    }
    if (entity is! Directory) return 0;
    if (name == 'camera') {
      return await _sweepFiles(Directory('${entity.path}/pictures'), [_cameraPictureName], cutoff);
    }
    if (name == 'share_plus') return await _sweepFiles(entity, extraFileNames, cutoff);
    if (!_uuidName.hasMatch(name)) return 0;
    final children = await entity.list(followLinks: false).toList();
    final onlyImages = children.every(
        (child) => child is File && _imageFileName.hasMatch(_baseName(child.path)));
    if (!onlyImages) return 0;
    var newest = (await entity.stat()).modified;
    if (children.isNotEmpty) {
      newest = DateTime.fromMillisecondsSinceEpoch(0);
      for (final child in children) {
        final modified = (await child.stat()).modified;
        if (modified.isAfter(newest)) newest = modified;
      }
    }
    if (newest.isAfter(cutoff)) return 0;
    await entity.delete(recursive: true);
    return 1;
  } catch (error) {
    debugLog('TEMP', '暫存項目刪不掉:$name $error');
    return 0;
  }
}

Future<int> _sweepFiles(Directory directory, List<RegExp> fileNames, DateTime cutoff) async {
  if (!await directory.exists()) return 0;
  var deleted = 0;
  await for (final entity in directory.list(followLinks: false)) {
    if (entity is! File || !fileNames.any((pattern) => pattern.hasMatch(_baseName(entity.path)))) continue;
    if ((await entity.stat()).modified.isAfter(cutoff)) continue;
    await entity.delete();
    deleted++;
  }
  return deleted;
}
