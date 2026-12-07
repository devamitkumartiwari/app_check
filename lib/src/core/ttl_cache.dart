import 'clock.dart';

/// In-memory cache whose entries expire after a time-to-live.
final class TtlCache<V> {
  TtlCache({required this.clock});

  final Clock clock;
  final Map<String, ({V value, DateTime expiresAt})> _entries = {};

  V? get(String key) {
    final entry = _entries[key];
    if (entry == null) return null;
    if (!clock.now().isBefore(entry.expiresAt)) {
      _entries.remove(key);
      return null;
    }
    return entry.value;
  }

  void put(String key, V value, Duration ttl) {
    if (ttl <= Duration.zero) return;
    _entries[key] = (value: value, expiresAt: clock.now().add(ttl));
  }

  void invalidate(String key) => _entries.remove(key);

  void clear() => _entries.clear();

  Iterable<String> get keys => _entries.keys;
}
