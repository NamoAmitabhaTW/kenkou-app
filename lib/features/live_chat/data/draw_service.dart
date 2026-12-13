import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';

class DrawnImage {
  const DrawnImage({required this.base64Data, required this.mimeType});

  final String base64Data;
  final String mimeType;

  Uint8List get bytes => base64Decode(base64Data);
}

class DrawService {
  HttpsCallable get _callable =>
      FirebaseFunctions.instanceFor(region: 'asia-east1').httpsCallable(
        'drawPicture',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 90)),
      );

  Future<DrawnImage> draw(String prompt) =>
      _call({'kind': 'draw', 'prompt': prompt});

  Future<DrawnImage> memory(String prompt) =>
      _call({'kind': 'memory', 'prompt': prompt});

  Future<DrawnImage> edit(String instruction, DrawnImage previous) => _call({
        'kind': 'edit',
        'instruction': instruction,
        'image': {'data': previous.base64Data, 'mimeType': previous.mimeType},
      });

  Future<DrawnImage> _call(Map<String, Object?> data) async {
    final result = await _callable.call(data);
    final body = Map<String, Object?>.from(result.data as Map);
    return DrawnImage(
      base64Data: body['image'] as String,
      mimeType: body['mimeType'] as String? ?? 'image/jpeg',
    );
  }
}
