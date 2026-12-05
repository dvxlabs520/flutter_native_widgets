#!/usr/bin/env python3
"""Mutations for tool/test_doctor_wiring.sh — each mode applies exactly one
of the wiring breaks (or legitimate customizations) SOL reviewed, keeping
the xcodeproj valid. Usage: doctor_wiring_mutate.py <project.pbxproj> <mode> <host>"""
import re
import sys
import os

pbx_path, mode, host = sys.argv[1], sys.argv[2], sys.argv[3]
text = open(pbx_path).read()


def find_object_span(text, obj_id):
    m = re.search(re.escape(obj_id) + r' /\*[^*]*\*/ = \{', text)
    if not m:
        return None
    depth, i = 1, m.end()
    while i < len(text) and depth:
        if text[i] == '{':
            depth += 1
        if text[i] == '}':
            depth -= 1
        i += 1
    return (m.end(), i - 1)


def object_body(text, obj_id):
    span = find_object_span(text, obj_id)
    return None if span is None else text[span[0]:span[1]]


def runner_target(text):
    for m in re.finditer(r'([A-F0-9]{24}) /\* Runner \*/ = \{', text):
        body = object_body(text, m.group(1))
        if body and 'isa = PBXNativeTarget' in body:
            return m.group(1), body
    return None, None


def debug_config_of(text, target_body):
    cl = re.search(r'buildConfigurationList\s*=\s*([A-F0-9]{24})', target_body).group(1)
    clist_body = object_body(text, cl)
    return re.search(r'([A-F0-9]{24}) /\* Debug \*/', clist_body).group(1)


def insert_objects(text, blob):
    # Insert inside the objects dictionary — right before its closing brace,
    # which precedes the rootObject line — so the project stays VALID.
    m = re.search(r'\n\t\};\n\trootObject', text)
    assert m, 'objects closing not found'
    return text[:m.start()] + '\n' + blob + text[m.start():]


if mode == 'M1':
    # Move the Embed App Extensions phase reference from Runner into a NEW
    # OtherApp application target, keeping the project valid.
    m = re.search(r'([A-F0-9]{24}) /\* Embed App Extensions \*/,\n', text)
    embed_line, embed_id = m.group(0), m.group(1)
    text = text.replace(embed_line, '', 1)
    blob = (
        '\n\t\tAAAA0000000000000000EE01 /* OtherApp */ = {'
        '\n\t\t\tisa = PBXNativeTarget;'
        '\n\t\t\tbuildConfigurationList = AAAA0000000000000000EE02 /* config */;'
        '\n\t\t\tbuildPhases = ('
        '\n\t\t\t\t' + embed_id + ' /* Embed App Extensions */,'
        '\n\t\t\t);'
        '\n\t\t\tbuildRules = ('
        '\n\t\t\t);'
        '\n\t\t\tdependencies = ('
        '\n\t\t\t);'
        '\n\t\t\tname = OtherApp;'
        '\n\t\t\tproductName = OtherApp;'
        '\n\t\t\tproductType = "com.apple.product-type.application";'
        '\n\t\t};'
        '\n\t\tAAAA0000000000000000EE02 /* config */ = {'
        '\n\t\t\tisa = XCConfigurationList;'
        '\n\t\t\tbuildConfigurations = ('
        '\n\t\t\t);'
        '\n\t\t\tdefaultConfigurationIsVisible = 0;'
        '\n\t\t};'
    )
    text = insert_objects(text, blob)
elif mode == 'M2':
    text = text.replace('path = CounterWidget.swift;', 'path = missing/CounterWidget.swift;', 1)
elif mode == 'M3':
    # Remove CODE_SIGN_ENTITLEMENTS from the Runner Debug configuration only.
    rid, rbody = runner_target(text)
    assert rid, 'runner target not found'
    debug_id = debug_config_of(text, rbody)
    span = find_object_span(text, debug_id)
    body = text[span[0]:span[1]]
    ent = re.search(r'\n\s*CODE_SIGN_ENTITLEMENTS\s*=\s*[^;]+;', body)
    assert ent, 'entitlements not in debug config'
    text = text[:span[0]] + body.replace(ent.group(0), '', 1) + text[span[1]:]
elif mode in ('M4', 'M4P'):
    # Point INFOPLIST_FILE of Runner Debug at Runner/DebugInfo.plist. M4: the
    # override declares a DIFFERENT group (SOL reproduction). M4P: same group
    # — legitimate customization that must pass.
    rid, rbody = runner_target(text)
    debug_id = debug_config_of(text, rbody)
    span = find_object_span(text, debug_id)
    body = text[span[0]:span[1]]
    ipf = re.search(r'INFOPLIST_FILE\s*=\s*([^;]+);', body)
    assert ipf, 'INFOPLIST_FILE not in debug config'
    text = text[:span[0]] + body.replace(
        ipf.group(0), 'INFOPLIST_FILE = Runner/DebugInfo.plist;', 1) + text[span[1]:]
    orig = open(os.path.join(host, 'ios/Runner/Info.plist')).read()
    if mode == 'M4':
        orig = re.sub(
            r'(<key>FlutterNativeWidgetsAppGroup</key>\s*<string>)([^<]+)(</string>)',
            lambda mm: mm.group(1) + 'group.dev.openbot.other' + mm.group(3),
            orig,
            flags=re.S,
        )
    open(os.path.join(host, 'ios/Runner/DebugInfo.plist'), 'w').write(orig)
elif mode in ('M5', 'M5P'):
    # Compile a customized copy at CounterWidget/custom/CounterWidget.swift,
    # the original left in place. M5: the copy hardcodes a DIFFERENT group
    # (SOL reproduction). M5P: same group — legitimate and must pass.
    custom_dir = os.path.join(host, 'ios/CounterWidget/custom')
    os.makedirs(custom_dir, exist_ok=True)
    original = open(os.path.join(host, 'ios/CounterWidget/CounterWidget.swift')).read()
    if mode == 'M5':
        original = re.sub(
            r'appGroup\s*=\s*"group\.[^"]+"',
            'appGroup = "group.dev.openbot.other"',
            original,
        )
    open(os.path.join(custom_dir, 'CounterWidget.swift'), 'w').write(original)
    text = text.replace('path = CounterWidget.swift;', 'path = custom/CounterWidget.swift;', 1)
else:
    raise SystemExit('unknown mode')

open(pbx_path, 'w').write(text)
