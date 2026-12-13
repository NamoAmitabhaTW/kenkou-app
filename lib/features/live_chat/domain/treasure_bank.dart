import 'dart:math';

import 'treasure_activity.dart';

const kTreasureBankSchemaVersion = 1;

class SavedTreasure {
  const SavedTreasure({
    required this.id,
    required this.name,
    this.look = '',
    this.photoFile,
    this.timesUsed = 0,
  });

  final String id;
  final String name;
  final String look;
  final String? photoFile;

  final int timesUsed;

  static String newId([Random? random]) =>
      '${DateTime.now().microsecondsSinceEpoch}'
      '${(random ?? Random()).nextInt(1 << 20).toRadixString(36)}';

  SavedTreasure copyWith({
    String? name,
    String? look,
    String? photoFile,
    bool clearPhoto = false,
    int? timesUsed,
  }) =>
      SavedTreasure(
        id: id,
        name: name ?? this.name,
        look: look ?? this.look,
        photoFile: clearPhoto ? null : (photoFile ?? this.photoFile),
        timesUsed: timesUsed ?? this.timesUsed,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (look.isNotEmpty) 'look': look,
        if (photoFile != null) 'photoFile': photoFile,
        'timesUsed': timesUsed,
      };

  static SavedTreasure? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    if (id is! String || name is! String) return null;
    if (TreasureActivity.nameProblem(name) != null) return null;
    final look = json['look'];
    final photo = json['photoFile'];
    final used = json['timesUsed'];
    return SavedTreasure(
      id: id,
      name: name,
      look: look is String && look.runes.length <= TreasureActivity.lookLimit
          ? look
          : '',
      photoFile: photo is String && photo.isNotEmpty ? photo : null,
      timesUsed: used is int && used > 0 ? used : 0,
    );
  }
}

class TreasureBank {
  const TreasureBank(this.items);

  const TreasureBank.empty() : items = const [];

  final List<SavedTreasure> items;

  bool get isEmpty => items.isEmpty;

  SavedTreasure? byId(String id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  SavedTreasure? byName(String name) {
    for (final item in items) {
      if (item.name == name) return item;
    }
    return null;
  }

  List<SavedTreasure> draw({int count = TreasureActivity.count, Random? random}) {
    final generator = random ?? Random();
    final keyed = [for (final item in items) (item, generator.nextDouble())];
    keyed.sort((a, b) {
      final byUse = a.$1.timesUsed.compareTo(b.$1.timesUsed);
      return byUse != 0 ? byUse : a.$2.compareTo(b.$2);
    });
    return [for (final (item, _) in keyed.take(count)) item];
  }

  TreasureBank put(SavedTreasure treasure) {
    final index = items.indexWhere((item) => item.id == treasure.id);
    if (index < 0) return TreasureBank([treasure, ...items]);
    return TreasureBank([...items]..[index] = treasure);
  }

  TreasureBank remove(String id) =>
      TreasureBank([for (final item in items) if (item.id != id) item]);

  TreasureBank markUsed(Iterable<String> ids) {
    final used = ids.toSet();
    return TreasureBank([
      for (final item in items)
        used.contains(item.id) ? item.copyWith(timesUsed: item.timesUsed + 1) : item,
    ]);
  }

  Map<String, Object?> toJson() => {
        'schemaVersion': kTreasureBankSchemaVersion,
        'items': [for (final item in items) item.toJson()],
      };

  factory TreasureBank.fromJson(Map<String, Object?> json) {
    if (json['schemaVersion'] != kTreasureBankSchemaVersion) {
      return const TreasureBank.empty();
    }
    final raw = json['items'];
    if (raw is! List) return const TreasureBank.empty();
    final seen = <String>{};
    return TreasureBank([
      for (final item in raw.map(SavedTreasure.fromJson))
        if (item != null && seen.add(item.id)) item,
    ]);
  }
}
