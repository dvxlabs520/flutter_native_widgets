#!/bin/bash
# Regression for the App Group snapshot coherence contract (0.2.0).
#
# Extracts the writer mutations LITERALLY from the iOS plugin and the reader
# functions LITERALLY from the generated OrderWidget, then:
#   1. runs the real writer once against a UserDefaults subclass that records
#      every persisted mutation in order,
#   2. materializes the partial domain at every setter boundary (a domain sync
#      or a paused read can observe exactly these generations),
#   3. runs the real reader logic on each generation and asserts the resulting
#      value/status pair is coherent — one that actually exists in the timeline.
#
# Run from the repository root: bash tool/test_ios_snapshot_coherence.sh
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# --- Extract the writer block literally from the plugin.
sed -n '/FNW-COHERENCE-WRITER-BEGIN/,/FNW-COHERENCE-WRITER-END/p' \
  ios/flutter_home_widget_native/Sources/flutter_home_widget_native/FlutterNativeWidgetsPlugin.swift \
  | sed '1d;$d' > "$TMP/writer.swift"
[ -s "$TMP/writer.swift" ] || { echo "writer extraction empty"; exit 1; }

# --- Extract the reader functions + initial constants literally from the generated widget.
sed -n '/FNW-COHERENCE-READER-BEGIN/,/FNW-COHERENCE-READER-END/p' \
  example/order/lib/generated/native/ios/OrderWidget/OrderWidget.swift \
  | sed '1d;$d' > "$TMP/readers.swift"
grep '^private let initial' example/order/lib/generated/native/ios/OrderWidget/OrderWidget.swift > "$TMP/initials.swift"
[ -s "$TMP/readers.swift" ] || { echo "reader extraction empty"; exit 1; }

# The writer methods live inside the plugin class; wrap them for the harness.
{
  echo 'struct WriterExtracted {'
  cat "$TMP/writer.swift"
  echo '}'
  echo 'struct ReaderExtracted {'
  cat "$TMP/initials.swift" | sed 's/^private let/let/'
  cat "$TMP/readers.swift" | sed 's/^  private func/  func/'
  echo '}'
  cat tool/ios_snapshot_coherence_main.swift
} > "$TMP/combined.swift"

DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift "$TMP/combined.swift"
