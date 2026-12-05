/// Diagnostics produced by the `fnw` compiler.
///
/// Codes:
/// - FNW000 syntax error or expression the declaration DSL does not support
/// - FNW001 reference to a field the definition does not declare
/// - FNW002 unknown or duplicated constructor parameter
/// - FNW003 parameter literal of the wrong type
/// - FNW004 enum member that does not exist
/// - FNW005 inconsistent range (min, initial, max)
/// - FNW006 missing or malformed widget id
/// - FNW007 missing required parameter
/// - FNW008 unsupported node type or missing node prop in the layout
library;

final class Diagnostic {
  const Diagnostic(
    this.code,
    this.message, {
    this.offset,
    this.length,
    this.line,
    this.column,
  });

  final String code;
  final String message;
  final int? offset;
  final int? length;
  final int? line;
  final int? column;

  /// `path:line:column: [FNW001] message` when a position is known.
  String format(String path) {
    final loc = line != null ? ':$line:${column ?? 1}' : '';
    return '$path$loc: [$code] $message';
  }

  @override
  String toString() => format('<input>');
}
