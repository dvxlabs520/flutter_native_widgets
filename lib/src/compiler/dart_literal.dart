/// Serialization of arbitrary text as a valid single-quoted Dart string
/// literal. Handles apostrophes, dollar signs, backslashes, newlines and
/// other control characters — the hostile inputs a widget title or status
/// legitimately contains.
library;

/// Returns [value] as a valid Dart string literal, quotes included.
///
/// Always single-quoted for determinism: `'`, `\` and `$` are escaped and
/// control characters use their `\n`/`\r`/`\t` or `\xNN` forms.
String dartStringLiteral(String value) {
  final buffer = StringBuffer("'");
  for (final code in value.runes) {
    switch (code) {
      case 0x27: // '
        buffer.write(r"\'");
      case 0x5C: // backslash
        buffer.write(r'\\');
      case 0x24: // $
        buffer.write(r'\$');
      case 0x0A:
        buffer.write(r'\n');
      case 0x0D:
        buffer.write(r'\r');
      case 0x09:
        buffer.write(r'\t');
      default:
        if (code < 0x20) {
          buffer.write('\\x${code.toRadixString(16).padLeft(2, '0')}');
        } else {
          buffer.writeCharCode(code);
        }
    }
  }
  buffer.write("'");
  return buffer.toString();
}
