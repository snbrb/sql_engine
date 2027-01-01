// ignore_for_file: deprecated_member_use

import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:build/build.dart';
import 'package:source_gen/source_gen.dart';

import '../../sql_engine.dart';
import '../search/search_sql.dart';
import '../utils/string_utils.dart';

import 'extract_sql_create_table_query.dart';
import 'extract_sql_indexes.dart';
import 'extract_sql_schema.dart';
import 'extract_sql_searchable.dart';
import 'generate_index_statement.dart';
import 'generate_migrations.dart';
import 'generate_sql_engine_table_class.dart';

/// Generates a class that extends `SqlEngineTable` from `@SqlTable`.
class SqlEngineGenerator extends GeneratorForAnnotation<SqlTable> {
  @override
  Future<String> generateForAnnotatedElement(
    Element element,
    ConstantReader annotation,
    BuildStep buildStep,
  ) async {
    // 1) Ensure this is used on a class.
    if (element is! ClassElement) {
      throw InvalidGenerationSourceError(
        'The @SqlTable annotation can only be applied to a class.',
        element: element,
      );
    }

    final ClassElement classElement = element;
    final String className = classElement.displayName;
    final String tableName = annotation.read('tableName').stringValue;
    final bool softDelete = annotation.read('softDelete').boolValue;

    //final int version = annotation.read('version').intValue;

    // 2) Get all schema versions.
    final List<SqlSchema> schemas = extractSqlSchemas(classElement);

    if (schemas.isEmpty) {
      throw InvalidGenerationSourceError(
        'No @SqlSchema found for class $className.',
        element: classElement,
      );
    }

    // 3) Use the latest version's schema
    final SqlSchema latest = schemas.last;
    final String createSql = extractSqlCreateTableQuery(tableName, latest);

    final List<SqlEngineMigration> migrations;
    try {
      migrations = generateMigrations(
        tableName,
        schemas,
        onWarning: (String message) => log.warning('$className: $message'),
      );
    } on UnsafeMigrationException catch (e) {
      throw InvalidGenerationSourceError(
        'Cannot migrate $className safely. ${e.message}',
        element: classElement,
      );
    }

    final List<SqlColumn> columns = latest.columns;

    // ✅ Validate `deleted_at` presence if softDelete is true
    if (softDelete) {
      final bool hasDeletedAt = columns.any(
        (SqlColumn c) => c.name == 'deleted_at',
      );
      if (!hasDeletedAt) {
        throw InvalidGenerationSourceError(
          'Table "$tableName" is marked with softDelete: true, '
          'but is missing a "deleted_at" column.',
          element: classElement,
        );
      }
    }

    final SqlSearchable? searchable = extractSqlSearchable(classElement);
    if (searchable != null) {
      final String? error = searchableSchemaError(searchable, columns);
      if (error != null) {
        throw InvalidGenerationSourceError(
          '@SqlSearchable on $className: $error.',
          element: classElement,
        );
      }
    }

    // handle indexes
    final List<SqlIndex> indexes = extractSqlIndexes(classElement);
    final List<String> createIndexes = generateIndexStatements(
      tableName,
      indexes,
    );

    // 4) Generate Dart class with SQL string

    final String output = generateSqlEngineTableClass(
      originalClassName: className,
      tableName: tableName,
      createTableSql: createSql,
      migrations: migrations,
      columns: columns,
      schemas: schemas,
      createIndexes: createIndexes,
      softDelete: softDelete,
      searchable: searchable,
      optionalId: _acceptsNullId(classElement, columns),
    );

    return output;
  }

  /// Whether SQLite can assign the primary key (a single integer column) and
  /// the model's constructor can be called without one.
  bool _acceptsNullId(ClassElement element, List<SqlColumn> columns) {
    final List<SqlColumn> keys =
        columns.where((SqlColumn c) => c.primaryKey).toList();
    if (keys.length != 1 || keys.single.type != SqlType.integer) {
      return false;
    }
    final String field = StringUtils.snakeToCamel(keys.single.name);
    return element.unnamedConstructor?.formalParameters.any(
          (FormalParameterElement p) =>
              p.name == field &&
              p.type.nullabilitySuffix == NullabilitySuffix.question,
        ) ??
        false;
  }
}
