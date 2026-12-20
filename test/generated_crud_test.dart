import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';

import 'models/group_row.dart';
import 'models/user.dart';

void main() {
  late SqlEngineDatabase db;

  setUp(() async {
    db = SqlEngineDatabase(enableLog: false)
      ..registerTable(<dynamic>[const GroupRowTable(), const UserTable()]);
    await db.open();
  });
  tearDown(() async => db.close());

  group('reserved words as identifiers', () {
    test('create + CRUD round trip with quoted names', () async {
      final int id = await db.insertGroupRow(
        GroupRow(select: 's', active: false, order: 3, price: 2),
      );
      expect(id, 1);
      GroupRow g = (await db.findAllGroupRows()).single;
      expect(g.select, 's');
      expect(g.active, isFalse, reason: 'false must survive the round trip');
      expect(g.order, 3);
      expect(g.price, 2.0);
      expect(g.toRow()['active'], 0, reason: 'toRow keeps false as 0');

      await db.updateGroupRow(
        GroupRow(id: id, select: 't', active: true, price: 3.5),
      );
      g = (await db.findAllGroupRows()).single;
      expect(g.select, 't');
      expect(g.active, isTrue);
      expect(g.order, isNull);

      await db.upsertGroupRow(GroupRow(id: id, select: 'u', active: true));
      await db.upsertGroupRow(GroupRow(id: 5, select: 'new', active: false));
      expect((await db.findAllGroupRows()).length, 2);
      expect(
        (await db.findGroupRowsWhere('"select" = ?', <Object?>['u'])).length,
        1,
      );
    });

    test('typed find/count with where, order, paging', () async {
      for (int i = 1; i <= 5; i++) {
        await db.insertGroupRow(
          GroupRow(select: 'r$i', active: i.isEven, order: i),
        );
      }
      final List<GroupRow> rows = await db.findGroupRowsBy(
        where: Where.eq('active', 1),
        orderBy: <OrderBy>[OrderBy.desc('order')],
        limit: 1,
      );
      expect(rows.single.select, 'r4');
      expect(await db.countGroupRows(), 5);
      expect(await db.countGroupRows(where: Where.gt('order', 2)), 3);
      expect(await GroupRowCrudHelpers.count(db), 5);
      expect((await GroupRowCrudHelpers.findBy(db, limit: 2)).length, 2);
    });

    test('soft delete stores epoch millis and restores', () async {
      final int id = await db.insertGroupRow(
        GroupRow(select: 'x', active: true),
      );
      final DateTime before = DateTime.now().subtract(
        const Duration(seconds: 1),
      );
      expect(await db.deleteGroupRowById(id), 1);
      expect(await db.findAllGroupRows(), isEmpty);
      expect(await db.countGroupRows(), 0);
      expect(await db.countGroupRows(includeDeleted: true), 1);
      final GroupRow gone =
          (await db.findAllGroupRows(includeDeleted: true)).single;
      expect(gone.deletedAt!.isAfter(before), isTrue, reason: 'not 1970');
      expect(
        (await db.findGroupRowsBy(includeDeleted: true)).single.deletedAt,
        isNotNull,
      );
      expect(
        (await db.findGroupRowsWhere(
          '1 = 1',
          <Object?>[],
          includeDeleted: true,
        )).length,
        1,
      );
      await db.restoreGroupRowById(id);
      expect((await db.findAllGroupRows()).single.deletedAt, isNull);
      await GroupRowCrudHelpers.deleteById(db, id);
      await GroupRowCrudHelpers.restoreById(db, id);
      expect(await db.purgeDeleted('group'), 0);
    });

    test(
      'legacy CURRENT_TIMESTAMP text in deleted_at still maps to a date',
      () async {
        final int id = await db.insertGroupRow(
          GroupRow(select: 'x', active: true),
        );
        await db.runSql(
          'UPDATE "group" SET "deleted_at" = CURRENT_TIMESTAMP WHERE "id" = ?',
          positionalParams: <Object?>[id],
        );
        final GroupRow g =
            (await db.findAllGroupRows(includeDeleted: true)).single;
        expect(g.deletedAt!.year, greaterThanOrEqualTo(2024));
      },
    );

    test('deleteWhere validates the column name (no injection)', () async {
      await db.insertGroupRow(GroupRow(select: 'k', active: true));
      await expectLater(
        db.deleteGroupRowWhere('select = 1; DROP TABLE "group"; --', 'x'),
        throwsArgumentError,
      );
      expect(await db.countGroupRows(), 1);
      expect(await db.deleteGroupRowWhere('select', 'k'), 1);
      await db.insertGroupRow(GroupRow(select: 'k', active: true));
      await GroupRowCrudHelpers.deleteWhere(db, 'select', 'k');
      expect(await db.countGroupRows(), 0);
    });

    test('insertAll and helper statics', () async {
      expect(
        await db.insertAllGroupRows(<GroupRow>[
          for (int i = 0; i < 100; i++)
            GroupRow(select: 's$i', active: i.isOdd),
        ]),
        100,
      );
      expect(
        await GroupRowCrudHelpers.insertAll(db, <GroupRow>[
          GroupRow(select: 'z', active: true),
        ]),
        1,
      );
      const int id = 1000;
      await GroupRowCrudHelpers.insert(db, id: id, select: 'h', active: true);
      await GroupRowCrudHelpers.update(db, id: id, select: 'h2', active: false);
      await GroupRowCrudHelpers.upsert(db, id: id, select: 'h3', active: true);
      expect((await GroupRowCrudHelpers.findAll(db)).length, 102);
      expect(
        (await GroupRowCrudHelpers.findWhere(db, '"select" = ?', <Object?>[
          'h3',
        ])).length,
        1,
      );
      await GroupRowCrudHelpers.deleteIdWhere(db, id);
      expect((await GroupRowCrudHelpers.findAll(db)).length, 101);
    });

    test('flush hard-deletes everything', () async {
      await db.insertGroupRow(GroupRow(select: 'a', active: true));
      await GroupRowCrudHelpers.flush(db);
      expect(await db.count('group'), 0);
    });
  });

  group('User model (seeded, nullable columns)', () {
    test('seed data and bool/date mapping', () async {
      final List<User> all = await db.findAllUsers();
      expect(all.map((User u) => u.name), <String>['Alice', 'Bob']);
      expect(all.first.male, isFalse);
      expect(all.last.male, isTrue);
      expect(
        all.first.createdAt,
        DateTime.fromMillisecondsSinceEpoch(1717800000000),
      );
      final User u = all.first;
      expect(u.toRow()['male'], 0);
      expect(UserMapper.fromRow(u.toRow()).male, isFalse);
      expect(
        UserMapper.fromRow(<String, dynamic>{'id': 9, 'name': 'p'}).male,
        isNull,
      );
    });

    test('binary codec works on typed-data views with an offset', () async {
      final User src = User(
        id: 7,
        name: 'Zoë',
        male: false,
        data: <int>[1, 2, 3],
      );
      final Uint8List bytes = src.toBytes();
      final Uint8List padded = Uint8List(bytes.length + 16)
        ..setRange(8, 8 + bytes.length, bytes);
      final Uint8List view = Uint8List.sublistView(padded, 8, 8 + bytes.length);
      expect(view.offsetInBytes, 8);
      final User back = UserBinary.fromBytes(view);
      expect(back.id, 7);
      expect(back.name, 'Zoë');
      expect(back.male, isFalse);
      expect(back.data, <int>[1, 2, 3]);
    });
  });
}
