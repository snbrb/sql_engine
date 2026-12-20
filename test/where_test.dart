import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';

void main() {
  group('quoteIdentifier', () {
    test('quotes and escapes', () {
      expect(quoteIdentifier('order'), '"order"');
      expect(quoteIdentifier('a"b'), '"a""b"');
      expect(quoteIdentifier('x; DROP TABLE t'), '"x; DROP TABLE t"');
    });
    test('rejects empty and NUL', () {
      expect(() => quoteIdentifier(''), throwsArgumentError);
      expect(() => quoteIdentifier('a\u0000b'), throwsArgumentError);
    });
  });

  group('Where', () {
    test('comparison operators bind values', () {
      final Where w = Where.eq('a', 1);
      expect(w.sql, '"a" = ?');
      expect(w.params, <Object?>[1]);
      expect(Where.ne('a', 1).sql, '"a" <> ?');
      expect(Where.lt('a', 1).sql, '"a" < ?');
      expect(Where.lte('a', 1).sql, '"a" <= ?');
      expect(Where.gt('a', 1).sql, '"a" > ?');
      expect(Where.gte('a', 1).sql, '"a" >= ?');
      expect(Where.like('a', 'x%').params, <Object?>['x%']);
      expect(Where.between('a', 1, 2).params, <Object?>[1, 2]);
    });

    test('null handling', () {
      expect(Where.eq('a', null).sql, '"a" IS NULL');
      expect(Where.ne('a', null).sql, '"a" IS NOT NULL');
      expect(Where.eq('a', null).params, isEmpty);
    });

    test('malicious values are bound, never interpolated', () {
      final Where w = Where.eq('name', "x' OR '1'='1");
      expect(w.sql, isNot(contains('OR')));
      expect(w.params.single, "x' OR '1'='1");
    });

    test('and / or / not / operators', () {
      final Where w = (Where.eq('a', 1) & Where.eq('b', 2)) | ~Where.eq('c', 3);
      expect(w.sql, '(("a" = ?) AND ("b" = ?)) OR (NOT ("c" = ?))');
      expect(w.params, <Object?>[1, 2, 3]);
      expect(Where.and(const <Where>[]).sql, '1');
      expect(Where.or(const <Where>[]).sql, '0');
      expect(Where.and(<Where>[Where.eq('a', 1)]).sql, '"a" = ?');
    });

    test('inList: empty, small, large', () {
      expect(Where.inList('a', <int>[]).sql, '0');
      expect(Where.notIn('a', <int>[]).sql, 'NOT (0)');
      final Where small = Where.inList('a', <int>[1, 2, 3]);
      expect(small.sql, '"a" IN (?, ?, ?)');
      final Where large = Where.inList(
        'a',
        List<int>.generate(kInListInlineLimit + 1, (int i) => i),
      );
      expect(large.params, hasLength(1));
      expect(large.sql, contains('json_each'));
    });

    test('Where.all', () {
      expect(const Where.all().sql, '1 = 1');
    });
  });

  group('OrderBy / enums', () {
    test('renders', () {
      expect(const OrderBy('a').toSql(), '"a" ASC');
      expect(const OrderBy.asc('a').toSql(), '"a" ASC');
      expect(const OrderBy.desc('a b').toSql(), '"a b" DESC');
      expect(ConflictAlgorithm.replace.verb, 'INSERT OR REPLACE');
      expect(TransactionMode.immediate.sql, 'IMMEDIATE');
    });
  });

  group('SqlCodec', () {
    test('bool', () {
      expect(SqlCodec.toBool(null), isNull);
      expect(SqlCodec.toBool(1), isTrue);
      expect(SqlCodec.toBool(0), isFalse);
      expect(SqlCodec.toBool(true), isTrue);
      expect(SqlCodec.toBool('true'), isTrue);
      expect(SqlCodec.toBool('0'), isFalse);
      expect(SqlCodec.fromBool(false), 0);
      expect(SqlCodec.fromBool(true), 1);
      expect(SqlCodec.fromBool(null), isNull);
    });
    test('date', () {
      expect(SqlCodec.toDate(null), isNull);
      expect(SqlCodec.toDate(1000)!.millisecondsSinceEpoch, 1000);
      expect(SqlCodec.toDate(1000.0)!.millisecondsSinceEpoch, 1000);
      expect(SqlCodec.toDate('1000')!.millisecondsSinceEpoch, 1000);
      final DateTime? ts = SqlCodec.toDate('2024-01-02 03:04:05');
      expect(ts, DateTime.utc(2024, 1, 2, 3, 4, 5));
      expect(
        SqlCodec.toDate('2024-01-02T03:04:05+01:00'),
        DateTime.utc(2024, 1, 2, 2, 4, 5),
      );
      expect(SqlCodec.toDate('garbage'), isNull);
      expect(SqlCodec.fromDate(DateTime.fromMillisecondsSinceEpoch(5)), 5);
      expect(SqlCodec.fromDate(null), isNull);
    });
  });

  group('exceptions', () {
    test('wrap keeps typed exceptions and toString works', () {
      final SqlBusyException busy = SqlBusyException('b', null);
      expect(SqlEngineException.wrap('x', busy), same(busy));
      expect(SqlEngineException('m', 'c').toString(), contains('Cause: c'));
      expect(SqlEngineException('m').toString(), isNot(contains('Cause')));
      expect(SqlDatabaseClosedException().message, contains('open'));
      expect(
        SqlConstraintKind.fromExtendedCode(2067),
        SqlConstraintKind.unique,
      );
      expect(
        SqlConstraintKind.fromExtendedCode(1555),
        SqlConstraintKind.primaryKey,
      );
      expect(
        SqlConstraintKind.fromExtendedCode(1299),
        SqlConstraintKind.notNull,
      );
      expect(
        SqlConstraintKind.fromExtendedCode(787),
        SqlConstraintKind.foreignKey,
      );
      expect(SqlConstraintKind.fromExtendedCode(275), SqlConstraintKind.check);
      expect(SqlConstraintKind.fromExtendedCode(1), SqlConstraintKind.other);
    });
  });
}
