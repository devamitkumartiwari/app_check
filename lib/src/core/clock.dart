/// Source of the current time. Inject a fake in tests.
abstract interface class Clock {
  DateTime now();
}

/// Wall-clock time.
final class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}
