# Published-package upgrade fixture

`sql_engine_2_2_0.sqlite` was created using **pub.dev sql_engine 2.2.0**
(published 2026-12-28), in a separate temporary package with no path overrides.
It contains a registered application table, one row and the package's migration
history at `PRAGMA user_version = 1`. It contains no vector tables.

Reproduce from the repository root (Dart/Flutter SDK required):

```sh
fixture_dir=$(mktemp -d)
printf 'name: sql_engine_upgrade_fixture\nenvironment:\n  sdk: ">=3.7.2 <4.0.0"\ndependencies:\n  sql_engine: 2.2.0\n' > "$fixture_dir/pubspec.yaml"
cp tool/create_vector_legacy_fixture.dart "$fixture_dir/create_fixture.dart"
# In fixture_dir, run flutter pub get, then:
# dart run create_fixture.dart /absolute/path/to/new_fixture.sqlite
```

Use a new output file, because fixture creation intentionally uses insert
semantics. `test/vector_test.dart` copies the fixture before testing so the
checked-in database remains unchanged.
