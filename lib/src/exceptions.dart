import 'package:sqlite3/common.dart' show SqliteException;

/// An exception thrown when an error occurs in the SQL engine operations.
///
/// Specific failures are reported through subclasses ([SqlConstraintException],
/// [SqlBusyException], [SqlDatabaseClosedException], [SqlMigrationException]),
/// so existing `on SqlEngineException` handlers keep working while new code can
/// react to a precise cause:
///
/// ```dart
/// try {
///   await db.insertUser(user);
/// } on SqlConstraintException catch (e) {
///   if (e.kind == SqlConstraintKind.unique) { /* already exists */ }
/// }
/// ```
class SqlEngineException implements Exception {
  /// A message describing the error.
  final String message;

  /// The original error that caused this exception (if any).
  final Object? cause;

  /// Creates a [SqlEngineException] with a given [message] and optional [cause].
  SqlEngineException(this.message, [this.cause]);

  /// Wraps [cause] in the most specific [SqlEngineException] subtype.
  ///
  /// An existing [SqlEngineException] is returned unchanged so that typed
  /// errors survive being rethrown through several layers.
  factory SqlEngineException.wrap(String message, Object cause) {
    if (cause is SqlEngineException) {
      return cause;
    }
    if (cause is SqliteException) {
      final int primary = cause.extendedResultCode & 0xff;
      if (primary == 19) {
        return SqlConstraintException(
          message,
          cause,
          SqlConstraintKind.fromExtendedCode(cause.extendedResultCode),
        );
      }
      if (primary == 5 || primary == 6) {
        return SqlBusyException(message, cause);
      }
    }
    return SqlEngineException(message, cause);
  }

  @override
  String toString() =>
      'SqlEngineException: $message ${cause != null ? "Cause: $cause" : ""}';
}

/// The kind of constraint that was violated in a [SqlConstraintException].
enum SqlConstraintKind {
  /// A `UNIQUE` constraint failed.
  unique,

  /// A `PRIMARY KEY` constraint failed.
  primaryKey,

  /// A `NOT NULL` constraint failed.
  notNull,

  /// A `FOREIGN KEY` constraint failed.
  foreignKey,

  /// A `CHECK` constraint failed.
  check,

  /// Any other constraint failure.
  other;

  /// Maps a SQLite extended result code to a [SqlConstraintKind].
  static SqlConstraintKind fromExtendedCode(int code) {
    switch (code) {
      case 2067:
        return unique;
      case 1555:
        return primaryKey;
      case 1299:
        return notNull;
      case 787:
        return foreignKey;
      case 275:
        return check;
      default:
        return other;
    }
  }
}

/// Thrown when a write violates a constraint (unique, not-null, foreign key…).
class SqlConstraintException extends SqlEngineException {
  /// Which constraint failed.
  final SqlConstraintKind kind;

  /// Creates a [SqlConstraintException].
  SqlConstraintException(super.message, super.cause, this.kind);
}

/// Thrown when SQLite reports `SQLITE_BUSY` / `SQLITE_LOCKED` and the
/// configured busy timeout elapsed.
class SqlBusyException extends SqlEngineException {
  /// Creates a [SqlBusyException].
  SqlBusyException(super.message, super.cause);
}

/// Thrown when the database is used before `open()` or after `close()`.
class SqlDatabaseClosedException extends SqlEngineException {
  /// Creates a [SqlDatabaseClosedException].
  SqlDatabaseClosedException([
    super.message = 'Database not opened. Call open() first.',
  ]);
}

/// Thrown when opening, migrating or rolling back a database fails
/// (including downgrade protection).
class SqlMigrationException extends SqlEngineException {
  /// Creates a [SqlMigrationException].
  SqlMigrationException(super.message, [super.cause]);
}

/// Thrown when full-text search cannot be set up or used: the table is not
/// searchable, its configuration does not fit the database, or one of the
/// subclasses applies.
class SqlSearchException extends SqlEngineException {
  /// Creates a [SqlSearchException].
  SqlSearchException(super.message, [super.cause]);
}

/// Thrown when the SQLite build in use has no FTS5 module.
class SqlSearchUnsupportedException extends SqlSearchException {
  /// Creates a [SqlSearchUnsupportedException].
  SqlSearchUnsupportedException([
    super.message =
        'Full-text search needs SQLite with FTS5, which this build does not '
            'include.',
  ]);
}

/// Thrown when a `SqlSearchMode.advanced` query is not valid FTS5 syntax.
class SqlSearchQueryException extends SqlSearchException {
  /// Creates a [SqlSearchQueryException].
  SqlSearchQueryException(super.message, [super.cause]);
}
