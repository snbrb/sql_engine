/// Quotes [name] as a SQLite identifier (`"name"`), escaping embedded quotes.
///
/// Use this for any table or column name that is not a compile-time literal.
///
/// ```dart
/// quoteIdentifier('order');      // "order"
/// quoteIdentifier('a"b');        // "a""b"
/// ```
String quoteIdentifier(String name) {
  if (name.isEmpty || name.contains('\u0000')) {
    throw ArgumentError.value(name, 'name', 'Invalid SQL identifier');
  }
  return '"${name.replaceAll('"', '""')}"';
}
