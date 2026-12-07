import 'package:shared_preferences/shared_preferences.dart';

/// Minimal persistent string store used for prompt state (remindLater, skip, last prompt,
/// a remembered required update, install id). Inject your own to use secure storage.
abstract interface class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Volatile store, used in tests and as a fallback when persistence fails.
final class InMemoryKeyValueStore implements KeyValueStore {
  InMemoryKeyValueStore([Map<String, String>? initial]) : _data = {...?initial};

  final Map<String, String> _data;

  /// Read-only view, for assertions in tests.
  Map<String, String> get snapshot => Map.unmodifiable(_data);

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);
}

/// Default store backed by `SharedPreferencesAsync`
/// (NSUserDefaults, DataStore, localStorage or a JSON file depending on platform).
///
/// If the platform store throws (e.g. missing plugin in a unit test), the value is
/// kept in memory for the life of the process so callers never see an exception.
final class SharedPreferencesKeyValueStore implements KeyValueStore {
  SharedPreferencesKeyValueStore({this.prefix = 'appcheck_kit.'});

  final String prefix;
  final InMemoryKeyValueStore _fallback = InMemoryKeyValueStore();
  SharedPreferencesAsync? _prefs;

  SharedPreferencesAsync get _store => _prefs ??= SharedPreferencesAsync();

  @override
  Future<String?> read(String key) async {
    try {
      return await _store.getString('$prefix$key') ?? await _fallback.read(key);
    } on Object {
      return _fallback.read(key);
    }
  }

  @override
  Future<void> write(String key, String value) async {
    await _fallback.write(key, value);
    try {
      await _store.setString('$prefix$key', value);
    } on Object {
      // Kept in memory only.
    }
  }

  @override
  Future<void> delete(String key) async {
    await _fallback.delete(key);
    try {
      await _store.remove('$prefix$key');
    } on Object {
      // Nothing persisted.
    }
  }
}
