import 'dart:convert';

import 'package:flutter/services.dart';

import '../../../core/motion/song_timeline.dart';

Future<SongTimeline> loadWarmupTimeline() async {
  final source = await rootBundle.loadString('assets/music/warmup.json');
  return SongTimeline.fromMap(
    Map<String, Object?>.from(jsonDecode(source) as Map),
  );
}
