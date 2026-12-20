// ignore_for_file: avoid_positional_boolean_parameters

/// Value conversions used by generated mappers. Public so generated code in
/// user packages can call it.
abstract final class SqlCodec {
  /// Reads a boolean column (`0`/`1`, `true`/`false`, `'1'`, `'true'`).
  static bool? toBool(Object? v) {
    if (v == null) {
      return null;
    }
    if (v is bool) {
      return v;
    }
    if (v is num) {
      return v != 0;
    }
    final String s = v.toString().toLowerCase();
    return s == '1' || s == 'true';
  }

  /// Writes a boolean column as `1`/`0` (null stays null).
  static int? fromBool(bool? v) => v == null ? null : (v ? 1 : 0);

  /// Reads a date column stored as epoch milliseconds. Also understands the
  /// text produced by SQLite's `CURRENT_TIMESTAMP` (UTC, `YYYY-MM-DD HH:MM:SS`)
  /// and ISO-8601 strings, so legacy rows keep loading.
  static DateTime? toDate(Object? v) {
    if (v == null) {
      return null;
    }
    if (v is int) {
      return DateTime.fromMillisecondsSinceEpoch(v);
    }
    if (v is num) {
      return DateTime.fromMillisecondsSinceEpoch(v.toInt());
    }
    final String s = v.toString().trim();
    final int? asInt = int.tryParse(s);
    if (asInt != null) {
      return DateTime.fromMillisecondsSinceEpoch(asInt);
    }
    final bool hasZone = RegExp(r'(Z|[+-]\d\d(:?\d\d)?)$').hasMatch(s);
    return DateTime.tryParse(hasZone ? s : '${s.replaceFirst(' ', 'T')}Z');
  }

  /// Writes a date column as epoch milliseconds.
  static int? fromDate(DateTime? v) => v?.millisecondsSinceEpoch;
}
