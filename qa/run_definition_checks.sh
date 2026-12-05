#!/usr/bin/env bash
# Check the 0.1.0 QA definitions. The valid counter must pass analysis. The invalid
# fixture must produce undefined_getter for valorActual.
set -u
cd "$(dirname "$0")"

status=0

echo "== Valid fixture: definitions/counter_valid.dart =="
if output=$(dart analyze definitions/counter_valid.dart 2>&1); then
  echo "$output"
  echo "PASS: Valid definition passed analysis."
else
  echo "$output"
  echo "FAIL: Valid definition produced diagnostics."
  status=1
fi

echo
echo "== Invalid fixture: definitions/counter_invalid_missing_field.dart =="
if output=$(dart analyze definitions/counter_invalid_missing_field.dart 2>&1); then
  echo "$output"
  echo "FAIL: Invalid definition unexpectedly passed."
  status=1
else
  echo "$output"
  if echo "$output" | grep -q "valorActual" && echo "$output" | grep -q "undefined_getter"; then
    echo "PASS: Diagnostic names the field 'valorActual' and the cause (undefined_getter)."
  else
    echo "FAIL: Unexpected diagnostic."
    status=1
  fi
fi

echo
if [ "$status" -eq 0 ]; then
  echo "Both definition checks passed."
else
  echo "One or more definition checks failed."
fi
exit "$status"