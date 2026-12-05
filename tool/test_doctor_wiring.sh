#!/bin/bash
# Regression: fnw doctor on a REAL wired host (tool/reproduce_host.sh) catches
# exactly the mutations SOL reviewed — never passing a broken integration —
# while legitimate customizations pass:
#   M1  embed phase moved to a second application target (project stays valid)
#   M2  compile reference repointed to missing/<Widget>.swift
#   M3  CODE_SIGN_ENTITLEMENTS removed from one configuration only
#   M4  INFOPLIST_FILE of Runner Debug -> override plist with another group
#   M5  compiled custom/CounterWidget.swift hardcoding another group
#   M4P/M5P  positive variants: same group through the custom paths — must pass
# Positive control: the unmodified host passes every iOS check.
# Mutations live in tool/doctor_wiring_mutate.py (graph surgery that keeps
# the xcodeproj valid). No simulator, no device, no build — doctor is static.
# Run from the repository root: bash tool/test_doctor_wiring.sh
set -euo pipefail
cd "$(dirname "$0")/.."
HOST="$(mktemp -d)/fnw_counter_host"
trap 'rm -rf "$(dirname "$HOST")"' EXIT

echo "== creating real wired host (takes a few minutes)"
bash tool/reproduce_host.sh "$HOST" >/dev/null

run_doctor() {
  (cd "$HOST" && dart run flutter_home_widget_native:fnw doctor --platform ios 2>/dev/null)
}

echo "== positive control: unmodified host"
if OUT=$(run_doctor); then
  LINE=$(echo "$OUT" | tail -1)
  echo "PASS  positive  $LINE"
else
  echo "FAIL  positive  unmodified host does not pass doctor:"; echo "$OUT" | grep fail | head -5
  exit 1
fi

PBX="$HOST/ios/Runner.xcodeproj/project.pbxproj"
cp "$PBX" "$PBX.bak"

mutate() { python3 tool/doctor_wiring_mutate.py "$PBX" "$1" "$HOST"; }

clean_mutation_files() {
  cp "$PBX.bak" "$PBX"
  rm -f "$HOST/ios/Runner/DebugInfo.plist"
  rm -rf "$HOST/ios/CounterWidget/custom"
}

check_fails() {
  local mode="$1" expect="$2"
  clean_mutation_files
  mutate "$mode"
  if OUT=$(run_doctor); then
    echo "FAIL  $mode  mutation passes doctor — false positive!"
    clean_mutation_files
    return 1
  fi
  if echo "$OUT" | grep -q "$expect"; then
    echo "PASS  $mode  doctor fails as it should — $(echo "$OUT" | grep "$expect" | head -1 | sed 's/^ *//')"
  else
    echo "FAIL  $mode  doctor fails but without the expected diagnostic «$expect»:"
    echo "$OUT" | grep -i fail | head -4
    clean_mutation_files
    return 1
  fi
  clean_mutation_files
}

check_passes() {
  local mode="$1"
  clean_mutation_files
  mutate "$mode"
  if OUT=$(run_doctor); then
    echo "PASS  $mode  legitimate customization passes — $(echo "$OUT" | tail -1)"
  else
    echo "FAIL  $mode  legitimate customization fails doctor:"
    echo "$OUT" | grep -i fail | head -4
    clean_mutation_files
    return 1
  fi
  clean_mutation_files
}

FAILED=0
check_fails M1 'is not embedded in the app target\|wires and embeds' || FAILED=1
check_fails M2 'does not compile it\|belong to the target' || FAILED=1
check_fails M3 'has CODE_SIGN_ENTITLEMENTS' || FAILED=1
check_fails M4 'consistent FlutterNativeWidgetsAppGroup' || FAILED=1
check_fails M5 'appGroup matches the effective Info.plist' || FAILED=1
check_passes M4P || FAILED=1
check_passes M5P || FAILED=1

echo "== restore verify"
if OUT=$(run_doctor); then echo "PASS  restored  host green again"; else echo "FAIL  restored"; FAILED=1; fi

[ "$FAILED" = 0 ] && echo "DOCTOR WIRING REGRESSION VERIFIED" || exit 1
