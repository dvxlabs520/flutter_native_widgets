#!/bin/bash
# Regression: Swift literal serialization in generated widgets (0.2.0).
# Generates a widget whose initialStatus, title and template contain CR, LF,
# control characters, quotes, backslashes, interpolation-ish text and Unicode,
# then typechecks the generated Swift against the iOS SDK — without booting
# any simulator. Before the fix, a raw CR in the literal broke compilation.
# Run from the repository root: bash tool/test_swift_literal_escape.sh
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/crlf_widget_definition.dart" <<'DART'
import 'package:flutter_home_widget_native/flutter_home_widget_native_definition.dart';

const crlfWidget = CounterWidgetDefinition(
  id: 'flutter_native_widgets.crlf',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 6,
  title: 'Pedido\r\nlibrería\u{2}',
  displayTemplate: '{value}/6\r\n{status}',
  initialStatus: 'Ready\r\nfor pickup\u{1} «café» \\ "quoted" \\(not-interpolation)',
);
DART

dart run bin/fnw.dart generate "$TMP/crlf_widget_definition.dart" --out "$TMP/gen"
SWIFT="$TMP/gen/native/ios/CrlfWidget/CrlfWidget.swift"
test -s "$SWIFT"

# Confirm the fixture reached the emitter with its control characters intact.
grep -Fq 'Ready\r\nfor pickup\u{1}' "$SWIFT"
grep -Fq 'librería\u{2}' "$SWIFT"

# Typecheck against the iOS simulator SDK — compile proof without booting one.
SDK=$(DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun --sdk iphonesimulator --show-sdk-path)
if DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swiftc -typecheck -parse-as-library \
    -sdk "$SDK" -target arm64-apple-ios17.0-simulator "$SWIFT" 2>"$TMP/tc.log"; then
  echo "Generated Swift passed the iOS SDK type check."
else
  cat "$TMP/tc.log" >&2; exit 1
fi
