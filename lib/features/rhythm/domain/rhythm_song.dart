class RhythmSong {
  const RhythmSong({
    required this.id,
    required this.title,
    required this.movements,
  });

  final String id;
  final String title;
  final String movements;

  String get timelineAsset => 'assets/music/$id.json';
}

const rhythmSongs = [
  RhythmSong(
    id: 'move1',
    title: '動一動①',
    movements: '舉左手、舉右手、張開雙臂、拍手、雙手舉高高',
  ),
  RhythmSong(
    id: 'move2',
    title: '動一動②',
    movements: '雙手摸肩膀、身體往左彎、身體往右彎、張開雙臂、拍手',
  ),
];
