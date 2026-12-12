import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';

class PhotoDescription {
  const PhotoDescription({
    required this.description,
    required this.firstChoice,
    required this.questions,
    required this.askFamily,
  });

  final String description;
  final List<String> firstChoice;
  final List<String> questions;
  final String askFamily;
}

class PhotoService {
  HttpsCallable get _callable =>
      FirebaseFunctions.instanceFor(region: 'asia-east1').httpsCallable(
        'describePhoto',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 60)),
      );

  Future<String> describeItem(Uint8List jpeg, String name) async {
    final result = await _callable.call({
      'kind': 'item',
      'image': {'data': base64Encode(jpeg), 'mimeType': 'image/jpeg'},
      'treasure': name,
    });
    final body = Map<String, Object?>.from(result.data as Map);
    return body['look'] as String? ?? '';
  }

  Future<({bool match, bool clear, String seen})> checkTreasure(
      Uint8List jpeg, String name) async {
    final result = await _callable.call({
      'kind': 'treasure',
      'image': {'data': base64Encode(jpeg), 'mimeType': 'image/jpeg'},
      'treasure': name,
    });
    final body = Map<String, Object?>.from(result.data as Map);
    return (
      match: body['match'] == true,
      clear: body['clear'] == true,
      seen: body['seen'] as String? ?? '',
    );
  }

  Future<PhotoDescription> describeMemory(
    Uint8List jpeg, {
    String note = '',
    String avoid = '',
  }) async {
    final result = await _callable.call({
      'kind': 'memory',
      'image': {'data': base64Encode(jpeg), 'mimeType': 'image/jpeg'},
      'note': note,
      'avoid': avoid,
    });
    final body = Map<String, Object?>.from(result.data as Map);
    List<String> strings(Object? value) =>
        (value as List<Object?>? ?? []).whereType<String>().toList();
    return PhotoDescription(
      description: body['description'] as String? ?? '',
      firstChoice: strings(body['firstChoice']),
      questions: strings(body['questions']),
      askFamily: body['askFamily'] as String? ?? '',
    );
  }
}
