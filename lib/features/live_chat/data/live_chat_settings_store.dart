import '../../../core/storage/json_file_store.dart';

class LiveChatSettings {
  const LiveChatSettings({
    this.elderName = '',
    this.consentVersion = 0,
  });

  static const currentConsentVersion = 2;

  final String elderName;

  final int consentVersion;

  bool get consented => consentVersion >= currentConsentVersion;

  LiveChatSettings copyWith({
    String? elderName,
    int? consentVersion,
  }) =>
      LiveChatSettings(
        elderName: elderName ?? this.elderName,
        consentVersion: consentVersion ?? this.consentVersion,
      );

  factory LiveChatSettings.fromJson(Map<String, Object?> json) => LiveChatSettings(
        elderName: json['elderName'] as String? ?? '',
        consentVersion: json['consentVersion'] as int? ?? 0,
      );

  Map<String, Object?> toJson() => {
        'elderName': elderName,
        'consentVersion': consentVersion,
      };
}

class LiveChatSettingsStore extends JsonFileStore<LiveChatSettings> {
  const LiveChatSettingsStore();

  @override
  String get folder => 'ai';

  @override
  LiveChatSettings get defaults => const LiveChatSettings();

  @override
  LiveChatSettings fromJson(Map<String, Object?> json) => LiveChatSettings.fromJson(json);

  @override
  Map<String, Object?> toJson(LiveChatSettings value) => value.toJson();
}
