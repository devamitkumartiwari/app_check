import 'package:meta/meta.dart';

/// A lenient, SemVer-aware version name such as `1.4.0`, `2.1`, `v3.0.0-beta.2+45`.
///
/// Comparison rules:
/// * Whitespace is trimmed, a leading `v`/`V` is dropped, `+build` metadata is ignored.
/// * Trailing zero components are ignored: `1.2 == 1.2.0`.
/// * Core components compare numerically when both are numbers, otherwise with a
///   numeric-aware ("natural") string comparison.
/// * A release is newer than a pre-release with the same core: `3.1.0 > 3.1.0-dev.1`.
/// * Pre-release identifiers compare per SemVer: numeric < alphanumeric, numeric
///   identifiers numerically, fewer identifiers < more when all shared ones are equal.
/// * A version with no numeric core (e.g. `""`, `dev`) is older than any numeric one.
///
/// Versions do not have to be strict SemVer: `2.1.0.3` and `1.0b` are accepted.
@immutable
final class AppVersion implements Comparable<AppVersion> {
  const AppVersion._(this.raw, this._core, this._pre, this.build);

  /// Parses [input]. Never throws; any string yields a comparable version.
  factory AppVersion.parse(String input) {
    var text = input.trim();
    if (text.length > 1 && (text[0] == 'v' || text[0] == 'V') && _isDigit(text.codeUnitAt(1))) {
      text = text.substring(1);
    }
    String? build;
    final plus = text.indexOf('+');
    if (plus >= 0) {
      build = text.substring(plus + 1);
      text = text.substring(0, plus);
    }
    String? pre;
    final dash = text.indexOf('-');
    if (dash >= 0) {
      pre = text.substring(dash + 1);
      text = text.substring(0, dash);
    }
    final core = <Object>[
      for (final part in text.split('.'))
        if (_clean(part).isNotEmpty) _token(_clean(part)),
    ];
    while (core.length > 1 && core.last == 0) {
      core.removeLast();
    }
    final preTokens = <Object>[
      if (pre != null)
        for (final part in pre.split(RegExp(r'[.\-]')))
          if (_clean(part).isNotEmpty) _token(_clean(part)),
    ];
    return AppVersion._(
      input,
      List.unmodifiable(core),
      List.unmodifiable(preTokens),
      (build == null || build.isEmpty) ? null : build,
    );
  }

  /// The original input.
  final String raw;

  /// Build metadata after `+`, if any (ignored for comparison).
  final String? build;

  final List<Object> _core;
  final List<Object> _pre;

  /// True when the core contains at least one number and nothing else.
  bool get isNumeric => _core.isNotEmpty && _core.every((e) => e is int);

  /// True for an empty or whitespace-only input.
  bool get isEmpty => _core.isEmpty && _pre.isEmpty;

  bool get isPreRelease => _pre.isNotEmpty;

  int get major => _numberAt(0);
  int get minor => _numberAt(1);
  int get patch => _numberAt(2);

  /// Normalized text, e.g. `1.2` for `v1.2.0+7`.
  String get normalized {
    final core = _core.isEmpty ? '' : _core.join('.');
    return _pre.isEmpty ? core : '$core-${_pre.join('.')}';
  }

  /// True if [candidate] is strictly newer than [current].
  static bool isNewer(String candidate, String current) => AppVersion.parse(candidate) > AppVersion.parse(current);

  int _numberAt(int i) => i < _core.length && _core[i] is int ? _core[i] as int : 0;

  @override
  int compareTo(AppVersion other) {
    // Non-numeric cores are older than numeric ones.
    final aNum = _core.any((e) => e is int);
    final bNum = other._core.any((e) => e is int);
    if (aNum != bNum) return aNum ? 1 : -1;

    final length = _core.length > other._core.length ? _core.length : other._core.length;
    for (var i = 0; i < length; i++) {
      final a = i < _core.length ? _core[i] : 0;
      final b = i < other._core.length ? other._core[i] : 0;
      final c = _compareToken(a, b, numericFirst: false);
      if (c != 0) return c;
    }
    // Same core: a release beats a pre-release.
    if (_pre.isEmpty && other._pre.isEmpty) return 0;
    if (_pre.isEmpty) return 1;
    if (other._pre.isEmpty) return -1;
    final preLength = _pre.length < other._pre.length ? _pre.length : other._pre.length;
    for (var i = 0; i < preLength; i++) {
      final c = _compareToken(_pre[i], other._pre[i], numericFirst: true);
      if (c != 0) return c;
    }
    return _pre.length.compareTo(other._pre.length);
  }

  bool operator >(AppVersion other) => compareTo(other) > 0;
  bool operator <(AppVersion other) => compareTo(other) < 0;
  bool operator >=(AppVersion other) => compareTo(other) >= 0;
  bool operator <=(AppVersion other) => compareTo(other) <= 0;

  @override
  bool operator ==(Object other) => other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode {
    // Must agree with ==: a non-numeric core with a numeric one never compares equal,
    // and trailing zeros are already stripped.
    return Object.hash(
      Object.hashAll(_core.map((e) => e is String ? e.toLowerCase() : e)),
      Object.hashAll(_pre.map((e) => e is String ? e.toLowerCase() : e)),
    );
  }

  @override
  String toString() => normalized.isEmpty ? raw : normalized;

  static bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

  static String _clean(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');

  static Object _token(String s) => int.tryParse(s) ?? s;

  /// [numericFirst] is SemVer pre-release ordering (numbers sort before words).
  static int _compareToken(Object a, Object b, {required bool numericFirst}) {
    if (a is int && b is int) return a.compareTo(b);
    if (a is int && b is String) return numericFirst ? -1 : _natural('$a', b);
    if (a is String && b is int) return numericFirst ? 1 : _natural(a, '$b');
    return _natural(a as String, b as String);
  }

  /// Numeric-aware, case-insensitive comparison: `rc2 < rc10`, `1b < 1c`.
  static int _natural(String a, String b) {
    final re = RegExp(r'\d+|\D+');
    final pa = re.allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
    final pb = re.allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();
    for (var i = 0; i < pa.length && i < pb.length; i++) {
      final na = int.tryParse(pa[i]);
      final nb = int.tryParse(pb[i]);
      final c = (na != null && nb != null) ? na.compareTo(nb) : pa[i].compareTo(pb[i]);
      if (c != 0) return c;
    }
    return pa.length.compareTo(pb.length);
  }
}
