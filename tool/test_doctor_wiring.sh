#!/bin/bash
# Regression: fnw doctor on a REAL wired host (tool/reproduce_host.sh) catches
# exactly the mutations SOL reviewed — never passing a broken integration:
#   M1 embed phase moved to a second application target
#   M2 compile reference repointed to missing/<Widget>.swift
#   M3 CODE_SIGN_ENTITLEMENTS removed from one configuration only
# Positive control: the unmodified host passes every iOS check.
# No simulator, no device, no build — doctor is a static check.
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

mutate() { python3 - "$PBX" "$1" <<'PY'
import re, sys
pbx_path, mode = sys.argv[1], sys.argv[2]
text = open(pbx_path).read()
if mode == 'M1':
    # Move the Embed App Extensions phase from Runner into a new OtherApp
    # application target.
    m = re.search(r'([A-F0-9]{24}) /\* Embed App Extensions \*/,\n', text)
    embed_line = m.group(0)
    embed_id = m.group(1)
    # Remove from whichever target buildPhases list holds it (Runner).
    text = text.replace(embed_line, '', 1)
    text += '''
AAAA0000000000000000EE01 /* OtherApp */ = {
  isa = PBXNativeTarget;
  name = OtherApp;
  productName = OtherApp;
  productType = "com.apple.product-type.application";
  buildConfigurationList = AAAA0000000000000000EE02 /* config */;
  buildPhases = (
    EMBEDIDPLACEHOLDER /* Embed App Extensions */,
  );
};
AAAA0000000000000000EE02 /* config */ = {
  isa = XCConfigurationList;
  buildConfigurations = (
  );
};
'''.replace('EMBEDIDPLACEHOLDER', embed_id)
elif mode == 'M2':
    text = text.replace('path = CounterWidget.swift;', 'path = missing/CounterWidget.swift;', 1)
elif mode == 'M3':
    # Remove CODE_SIGN_ENTITLEMENTS from the Runner Debug configuration only,
    # walking the object graph with balanced-brace scanning.
    def find_object(text, obj_id):
        m = re.search(re.escape(obj_id) + r' /\*[^*]*\*/ = \{', text)
        if not m:
            return None
        depth, i = 1, m.end()
        while i < len(text) and depth:
            if text[i] == '{': depth += 1
            if text[i] == '}': depth -= 1
            i += 1
        return text[m.end():i-1]
    runner_id = None
    for m in re.finditer(r'([A-F0-9]{24}) /\* Runner \*/ = \{', text):
        body = find_object(text, m.group(1))
        if body and 'isa = PBXNativeTarget' in body:
            runner_id, runner_body = m.group(1), body
            break
    assert runner_id, 'runner target not found'
    cl = re.search(r'buildConfigurationList\s*=\s*([A-F0-9]{24})', runner_body).group(1)
    clist_body = find_object(text, cl)
    debug_id = re.search(r'([A-F0-9]{24}) /\* Debug \*/', clist_body).group(1)
    # Replace inside the Debug object span only — an identical line exists in
    # Release/Profile and a naive first-match replace would hit the wrong one.
    m = re.search(re.escape(debug_id) + r' /\* Debug \*/ = \{', text)
    depth, i = 1, m.end()
    while i < len(text) and depth:
        if text[i] == '{': depth += 1
        if text[i] == '}': depth -= 1
        i += 1
    span = text[m.end():i-1]
    ent = re.search(r'\n\s*CODE_SIGN_ENTITLEMENTS\s*=\s*[^;]+;', span)
    assert ent, 'entitlements not in debug config'
    text = text[:m.end()] + span.replace(ent.group(0), '', 1) + text[i-1:]
else:
    raise SystemExit('unknown mode')
open(pbx_path, 'w').write(text)
PY
}

check_fails() {
  local mode="$1" expect="$2"
  cp "$PBX.bak" "$PBX"
  mutate "$mode"
  if OUT=$(run_doctor); then
    echo "FAIL  $mode  mutation passes doctor — false positive!"
    cp "$PBX.bak" "$PBX"
    return 1
  fi
  if echo "$OUT" | grep -q "$expect"; then
    echo "PASS  $mode  doctor fails as it should — $(echo "$OUT" | grep "$expect" | head -1 | sed 's/^ *//')"
  else
    echo "FAIL  $mode  doctor fails but without the expected diagnostic «$expect»:"
    echo "$OUT" | grep -i fail | head -4
    cp "$PBX.bak" "$PBX"
    return 1
  fi
  cp "$PBX.bak" "$PBX"
}

FAILED=0
check_fails M1 'is not embedded in the app target\|wires and embeds' || FAILED=1
check_fails M2 'does not compile it\|belong to the target' || FAILED=1
check_fails M3 'has CODE_SIGN_ENTITLEMENTS' || FAILED=1

echo "== restore verify"
if OUT=$(run_doctor); then echo "PASS  restored  host green again"; else echo "FAIL  restored"; FAILED=1; fi

[ "$FAILED" = 0 ] && echo "DOCTOR WIRING REGRESSION VERIFIED" || exit 1
