/// SQLite storage, typed queries, full-text search and local vector retrieval.
///
/// {@category Documentation}
/// {@category Examples}
/// {@category Benchmarks}
/// {@category Verification}
/// {@category Implementation}
library;

// Re-export dart core libraries
export 'dart:convert';
export 'dart:typed_data';
export 'src/annotations/sql_column.dart';
export 'src/annotations/sql_database.dart';
export 'src/annotations/sql_index.dart';
export 'src/annotations/sql_schema.dart';
export 'src/annotations/sql_searchable.dart';
export 'src/annotations/sql_table.dart';
export 'src/classes/sql_engine_database.dart';
export 'src/classes/sql_engine_migration.dart';
export 'src/classes/sql_engine_table.dart';
export 'src/classes/sql_query_event.dart';
export 'src/enums/journal_mode.dart';
export 'src/enums/sql_type.dart';
export 'src/exceptions.dart';
export 'src/query/sql_identifier.dart';
export 'src/query/where.dart';
export 'src/search/sql_search.dart';
export 'src/utils/sql_codec.dart';
export 'src/vector/vector_engine.dart';
export 'src/vector/vector_exception.dart';
export 'src/vector/vector_metric.dart';
export 'src/vector/vector_record.dart';
