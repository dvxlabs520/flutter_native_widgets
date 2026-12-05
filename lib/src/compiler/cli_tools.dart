/// Implementation of the `fnw create` scaffold command and the `fnw doctor`
/// integration checker. Pure Dart + dart:io, no Flutter imports.
library;

import 'dart:convert';
import 'dart:io';

import 'dart_literal.dart';

export 'counter_spec.dart' show widgetIdPattern;

/// The widget definition template written by `fnw create`. Documented so the
/// file itself teaches the DSL; the consumer edits values in place.
String createTemplate({required String id, required String title}) {
  final idLit = dartStringLiteral(id);
  final titleLit = dartStringLiteral(title);
  return '''
import 'package:flutter_home_widget_native/flutter_home_widget_native_definition.dart';

/// Home-screen widget declaration. `fnw analyze` reads this file statically
/// and `fnw generate` emits the native sources and typed controller from it.
/// Edit the values below; keep every argument a compile-time literal.
const widget = CounterWidgetDefinition(
  // Unique dotted identifier. iOS uses it as the UserDefaults key inside the
  // App Group; Android, inside the widget SharedPreferences.
  id: $idLit,
  // Value shown before the first update lands in the native store.
  initialValue: 0,
  type: CounterValueType.integer,
  // Inclusive range enforced by the typed controller.
  min: 0,
  max: 99,
  // Human-readable caption under the value; also the widget display name.
  title: $titleLit,
  // Main text template. `{value}` interpolates the counter and `{status}`
  // the independent status text. A real newline splits the widget layout
  // into independent lines — e.g. '{value}\\n{status}' renders the value
  // large and the status as an adaptive caption below it.
  displayTemplate: '{value}',
  // Independent status text, persisted next to the value. Updating only the
  // value keeps the stored status, and `updateStatus` keeps the value.
  initialStatus: 'ready',
);
''';
}

/// Collision check before generation writes anything: the output base name
/// comes from the last dotted segment of the widget id, so two different ids
/// can share it (`com.example.steps` and `another.steps` both map to `steps`).
/// Returns an error message when [outDir] already holds artifacts of a
/// *different* widget id and [force] is false — personalized or not, silently
/// replacing another widget's files is never right. Same-id regeneration is
/// the documented workflow and writes freely.
String? generationCollision({
  required String outDir,
  required String base,
  required String widgetId,
  required bool force,
}) {
  if (force) return null;
  final irFile = File('$outDir/$base.ir.json');
  if (!irFile.existsSync()) return null;
  try {
    final existing = jsonDecode(irFile.readAsStringSync()) as Map;
    final existingId = existing['id'];
    if (existingId != widgetId) {
      return 'fnw: $outDir/$base.ir.json belongs to widget "$existingId", not '
          '"$widgetId" — both share the base name "$base". Refusing to '
          'overwrite its artifacts (including shared native files). Rename one '
          'widget or pass --force.';
    }
  } catch (_) {
    // Unreadable or non-IR json: treat as foreign content worth protecting.
    return 'fnw: $outDir/$base.ir.json exists and is not a readable widget IR. '
        'Refusing to overwrite; pass --force.';
  }
  return null;
}

/// Result of one doctor check.
final class DoctorCheck {
  const DoctorCheck(this.ok, this.label, [this.fix]);
  final bool ok;
  final String label;
  final String? fix;
}

/// Reads a text file or returns null.
String? _read(File f) => f.existsSync() ? f.readAsStringSync() : null;

/// Whether [yaml] declares [package] as a real dependency — not commented
/// out, not inside an unrelated key. Line-oriented: the dependency name must
/// start a yaml entry inside the dependencies/dev_dependencies section.
bool declaresDependency(String yaml, String package) {
  var inDeps = false;
  for (final raw in yaml.split('\n')) {
    final line = raw.replaceFirst(RegExp(r'\s*#.*$'), '');
    if (line.trim().isEmpty) continue;
    final indent = line.length - line.trimLeft().length;
    final topLevel = RegExp(r'^(\w[\w-]*)\s*:').firstMatch(line.trimLeft());
    if (indent == 0) {
      inDeps =
          topLevel != null &&
          (topLevel.group(1) == 'dependencies' ||
              topLevel.group(1) == 'dev_dependencies');
      continue;
    }
    if (inDeps &&
        RegExp('^$package\\s*:').hasMatch(line.trimLeft())) {
      return true;
    }
  }
  return false;
}

/// Parses plist XML into Dart values: dict → `Map<String, Object?>`,
/// array → `List<Object?>`, string/integer/real/date/data → `String`,
/// true/false → `bool`. Returns null when the document is not a readable
/// plist. Small recursive-descent parser — enough for entitlements and
/// Info.plist, and structured: a key inside a nested dict never leaks into
/// the top level the way a flat text search would.
Object? parsePlistXml(String xml) {
  var pos = 0;

  void skipWs() {
    while (pos < xml.length &&
        (xml[pos] == ' ' || xml[pos] == '\t' || xml[pos] == '\n' || xml[pos] == '\r')) {
      pos++;
    }
  }

  bool tryEat(String tag) {
    skipWs();
    if (xml.startsWith(tag, pos)) {
      pos += tag.length;
      return true;
    }
    return false;
  }

  String decodeEntities(String text) => text
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');

  String? readTextUntil(String closeTag) {
    final end = xml.indexOf(closeTag, pos);
    if (end < 0) return null;
    final text = xml.substring(pos, end);
    pos = end + closeTag.length;
    return decodeEntities(text);
  }

  Object? readValue() {
    skipWs();
    if (tryEat('<dict>')) {
      final map = <String, Object?>{};
      while (true) {
        if (tryEat('</dict>')) return map;
        if (!tryEat('<key>')) return null;
        final key = readTextUntil('</key>');
        if (key == null) return null;
        final value = readValue();
        if (value == null) return null;
        map[key] = value;
      }
    }
    if (tryEat('<array>')) {
      final list = <Object?>[];
      while (true) {
        if (tryEat('</array>')) return list;
        final value = readValue();
        if (value == null) return null;
        list.add(value);
      }
    }
    for (final tag in ['<string>', '<integer>', '<real>', '<date>', '<data>']) {
      if (tryEat(tag)) {
        final close = '</${tag.substring(1)}';
        return readTextUntil(close) ?? (throw StateError('unclosed'));
      }
    }
    if (tryEat('<true/>') || tryEat('<true />')) return true;
    if (tryEat('<false/>') || tryEat('<false />')) return false;
    return null;
  }

  try {
    // Skip the xml declaration and <plist ...> preamble.
    final start = xml.indexOf('<dict>');
    final arrayStart = xml.indexOf('<array>');
    if (start < 0 && arrayStart < 0) return null;
    if (arrayStart >= 0 && (start < 0 || arrayStart < start)) {
      pos = arrayStart;
    } else {
      pos = start;
    }
    return readValue();
  } catch (_) {
    return null;
  }
}

/// Whether [plistXml] grants exactly [group] inside the
/// `com.apple.security.application-groups` array — a similar group under
/// another key, or in a nested dict, does not count.
bool plistGrantsAppGroup(String plistXml, String group) {
  final root = parsePlistXml(plistXml);
  if (root is! Map) return false;
  final groups = root['com.apple.security.application-groups'];
  return groups is List && groups.contains(group);
}

/// The string value of a simple top-level `<key>` in [plistXml], or null.
String? plistStringValue(String plistXml, String key) {
  final root = parsePlistXml(plistXml);
  if (root is! Map) return null;
  final value = root[key];
  return value is String ? value : null;
}

/// One object of a `.pbxproj` file: its hex id, its `isa` type and the raw
/// body, from which scalar keys and reference lists are extracted on demand.
final class PbxObject {
  const PbxObject(this.id, this.isa, this.body);
  final String id;
  final String isa;
  final String body;

  /// Scalar value of [key] inside the object body — `key = value;` —
  /// quotes stripped. Nested inside `buildSettings` when the object is an
  /// XCBuildConfiguration: the body is scanned as a whole, which is what
  /// wiring keys need.
  String? scalar(String key) {
    final match = RegExp(
      '\\b${RegExp.escape(key)}\\s*=\\s*(?:"([^"]*)"|([^"\\s;]+))\\s*;',
    ).firstMatch(body);
    if (match == null) return null;
    return match.group(1) ?? match.group(2);
  }

  /// Reference ids of a list key — `key = ( AAAA /* x */, BBBB /* y */ );`.
  List<String> refs(String key) {
    final match = RegExp(
      '\\b${RegExp.escape(key)}\\s*=\\s*\\(([^)]*)\\)',
    ).firstMatch(body);
    if (match == null) return const [];
    return [
      for (final ref in RegExp('([A-F0-9]{24})').allMatches(match.group(1)!))
        ref.group(1)!,
    ];
  }

  /// Plain string items of a list key — `key = ( Foo.swift, "bar baz", );`.
  /// Unlike [refs], which only sees 24-char hex object ids, this returns the
  /// literal entries: synchronized-group membership exceptions are plain
  /// relative paths, not object references.
  List<String> stringList(String key) {
    final match = RegExp(
      '\\b${RegExp.escape(key)}\\s*=\\s*\\(([^)]*)\\)',
    ).firstMatch(body);
    if (match == null) return const [];
    final items = <String>[];
    for (final raw in match.group(1)!.split(',')) {
      var item = raw.replaceAll(RegExp('/\\*[^*]*\\*/'), '').trim();
      if (item.isEmpty) continue;
      if (item.startsWith('"') && item.endsWith('"') && item.length >= 2) {
        item = item.substring(1, item.length - 1);
      }
      if (item.isNotEmpty) items.add(item);
    }
    return items;
  }
}

/// Maps every object id inside a group `children` list to that group — the
/// inverse relation the pbxproj format omits, needed to resolve the real
/// disk path of a file reference by walking up the group hierarchy.
Map<String, PbxObject> pbxParentGroups(Map<String, PbxObject> objects) {
  final parents = <String, PbxObject>{};
  for (final obj in objects.values) {
    if (obj.isa != 'PBXGroup' && obj.isa != 'PBXVariantGroup') continue;
    for (final child in obj.refs('children')) {
      parents[child] = obj;
    }
  }
  return parents;
}

/// Resolves the real disk path of a file reference or group, relative to the
/// ios/ directory, by walking up the group hierarchy. Xcode semantics: each
/// object's `sourceTree` decides how its `path` is interpreted — `<group>`
/// (the default) is relative to the parent group, `SOURCE_ROOT` to the
/// project directory, `<absolute>` absolute. Organizational groups with only
/// a `name` and no `path` contribute nothing. Returns null for paths outside
/// the source tree (BUILT_PRODUCTS_DIR, SDKROOT) or with unexpanded
/// variables — the caller treats that as indeterminate, never as success.
String? resolvePbxDiskPath(
  Map<String, PbxObject> objects,
  Map<String, PbxObject> parents,
  String fileId,
) {
  final start = objects[fileId];
  if (start == null) return null;
  final components = <String>[];
  var node = start;
  for (var guard = 0; guard < 64; guard++) {
    final tree = (node.scalar('sourceTree') ?? '<group>').replaceAll('"', '');
    if (tree == 'BUILT_PRODUCTS_DIR' ||
        tree == 'SDKROOT' ||
        tree == 'DEVELOPER_DIR') {
      return null;
    }
    final ownPath = node.scalar('path');
    if (tree == '<absolute>') {
      if (ownPath == null) return null;
      components.insert(0, ownPath.startsWith('/') ? ownPath : '/$ownPath');
      break;
    }
    if (ownPath != null && ownPath.isNotEmpty) {
      components.insert(0, ownPath);
    }
    if (tree == 'SOURCE_ROOT') break;
    final parent = parents[node.id];
    if (parent == null) break; // root group: sits at the project directory
    node = parent;
  }
  final joined = components
      .join('/')
      .replaceAll(RegExp('/+'), '/')
      .replaceAll(RegExp('^\\./'), '');
  if (joined.isEmpty || joined.contains(r'$(')) return null;
  return joined;
}

/// Parses the object graph of a `.pbxproj` file: every `HEXID /* comment */ =
/// { ... };` entry with balanced braces. Keys are the 24-char object ids.
Map<String, PbxObject> parsePbxprojObjects(String text) {
  final objects = <String, PbxObject>{};
  final head = RegExp('([A-F0-9]{24}) /\\*[^*]*\\*/ = \\{');
  for (final match in head.allMatches(text)) {
    final id = match.group(1)!;
    var depth = 1;
    var i = match.end;
    while (i < text.length && depth > 0) {
      final ch = text[i];
      if (ch == '{') depth++;
      if (ch == '}') depth--;
      i++;
    }
    if (depth != 0) continue;
    final body = text.substring(match.end, i - 1);
    final isa = RegExp('isa\\s*=\\s*(\\w+)').firstMatch(body)?.group(1) ?? '';
    objects[id] = PbxObject(id, isa, body);
  }
  return objects;
}

/// Resolution status of an effective build setting for one build
/// configuration of one target.
enum EntitlementStatus { resolved, missing, indeterminate }

/// The effective value of one build setting in one configuration: the
/// resolved path relative to ios/ when [status] is
/// [EntitlementStatus.resolved], plus a human-readable detail for the
/// failing states so the diagnostic can name exactly what is absent or
/// could not be determined.
final class ConfigSettingResolution {
  const ConfigSettingResolution(this.status, [this.path, this.detail]);
  final EntitlementStatus status;
  final String? path;
  final String? detail;
}

String _expandEntitlementMacros(String value) => value
    .replaceAll('\$(SRCROOT)', '.')
    .replaceAll('\$(PROJECT_DIR)', '.')
    .replaceAll('\$(SOURCE_ROOT)', '.');

/// Reads a build setting from an xcconfig file, following `#include` chains
/// (depth-bounded). Returns null when no level defines it.
String? _xcconfigSetting(String path, String key, {int depth = 0}) {
  if (depth > 4) return null;
  final text = _read(File(path));
  if (text == null) return null;
  String? found;
  for (final raw in text.split('\n')) {
    final line = raw.replaceFirst(RegExp(r'\s*//.*$'), '').trim();
    final inc = RegExp('#include\\s+"([^"]+)"').firstMatch(line);
    if (inc != null) {
      final dir = path.substring(0, path.lastIndexOf('/'));
      final nested =
          _xcconfigSetting('$dir/${inc.group(1)}', key, depth: depth + 1);
      if (nested != null) found = nested;
      continue;
    }
    final match = RegExp('^${RegExp.escape(key)}\\s*=\\s*(.+?)\\s*\$').firstMatch(line);
    if (match != null) found = match.group(1);
  }
  return found;
}

/// Resolves the effective value of [settingKey] in EVERY configuration of
/// every native target — target name -> configuration name -> resolution.
/// The configuration list is enumerated from the project object graph, so a
/// configuration that simply drops the setting still appears and is
/// diagnosed by name as missing instead of silently passing. Lookup order
/// follows Xcode: the direct buildSettings value wins; otherwise the
/// baseConfigurationReference xcconfig chain is consulted. Values with
/// unexpandable variables are indeterminate — never a silent pass. Works
/// for CODE_SIGN_ENTITLEMENTS, INFOPLIST_FILE and any other path setting.
Map<String, Map<String, ConfigSettingResolution>> resolveSettingByConfig(
  Map<String, PbxObject> objects,
  Map<String, PbxObject> parents,
  String iosDir,
  String settingKey,
) {
  final result = <String, Map<String, ConfigSettingResolution>>{};
  for (final obj in objects.values.where((o) => o.isa == 'PBXNativeTarget')) {
    final name = obj.scalar('name');
    final listRef = RegExp('buildConfigurationList\\s*=\\s*([A-F0-9]{24})')
        .firstMatch(obj.body)
        ?.group(1);
    if (name == null || listRef == null) continue;
    final configList = objects[listRef];
    if (configList == null) continue;
    for (final configId in configList.refs('buildConfigurations')) {
      final config = objects[configId];
      if (config == null) continue;
      final configName = config.scalar('name') ?? configId;
      ConfigSettingResolution resolution;
      final direct = config.scalar(settingKey);
      final baseRefId = RegExp('baseConfigurationReference\\s*=\\s*([A-F0-9]{24})')
          .firstMatch(config.body)
          ?.group(1);
      if (direct != null) {
        final expanded = _expandEntitlementMacros(direct);
        resolution = expanded.contains(r'$(')
            ? ConfigSettingResolution(
                EntitlementStatus.indeterminate,
                null,
                'value "$direct" keeps unexpanded variables',
              )
            : ConfigSettingResolution(EntitlementStatus.resolved, expanded);
      } else if (baseRefId != null) {
        final rel = resolvePbxDiskPath(objects, parents, baseRefId);
        final xcvalue = rel == null
            ? null
            : _xcconfigSetting('$iosDir/$rel', settingKey);
        if (xcvalue == null) {
          resolution = ConfigSettingResolution(
            EntitlementStatus.missing,
            null,
            'neither the configuration nor its xcconfig define it',
          );
        } else {
          final expanded = _expandEntitlementMacros(xcvalue);
          resolution = expanded.contains(r'$(')
              ? ConfigSettingResolution(
                  EntitlementStatus.indeterminate,
                  null,
                  'xcconfig value "$xcvalue" keeps unexpanded variables',
                )
              : ConfigSettingResolution(EntitlementStatus.resolved, expanded);
        }
      } else {
        resolution = ConfigSettingResolution(
          EntitlementStatus.missing,
          null,
          'no direct setting and no base xcconfig',
        );
      }
      result.putIfAbsent(name, () => {})[configName] = resolution;
    }
  }
  return result;
}

/// The disk path — relative to ios/ — of the [widgetName].swift the
/// extension target actually compiles, or null when the target does not
/// compile it. The path comes from the project object graph, never from
/// convention: a consumer may legitimately compile
/// `StepsWidget/custom/StepsWidget.swift`, and then THAT file is the one
/// every other check must read. Both wiring
/// styles are supported. Classic membership: the file appears in the
/// target's PBXSourcesBuildPhase and its fileRef resolves through the group
/// hierarchy to a real file — a reference repointed at `missing/` fails even
/// when the original file still sits at the conventional location, because
/// the project no longer compiles it. Xcode 16 synchronized groups: the
/// target scans the folder itself, the file must exist inside the resolved
/// folder on disk, and a membership exception *linked to this very target*
/// that names the file excludes it. A file that merely exists on disk never
/// counts on its own.
String? compiledWidgetSourcePath(
  Map<String, PbxObject> objects,
  String widgetName,
  String iosDir,
) {
  final parents = pbxParentGroups(objects);
  PbxObject? widgetTarget;
  for (final obj in objects.values.where((o) => o.isa == 'PBXNativeTarget')) {
    if (obj.scalar('name') == widgetName ||
        obj.scalar('productName') == widgetName) {
      widgetTarget = obj;
      break;
    }
  }
  if (widgetTarget == null) return null;
  final swiftName = '$widgetName.swift';

  bool existsOnDisk(String relative) {
    final f = File('$iosDir/$relative');
    return f.existsSync();
  }

  // Xcode 16 synchronized groups: the target scans the folder itself.
  for (final groupId in widgetTarget.refs('fileSystemSynchronizedGroups')) {
    final group = objects[groupId];
    if (group == null) continue;
    final rel = resolvePbxDiskPath(objects, parents, groupId);
    if (rel == null) continue;
    final dir = Directory('$iosDir/$rel');
    if (!dir.existsSync()) continue;
    // The synchronized scan is recursive: the swift counts when present
    // anywhere below the group folder.
    final present = dir
        .listSync(recursive: true)
        .whereType<File>()
        .any((f) => f.uri.pathSegments.last == swiftName);
    if (!present) continue;
    // Membership exceptions linked to THIS target exclude files the folder
    // scan would otherwise compile. Entries are plain relative paths, not
    // object references.
    var excluded = false;
    for (final exId in group.refs('exceptions')) {
      final ex = objects[exId];
      if (ex == null ||
          ex.isa != 'PBXFileSystemSynchronizedBuildFileExceptionSet') {
        continue;
      }
      final targetRef = RegExp('\\btarget\\s*=\\s*([A-F0-9]{24})')
          .firstMatch(ex.body)
          ?.group(1);
      if (targetRef != widgetTarget.id) continue;
      final exceptions = ex.stringList('membershipExceptions');
      if (exceptions.any(
        (e) => e == swiftName || e.endsWith('/$swiftName'),
      )) {
        excluded = true;
      }
    }
    if (!excluded) {
      final hit = dir
          .listSync(recursive: true)
          .whereType<File>()
          .firstWhere(
            (f) => f.uri.pathSegments.last == swiftName,
          );
      final full = hit.path;
      final prefix = '$iosDir/';
      return full.startsWith(prefix) ? full.substring(prefix.length) : full;
    }
  }

  // Classic explicit membership: the swift file in the sources phase, with
  // its fileRef resolved through the group hierarchy to a real disk file.
  for (final phaseId in widgetTarget.refs('buildPhases')) {
    final phase = objects[phaseId];
    if (phase == null || phase.isa != 'PBXSourcesBuildPhase') continue;
    for (final buildFileId in phase.refs('files')) {
      final buildFile = objects[buildFileId];
      if (buildFile == null) continue;
      final fileRefId = RegExp('fileRef\\s*=\\s*([A-F0-9]{24})')
          .firstMatch(buildFile.body)
          ?.group(1);
      if (fileRefId == null) continue;
      final file = objects[fileRefId];
      final name = file?.scalar('path') ?? file?.scalar('name');
      if (name == null) continue;
      final leaf = name.split('/').last;
      if (leaf != swiftName) continue;
      final rel = resolvePbxDiskPath(objects, parents, fileRefId);
      if (rel != null && existsOnDisk(rel)) return rel;
    }
  }
  return null;
}

/// Whether the extension target compiles [widgetName].swift — thin wrapper
/// over [compiledWidgetSourcePath] for callers that only need the boolean.
bool widgetSourcesCompiled(
  Map<String, PbxObject> objects,
  String widgetName,
  String iosDir,
) =>
    compiledWidgetSourcePath(objects, widgetName, iosDir) != null;

/// Result of linking a widget extension through the project object graph.
final class PbxWidgetLink {
  const PbxWidgetLink({
    required this.hasTarget,
    required this.isAppExtension,
    required this.embeddedInRunner,
    this.hostTargetName,
  });
  final bool hasTarget;
  final bool isAppExtension;
  final bool embeddedInRunner;

  /// Name of the host application target the extension must embed into —
  /// `Runner` when present, else the single application target. Null means
  /// no suitable host could be determined.
  final String? hostTargetName;

  bool get complete => hasTarget && isAppExtension && embeddedInRunner;
}

/// The application target that hosts extensions in this project. Flutter
/// convention names it `Runner`; when several application targets exist and
/// none is Runner the host is indeterminate — embedding into any other
/// target (a second app, a test bundle) does not install the extension in
/// the app that ships.
PbxObject? hostApplicationTarget(Map<String, PbxObject> objects) {
  final apps = [
    for (final obj in objects.values.where((o) => o.isa == 'PBXNativeTarget'))
      if ((obj.scalar('productType') ?? '').endsWith('application')) obj,
  ];
  if (apps.isEmpty) return null;
  for (final app in apps) {
    if (app.scalar('name') == 'Runner') return app;
  }
  return apps.length == 1 ? apps.first : null;
}

/// Verifies through the project object graph — never by stray text — that
/// [widgetName] is a real extension target whose `.appex` product is embedded
/// in THE host application target: target → productReference (the appex
/// file), and the host target → its PlugIns copy-files phase
/// (dstSubfolderSpec 13) → that very same product reference. Comments alone,
/// an appex no phase references, embedding into Resources, or embedding into
/// any target other than the host application all fail.
PbxWidgetLink linkWidgetExtension(
  Map<String, PbxObject> objects,
  String widgetName,
) {
  PbxObject? widgetTarget;
  for (final obj in objects.values.where((o) => o.isa == 'PBXNativeTarget')) {
    if (obj.scalar('name') == widgetName ||
        obj.scalar('productName') == widgetName) {
      widgetTarget = obj;
      break;
    }
  }
  if (widgetTarget == null) {
    return const PbxWidgetLink(
      hasTarget: false,
      isAppExtension: false,
      embeddedInRunner: false,
    );
  }
  final isAppExtension =
      (widgetTarget.scalar('productType') ?? '').contains('app-extension');

  // The product file of the extension target: productReference → file object
  // whose path is `<widgetName>.appex`.
  final productRefId = RegExp(
    'productReference\\s*=\\s*([A-F0-9]{24})',
  ).firstMatch(widgetTarget.body)?.group(1);
  final productFile = productRefId == null ? null : objects[productRefId];
  final appexPath = productFile?.scalar('path') ?? productFile?.scalar('name');
  final productIsAppex = appexPath == '$widgetName.appex';

  final host = hostApplicationTarget(objects);
  final hostName = host?.scalar('name');
  var embedded = false;
  if (host != null && productIsAppex && productRefId != null) {
    for (final phaseId in host.refs('buildPhases')) {
      final phase = objects[phaseId];
      if (phase == null || phase.isa != 'PBXCopyFilesBuildPhase') continue;
      // Only the PlugIns destination (13) embeds an app extension — copying
      // the appex into Resources (7) or anywhere else does not install it.
      if (phase.scalar('dstSubfolderSpec') != '13') continue;
      for (final buildFileId in phase.refs('files')) {
        final buildFile = objects[buildFileId];
        if (buildFile == null) continue;
        final fileRefId = RegExp(
          'fileRef\\s*=\\s*([A-F0-9]{24})',
        ).firstMatch(buildFile.body)?.group(1);
        // The exact product reference of the extension target — not just
        // any file that happens to share the appex name.
        if (fileRefId != null && fileRefId == productRefId) {
          embedded = true;
        }
      }
    }
  }
  return PbxWidgetLink(
    hasTarget: true,
    isAppExtension: isAppExtension,
    embeddedInRunner: embedded,
    hostTargetName: hostName,
  );
}

/// Runs the integration checks for one app root. Returns the checks; the
/// caller formats and decides the exit code. [platform] is `ios`, `android`
/// or `all`. [generatedDir] is the generation output directory relative to
/// [root].
List<DoctorCheck> doctorChecks({
  required String root,
  required String generatedDir,
  required String platform,
}) {
  final checks = <DoctorCheck>[];
  final genDir = Directory('$root/$generatedDir');

  // --- common ---
  final pubspecText = _read(File('$root/pubspec.yaml')) ?? '';
  checks.add(
    DoctorCheck(
      declaresDependency(pubspecText, 'flutter_home_widget_native'),
      'pubspec.yaml declares the flutter_home_widget_native dependency',
      'add it under dependencies: `dart pub add flutter_home_widget_native` '
          '(or a path dependency while unpublished)',
    ),
  );

  final irFiles = genDir.existsSync()
      ? genDir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.ir.json'))
            .toList()
      : <File>[];
  checks.add(
    DoctorCheck(
      irFiles.isNotEmpty,
      'generated output present in $generatedDir',
      'run `dart run flutter_home_widget_native:fnw generate <definition.dart>`',
    ),
  );
  if (irFiles.isEmpty) return checks;

  final bases = [
    for (final f in irFiles)
      f.uri.pathSegments.last.replaceAll('.ir.json', ''),
  ];
  for (final base in bases) {
    checks.add(
      DoctorCheck(
        File('${genDir.path}/${base}_controller.dart').existsSync(),
        'typed controller ${base}_controller.dart generated',
        're-run `fnw generate` — the output is incomplete',
      ),
    );
  }

  final pascal = bases
      .map(
        (b) => b
            .split('_')
            .map((p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1))
            .join(),
      )
      .toList();

  // --- android ---
  if (platform == 'all' || platform == 'android') {
    if (!Directory('$root/android').existsSync()) {
      checks.add(
        DoctorCheck(
          false,
          'android/ host directory exists',
          'no Android host found — run `flutter create .` or scope the check '
              'with --platform ios',
        ),
      );
    } else {
      final manifestText =
          _read(File('$root/android/app/src/main/AndroidManifest.xml')) ?? '';
      checks.add(
        DoctorCheck(
          manifestText.contains(
            'dev.openbot.flutter_native_widgets.GLANCE_RECEIVER',
          ),
          'AndroidManifest.xml declares the GLANCE_RECEIVER meta-data',
          'copy the <meta-data> block from '
              '$generatedDir/native/android/AndroidManifest.snippet.xml into <application>',
        ),
      );
      for (var i = 0; i < bases.length; i++) {
        checks.add(
          DoctorCheck(
            manifestText.contains('${pascal[i]}WidgetReceiver'),
            'AndroidManifest.xml registers ${pascal[i]}WidgetReceiver',
            'copy the <receiver> block from the generated AndroidManifest.snippet.xml',
          ),
        );
        checks.add(
          DoctorCheck(
            File(
              '$root/android/app/src/main/res/xml/${bases[i]}_widget_info.xml',
            ).existsSync(),
            'widget provider xml ${bases[i]}_widget_info.xml in res/xml',
            'copy $generatedDir/native/android/app/src/main/res/xml/${bases[i]}_widget_info.xml',
          ),
        );
      }
      final gradleText =
          (_read(File('$root/android/app/build.gradle.kts')) ?? '') +
          (_read(File('$root/android/app/build.gradle')) ?? '');
      checks.add(
        DoctorCheck(
          gradleText.contains('androidx.glance:glance-appwidget'),
          'Glance dependency in android/app/build.gradle',
          'add `implementation("androidx.glance:glance-appwidget:1.1.1")` per the generated build.gradle.snippet.kts',
        ),
      );
      checks.add(
        DoctorCheck(
          gradleText.contains('kotlin.plugin.compose'),
          'Compose compiler plugin in android/app/build.gradle',
          'apply the generated build.gradle.snippet.kts and settings.gradle.snippet.kts blocks',
        ),
      );
    }
  }

  // --- ios ---
  if (platform == 'all' || platform == 'ios') {
    if (!Directory('$root/ios').existsSync()) {
      checks.add(
        DoctorCheck(
          false,
          'ios/ host directory exists',
          'no iOS host found — run `flutter create .` or scope the check '
              'with --platform android',
        ),
      );
    } else {
      final iosDir = '$root/ios';
      final pbxText =
          _read(File('$root/ios/Runner.xcodeproj/project.pbxproj')) ?? '';
      final objects = parsePbxprojObjects(pbxText);
      final pbxParents = pbxParentGroups(objects);
      final entitlementsConfigs = resolveSettingByConfig(
        objects,
        pbxParents,
        iosDir,
        'CODE_SIGN_ENTITLEMENTS',
      );
      final infoPlistConfigs = resolveSettingByConfig(
        objects,
        pbxParents,
        iosDir,
        'INFOPLIST_FILE',
      );
      // The App Group is a wiring-time choice — the reference host and real
      // consumers personalize it (the wiring script substitutes their own).
      // What makes the integration correct is CONSISTENCY on the real data
      // path: the EFFECTIVE Info.plist of each configuration declares what
      // the app-side plugin reads, the actually compiled widget swift
      // hardcodes what the extension reads, and the effective entitlements
      // of both targets must grant that one group. The generated
      // App.entitlements template only names the default.
      final appEntitlementsText =
          _read(File('${genDir.path}/native/ios/App.entitlements')) ?? '';
      final groupMatch = RegExp(
        '<string>(group\\.[^<]+)</string>',
      ).firstMatch(appEntitlementsText);
      final templateGroup = groupMatch?.group(1);

      for (final name in pascal) {
        final widgetName = '${name}Widget';
        final link = linkWidgetExtension(objects, widgetName);
        checks.add(
          DoctorCheck(
            link.complete,
            'Xcode project wires and embeds the $widgetName extension target',
            link.hasTarget
                ? (link.embeddedInRunner
                      ? 'the $widgetName target does not produce an app extension — check its productType'
                      : '$widgetName.appex is not embedded in the app target — re-run `ruby <package>/tool/ios_wire_widget_extension.rb ios $widgetName <app-group>`')
                : 'run `ruby <package>/tool/ios_wire_widget_extension.rb ios $widgetName <app-group>` as the generated ios/INTEGRATION.md describes',
          ),
        );
        // The compiled swift path comes from the project object graph — a
        // consumer compiling a customized copy at a non-conventional path
        // is valid wiring, and THAT file is what the other checks read.
        final compiledPath = compiledWidgetSourcePath(objects, widgetName, iosDir);
        final conventionalOnDisk =
            File('$root/ios/$widgetName/$widgetName.swift').existsSync();
        checks.add(
          DoctorCheck(
            compiledPath != null,
            'extension sources at ios/$widgetName/ belong to the target',
            conventionalOnDisk
                ? '$widgetName.swift exists but the target does not compile it — the project reference is missing, excluded from the target, or resolves to a path that does not exist; add it to the $widgetName target compile sources'
                : 'copy the generated native/ios/$widgetName folder into ios/ (the wiring script does it)',
          ),
        );
        final hostName = link.hostTargetName ?? 'Runner';

        // The EFFECTIVE Info.plist of the host target, per configuration —
        // Xcode reads the file INFOPLIST_FILE points at in each
        // configuration, so a per-configuration override silently decides
        // which group and kind the app actually uses.
        final plistGroups = <String, String?>{};
        final plistFiles = <String, String>{};
        final hostPlistConfigs = infoPlistConfigs[hostName];
        if (hostPlistConfigs == null || hostPlistConfigs.isEmpty) {
          checks.add(
            DoctorCheck(
              false,
              '$hostName is configured with INFOPLIST_FILE',
              'the host target has no configurations — re-run the ios wiring script',
            ),
          );
        } else {
          for (final entry in hostPlistConfigs.entries) {
            final config = entry.key;
            final resolution = entry.value;
            if (resolution.status == EntitlementStatus.missing) {
              checks.add(
                DoctorCheck(
                  false,
                  '$hostName ($config) has INFOPLIST_FILE',
                  'configuration $config of $hostName lacks INFOPLIST_FILE (${resolution.detail}) — set it in the project',
                ),
              );
              continue;
            }
            if (resolution.status == EntitlementStatus.indeterminate) {
              checks.add(
                DoctorCheck(
                  false,
                  '$hostName ($config) Info.plist is determinable',
                  'configuration $config of $hostName: ${resolution.detail} — use a literal path so the integration can be verified',
                ),
              );
              continue;
            }
            final raw = resolution.path!;
            final rel = raw.startsWith('./') ? raw.substring(2) : raw;
            plistFiles[config] = rel;
            final plistText = _read(File('$root/ios/$rel'));
            if (plistText == null) {
              checks.add(
                DoctorCheck(
                  false,
                  '$hostName ($config) effective Info.plist ($rel) exists',
                  'configuration $config of $hostName points INFOPLIST_FILE at $rel but no such file exists under ios/',
                ),
              );
              continue;
            }
            final plistGroup = plistStringValue(
              plistText,
              'FlutterNativeWidgetsAppGroup',
            );
            final plistKind = plistStringValue(
              plistText,
              'FlutterNativeWidgetsWidgetKind',
            );
            plistGroups[config] = plistGroup;
            checks.add(
              DoctorCheck(
                plistGroup != null &&
                    plistGroup.startsWith('group.') &&
                    plistKind == widgetName,
                '$hostName ($config) Info.plist ($rel) declares the widget group and kind',
                'in $rel: set FlutterNativeWidgetsAppGroup to the App Group of both targets (e.g. $templateGroup) and FlutterNativeWidgetsWidgetKind to $widgetName',
              ),
            );
          }
        }

        // Consistency of the group across configurations: different values
        // per configuration mean the app talks to different containers
        // depending on how it was built.
        final distinctGroups = plistGroups.values.whereType<String>().toSet();
        String? effectiveGroup;
        if (distinctGroups.length == 1) {
          effectiveGroup = distinctGroups.single;
        } else if (distinctGroups.length > 1) {
          final detail = [
            for (final entry in plistGroups.entries)
              if (entry.value != null)
                '${entry.key} (${plistFiles[entry.key]}): ${entry.value}',
          ].join(', ');
          checks.add(
            DoctorCheck(
              false,
              'consistent FlutterNativeWidgetsAppGroup across configurations',
              'the effective Info.plist disagrees per configuration — $detail; use one App Group everywhere',
            ),
          );
        }

        // The wired extension reads its own hardcoded group from the file
        // the target ACTUALLY compiles — never a conventional path, since a
        // customized copy may be the real one.
        if (effectiveGroup != null && compiledPath != null) {
          final wiredSwift = _read(File('$root/ios/$compiledPath')) ?? '';
          final wiredGroup = RegExp(
            'appGroup\\s*=\\s*"(group\\.[^"]+)"',
          ).firstMatch(wiredSwift)?.group(1);
          checks.add(
            DoctorCheck(
              wiredGroup == effectiveGroup,
              'compiled $widgetName.swift ($compiledPath) appGroup matches the effective Info.plist',
              wiredGroup == null
                  ? 'the compiled $compiledPath declares no appGroup — copy the generated file again and personalize the group consistently'
                  : 'the compiled extension uses $wiredGroup but the app reads $effectiveGroup — personalize BOTH to the same App Group',
            ),
          );
        }

        if (effectiveGroup != null) {
          // Entitlements must be the files the targets are actually
          // configured with — follow CODE_SIGN_ENTITLEMENTS in the project,
          // not conventional paths that may sit on disk unused. EVERY
          // configuration is enumerated, so dropping the setting from one
          // is diagnosed by name.
          for (final target in [hostName, widgetName]) {
            final configs = entitlementsConfigs[target];
            if (configs == null || configs.isEmpty) {
              checks.add(
                DoctorCheck(
                  false,
                  '$target is configured with CODE_SIGN_ENTITLEMENTS',
                  'the wiring sets CODE_SIGN_ENTITLEMENTS per target — re-run the ios wiring script',
                ),
              );
              continue;
            }
            for (final entry in configs.entries) {
              final resolution = entry.value;
              if (resolution.status == EntitlementStatus.missing) {
                checks.add(
                  DoctorCheck(
                    false,
                    '$target (${entry.key}) has CODE_SIGN_ENTITLEMENTS',
                    'configuration ${entry.key} of $target lacks CODE_SIGN_ENTITLEMENTS (${resolution.detail}) — re-run the ios wiring script or set it in the project',
                  ),
                );
                continue;
              }
              if (resolution.status == EntitlementStatus.indeterminate) {
                checks.add(
                  DoctorCheck(
                    false,
                    '$target (${entry.key}) entitlements are determinable',
                    'configuration ${entry.key} of $target: ${resolution.detail} — use a literal path so the integration can be verified',
                  ),
                );
                continue;
              }
              final raw = resolution.path!;
              final rel = raw.startsWith('./') ? raw.substring(2) : raw;
              final entText = _read(File('$root/ios/$rel')) ?? '';
              checks.add(
                DoctorCheck(
                  entText.isNotEmpty &&
                      plistGrantsAppGroup(entText, effectiveGroup),
                  '$target (${entry.key}) entitlements ($rel) grant the App Group $effectiveGroup',
                  'configuration ${entry.key} of $target points at $rel — grant exactly $effectiveGroup there or fix CODE_SIGN_ENTITLEMENTS',
                ),
              );
            }
          }
        }
      }
    }
  }

  return checks;
}

/// All artifacts generation would write for one widget, as an ordered
/// path-to-content plan. Computed in memory before anything touches disk, so
/// callers can preflight every destination.
///
/// [emitters] is injected by the caller (bin/fnw.dart) because the native
/// emitters live in native_emit.dart; keeping this library free of that
/// import preserves the compiler layering.
Map<String, String> planWidgetArtifacts({
  required String outDir,
  required String base,
  required String irJson,
  required String controller,
  required Map<String, String> nativeSources,
}) {
  return {
    '$outDir/$base.ir.json': irJson,
    '$outDir/${base}_controller.dart': controller,
    for (final entry in nativeSources.entries)
      '$outDir/native/${entry.key}': entry.value,
  };
}

/// Preflight for `create`: every planned destination that already exists with
/// different content is a conflict — personalized files, foreign files with no
/// IR, artifacts of another widget. Identical files are reused silently.
/// Returns the conflict descriptions, empty when the plan is safe to write.
/// [force] disables the protection entirely.
List<String> preflightConflicts(
  Map<String, String> plan, {
  required bool force,
}) {
  if (force) return const [];
  final conflicts = <String>[];
  for (final entry in plan.entries) {
    final file = File(entry.key);
    if (!file.existsSync()) continue;
    String existing;
    try {
      existing = file.readAsStringSync();
    } catch (_) {
      conflicts.add('${entry.key} exists and is not readable');
      continue;
    }
    if (existing != entry.value) {
      conflicts.add(
        '${entry.key} already exists with different content '
        '(personalized or foreign). Not overwriting without --force.',
      );
    }
  }
  return conflicts;
}

// --- file destination identity and safe plan writing (create) ---

final Map<String, bool> _caseInsensitiveCache = {};

/// Whether the volume containing [dir] ignores case in file names. Probed
/// once per directory by creating a probe file and looking it up with a
/// differently-cased name — APFS is case-insensitive by default on macOS but
/// not always, so this must be measured, never assumed.
bool volumeIgnoresCase(String dir) {
  return _caseInsensitiveCache.putIfAbsent(dir, () {
    Directory? probeDir;
    try {
      // An exclusive temp directory: nothing inside it can belong to the
      // consumer, so the probe can never overwrite or delete a foreign file.
      probeDir = Directory(dir).createTempSync('.fnw_probe_');
      File('${probeDir.path}/probe').writeAsStringSync('');
      return File('${probeDir.path}/PROBE').existsSync();
    } catch (_) {
      // Probe impossible — the volume semantics are undetermined. Folding is
      // the conservative choice: a false duplicate is recoverable, a false
      // overwrite loses the consumer's data.
      return true;
    } finally {
      try {
        probeDir?.deleteSync(recursive: true);
      } catch (_) {}
    }
  });
}

/// Canonical identity of a destination path, resolved in filesystem order:
/// segments are walked left to right following symlinks as they are met, and
/// `..` only ever pops an already symlink-free prefix — matching what the
/// kernel does. `fixtures/parent/link/../x` where `link` points elsewhere
/// therefore resolves inside the link target's parent, never lexically
/// erases `link`. Case folds when the volume ignores case.
String canonicalDestination(String path, {bool foldCase = true}) {
  final abs = File(path).absolute.path;
  final resolved = <String>[];
  for (final seg in abs.split('/')) {
    if (seg.isEmpty || seg == '.') continue;
    if (seg == '..') {
      // Safe: everything in [resolved] is already symlink-free because links
      // are followed as they are encountered.
      if (resolved.isNotEmpty) resolved.removeLast();
      continue;
    }
    resolved.add(seg);
    final current = '/${resolved.join('/')}';
    if (FileSystemEntity.typeSync(current, followLinks: false) ==
        FileSystemEntityType.link) {
      try {
        final target = File(current).resolveSymbolicLinksSync();
        resolved
          ..clear()
          ..addAll(target.split('/').where((c) => c.isNotEmpty));
      } catch (_) {
        // Broken link: keep the lexical component — nothing better exists.
      }
    }
  }
  var normalized = '/${resolved.join('/')}';
  // Probe the volume where the destination will actually live: ascend from
  // the immediate parent to the nearest ancestor that exists — a missing
  // parent chain must never fall back to the root volume, whose semantics
  // (and probe writability) can differ from the destination's.
  var probeDir = normalized.substring(0, normalized.lastIndexOf('/'));
  while (probeDir.isNotEmpty &&
      probeDir != '/' &&
      FileSystemEntity.typeSync(probeDir) != FileSystemEntityType.directory) {
    final up = probeDir.substring(0, probeDir.lastIndexOf('/'));
    probeDir = up.isEmpty ? '/' : up;
  }
  if (foldCase &&
      FileSystemEntity.typeSync(probeDir) == FileSystemEntityType.directory &&
      volumeIgnoresCase(probeDir)) {
    normalized = normalized.toLowerCase();
  }
  return normalized;
}

/// Outcome of writing a content plan with full rollback support.
final class PlanWriteResult {
  const PlanWriteResult({this.error, this.rollbackErrors = const []});
  final String? error;
  final List<String> rollbackErrors;
  bool get ok => error == null;
}

/// Writes [plan] (path -> content) preserving bytes and permissions exactly:
/// files whose content already matches are never touched; replaced files are
/// restored byte-exactly with their original permission bits on rollback;
/// protected files with different content cause the operation to fail.
/// Directories created along the way are removed again on rollback, but only
/// when empty. Rollback errors are collected, never thrown — the original
/// diagnostic is never lost.
PlanWriteResult writePlanWithRollback(Map<String, String> plan) {
  final createdFiles = <File>[];
  final replaced = <File, (List<int>, int)>{};
  final createdDirs = <Directory>[];
  final errors = <String>[];
  // Preflight: a protected (read-only) file with different content is never
  // forced — not even with the caller's force flag. Abort before touching
  // anything, original bytes and permissions untouched.
  for (final entry in plan.entries) {
    final file = File(entry.key);
    if (!file.existsSync()) continue;
    final existing = file.readAsBytesSync();
    if (_bytesEqual(existing, utf8.encode(entry.value))) continue;
    if (file.statSync().mode & 0x80 == 0) {
      return PlanWriteResult(
        error: '${entry.key} is read-only and its content differs — not '
            'overwriting a protected file. Make it writable yourself if you '
            'really want it regenerated.',
      );
    }
  }
  try {
    for (final entry in plan.entries) {
      final file = File(entry.key);
      final missing = <Directory>[];
      var cursor = file.parent;
      while (cursor.path != '/' && !cursor.existsSync()) {
        missing.insert(0, cursor);
        cursor = cursor.parent;
      }
      file.parent.createSync(recursive: true);
      for (final dir in missing) {
        if (!createdDirs.any((d) => d.path == dir.path)) createdDirs.add(dir);
      }
      final content = utf8.encode(entry.value);
      if (file.existsSync()) {
        final existing = file.readAsBytesSync();
        if (_bytesEqual(existing, content)) continue; // identical: untouched
        final stat = file.statSync();
        replaced[file] = (existing, stat.mode);
        file.writeAsBytesSync(content);
      } else {
        file.writeAsBytesSync(content);
        createdFiles.add(file);
      }
    }
    return const PlanWriteResult();
  } catch (e) {
    errors.add('$e');
  }
  final rollbackErrors = <String>[];
  for (final file in createdFiles) {
    try {
      if (file.existsSync()) file.deleteSync();
    } catch (e) {
      rollbackErrors.add('could not remove ${file.path}: $e');
    }
  }
  for (final entry in replaced.entries) {
    try {
      entry.key.writeAsBytesSync(entry.value.$1);
    } catch (e) {
      rollbackErrors.add('could not restore ${entry.key.path}: $e');
    }
  }
  // Clean up directories this write created, deepest first, only when empty.
  for (final dir in createdDirs.reversed) {
    try {
      if (dir.existsSync() && dir.listSync().isEmpty) dir.deleteSync();
    } catch (e) {
      rollbackErrors.add('could not clean up ${dir.path}: $e');
    }
  }
  return PlanWriteResult(
    error: errors.isEmpty ? null : errors.first,
    rollbackErrors: rollbackErrors,
  );
}

bool _bytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
