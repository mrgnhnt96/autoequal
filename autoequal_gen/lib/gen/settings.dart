import 'settings_interface.dart';

class Settings implements SettingsInterface {
  const Settings({
    required this.includeGetters,
    required this.autoInclude,
    required this.exclude,
    required this.include,
  });

  const Settings.defaults({
    this.includeGetters = false,
    this.autoInclude = false,
    this.exclude = const [],
    this.include = const [],
  });

  factory Settings.fromJson(Map json) {
    final settings = _settingsFromJson(json);

    final patterns = <String, List<String>>{};

    for (var e in settings.exclude) {
      patterns.putIfAbsent(e, () => []).add('exclude');
    }
    for (var e in settings.include) {
      patterns.putIfAbsent(e, () => []).add('include');
    }

    // make sure that the priorities patterns are valid regex
    for (final MapEntry(key: pattern, value: locations) in patterns.entries) {
      try {
        RegExp(pattern);
      } catch (error) {
        throw ArgumentError.value(
          pattern,
          'Found in ${locations.join(',')}',
          error,
        );
      }
    }
    return settings;
  }

  Map<String, dynamic> toJson() => _settingsToJson(this);

  @override
  final bool autoInclude;

  @override
  final List<String> exclude;

  @override
  final List<String> include;

  @override
  final bool includeGetters;
}

Settings _settingsFromJson(Map json) => Settings.defaults(
  includeGetters: json['include_getters'] as bool? ?? false,
  autoInclude: json['auto_include'] as bool? ?? false,
  exclude:
      (json['exclude'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const [],
  include:
      (json['include'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const [],
);

Map<String, dynamic> _settingsToJson(Settings instance) => <String, dynamic>{
  'auto_include': instance.autoInclude,
  'exclude': instance.exclude,
  'include': instance.include,
  'include_getters': instance.includeGetters,
};
