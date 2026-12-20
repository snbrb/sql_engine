/// Marks a class as the application database. The generator emits a
/// `$ClassName` subclass of `SqlEngineDatabase` with every table and
/// migration of [models] registered.
///
/// ```dart
/// @SqlDatabase(version: 1, models: [User, Order])
/// class AppDatabase {}
/// ```
class SqlDatabase {
  /// The schema version of the whole app DB
  final int version;

  /// List of model types to include
  final List<Type> models;

  /// Creates the annotation.
  const SqlDatabase({required this.version, required this.models});
}
