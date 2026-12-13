import 'dart:convert';

import 'package:flutter/services.dart';

import '../../../core/motion/song_timeline.dart';
import '../domain/rhythm_song.dart';

class SongTimelineRepository {
  const SongTimelineRepository();

  Future<SongTimeline> load(RhythmSong song) async {
    final source = await rootBundle.loadString(song.timelineAsset);
    return SongTimeline.fromMap(
      Map<String, Object?>.from(jsonDecode(source) as Map),
    );
  }
}
