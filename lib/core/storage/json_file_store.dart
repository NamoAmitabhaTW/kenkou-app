import '../debug_log.dart';
import 'app_database.dart';

abstract class JsonFileStore<T> {
  const JsonFileStore();

  String get folder;

  T get defaults;

  T fromJson(Map<String, Object?> json);
  Map<String, Object?> toJson(T value);

  String get _key => KvKeys.settings(folder);

  Future<T> load() async {
    try {
      final json = await AppDatabase.shared.readKv(_key);
      return json is Map<String, Object?> ? fromJson(json) : defaults;
    } catch (error) {
      debugLog('SETTINGS', '$folder 讀不出來,用預設值:$error');
      return defaults;
    }
  }

  Future<void> save(T value) async {
    await AppDatabase.shared.writeKv(_key, toJson(value));
  }
}
