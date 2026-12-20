/// Declares a (non-unique) index on the annotated table.
///
/// ```dart
/// @SqlIndex(name: 'idx_user_name', columns: ['name'])
/// ```
class SqlIndex {
  /// name for index
  final String name;

  /// columns for index
  final List<String> columns;

  /// constructor
  const SqlIndex({required this.name, required this.columns});
}
