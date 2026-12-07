/// Deduplicates concurrent calls: while a call for a key is running, other callers
/// for the same key receive the same Future instead of starting new work.
final class SingleFlight<T> {
  final Map<String, Future<T>> _inFlight = {};

  bool isRunning(String key) => _inFlight.containsKey(key);

  Future<T> run(String key, Future<T> Function() task) {
    final existing = _inFlight[key];
    if (existing != null) return existing;
    // Block body on purpose: returning the removed Future from whenComplete would make
    // the future wait on itself (deadlock).
    final future = Future<T>.sync(task).whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = future;
    return future;
  }
}
