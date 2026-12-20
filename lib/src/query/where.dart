import 'dart:convert';

import 'sql_identifier.dart';

/// Above this many values [Where.inList] binds a single JSON array instead of
/// one variable per value, staying clear of SQLite's variable limit
/// (32766 in modern builds, 999 in old ones).
const int kInListInlineLimit = 500;

/// A parameterised `WHERE` expression. Values are always bound, never
/// interpolated; column names are quoted.
///
/// ```dart
/// final w = Where.eq('status', 'open') & (Where.gt('age', 18) | Where.isNull('age'));
/// final rows = await db.query('users', where: w);
/// ```
class Where {
  /// The SQL fragment, with `?` placeholders.
  final String sql;

  /// The values for the placeholders in [sql], in order.
  final List<Object?> params;

  const Where._(this.sql, this.params);

  /// Matches every row (`1 = 1`). Pass explicitly to `updateWhere` /
  /// `deleteWhere` to affect the whole table.
  const Where.all() : sql = '1 = 1', params = const <Object?>[];

  /// A raw fragment. [sql] must only contain trusted text; bind values via
  /// `?` and [params].
  const Where.raw(this.sql, [this.params = const <Object?>[]]);

  static Where _cmp(String column, String op, Object? v) =>
      Where._('${quoteIdentifier(column)} $op ?', <Object?>[v]);

  /// `column = value` (or `column IS NULL` when [value] is null).
  factory Where.eq(String column, Object? value) =>
      value == null ? Where.isNull(column) : _cmp(column, '=', value);

  /// `column <> value` (or `IS NOT NULL` when [value] is null).
  factory Where.ne(String column, Object? value) =>
      value == null ? Where.isNotNull(column) : _cmp(column, '<>', value);

  /// `column < value`
  factory Where.lt(String column, Object? value) => _cmp(column, '<', value);

  /// `column <= value`
  factory Where.lte(String column, Object? value) => _cmp(column, '<=', value);

  /// `column > value`
  factory Where.gt(String column, Object? value) => _cmp(column, '>', value);

  /// `column >= value`
  factory Where.gte(String column, Object? value) => _cmp(column, '>=', value);

  /// `column LIKE pattern`
  factory Where.like(String column, String pattern) =>
      _cmp(column, 'LIKE', pattern);

  /// `column BETWEEN low AND high`
  factory Where.between(String column, Object? low, Object? high) => Where._(
    '${quoteIdentifier(column)} BETWEEN ? AND ?',
    <Object?>[low, high],
  );

  /// `column IS NULL`
  factory Where.isNull(String column) =>
      Where._('${quoteIdentifier(column)} IS NULL', const <Object?>[]);

  /// `column IS NOT NULL`
  factory Where.isNotNull(String column) =>
      Where._('${quoteIdentifier(column)} IS NOT NULL', const <Object?>[]);

  /// `column IN (values…)`. An empty list matches nothing. Lists longer than
  /// [kInListInlineLimit] are bound as one JSON array so the SQLite variable
  /// limit is never hit.
  factory Where.inList(String column, Iterable<Object?> values) {
    final List<Object?> list = values.toList();
    final String col = quoteIdentifier(column);
    if (list.isEmpty) {
      return const Where._('0', <Object?>[]);
    }
    if (list.length > kInListInlineLimit) {
      return Where._('$col IN (SELECT value FROM json_each(?))', <Object?>[
        jsonEncode(list),
      ]);
    }
    return Where._(
      '$col IN (${List<String>.filled(list.length, '?').join(', ')})',
      list,
    );
  }

  /// `column NOT IN (values…)`. An empty list matches everything.
  factory Where.notIn(String column, Iterable<Object?> values) =>
      ~Where.inList(column, values);

  /// All of [parts] must match. An empty list matches everything.
  factory Where.and(Iterable<Where> parts) => _join(parts, 'AND', '1');

  /// Any of [parts] must match. An empty list matches nothing.
  factory Where.or(Iterable<Where> parts) => _join(parts, 'OR', '0');

  static Where _join(Iterable<Where> parts, String op, String empty) {
    final List<Where> list = parts.toList();
    if (list.isEmpty) {
      return Where._(empty, const <Object?>[]);
    }
    if (list.length == 1) {
      return list.first;
    }
    return Where._(list.map((Where w) => '(${w.sql})').join(' $op '), <Object?>[
      for (final Where w in list) ...w.params,
    ]);
  }

  /// `this AND other`
  Where operator &(Where other) => Where.and(<Where>[this, other]);

  /// `this OR other`
  Where operator |(Where other) => Where.or(<Where>[this, other]);

  /// `NOT (this)`
  Where operator ~() => Where._('NOT ($sql)', params);

  @override
  String toString() => 'Where($sql, $params)';
}

/// One `ORDER BY` term.
///
/// ```dart
/// await db.query('users', orderBy: [OrderBy.desc('created_at'), OrderBy.asc('id')]);
/// ```
class OrderBy {
  /// Column name (quoted when rendered).
  final String column;

  /// Sort descending when true.
  final bool descending;

  /// Creates an [OrderBy].
  const OrderBy(this.column, {this.descending = false});

  /// Ascending order on [column].
  const OrderBy.asc(this.column) : descending = false;

  /// Descending order on [column].
  const OrderBy.desc(this.column) : descending = true;

  /// Renders as SQL.
  String toSql() => '${quoteIdentifier(column)} ${descending ? 'DESC' : 'ASC'}';
}

/// Aggregate functions supported by `SqlEngineDatabase.aggregate`.
enum AggregateFn {
  /// `SUM`
  sum,

  /// `AVG`
  avg,

  /// `MIN`
  min,

  /// `MAX`
  max,

  /// `TOTAL` (like SUM but returns 0.0 for no rows)
  total,
}

/// What to do when an insert hits a constraint.
enum ConflictAlgorithm {
  /// Abort with an error (default).
  abort('INSERT'),

  /// `INSERT OR IGNORE`
  ignore('INSERT OR IGNORE'),

  /// `INSERT OR REPLACE`
  replace('INSERT OR REPLACE'),

  /// `INSERT OR ROLLBACK`
  rollback('INSERT OR ROLLBACK'),

  /// `INSERT OR FAIL`
  fail('INSERT OR FAIL');

  /// The SQL verb for this algorithm.
  final String verb;

  const ConflictAlgorithm(this.verb);
}

/// Transaction locking behaviour, see https://sqlite.org/lang_transaction.html.
enum TransactionMode {
  /// Lock is acquired at the first read/write (default).
  deferred('DEFERRED'),

  /// Acquire the write lock immediately.
  immediate('IMMEDIATE'),

  /// Acquire an exclusive lock immediately.
  exclusive('EXCLUSIVE');

  /// SQL keyword.
  final String sql;

  const TransactionMode(this.sql);
}
