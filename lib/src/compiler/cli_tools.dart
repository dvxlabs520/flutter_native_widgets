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

/// Whether [plistXml] grants exactly [group] inside the
/// `com.apple.security.application-groups` array — a similar group under
/// another key does not count.
bool plistGrantsAppGroup(String plistXml, String group) {
  final match = RegExp(
    '<key>com\\.apple\\.security\\.application-groups</key>\\s*<array>([\\s\\S]*?)</array>',
  ).firstMatch(plistXml);
  if (match == null) return false;
  return match.group(1)!.contains('<string>$group</string>');
}

/// The string value of a simple `<key>` in [plistXml], or null.
String? plistStringValue(String plistXml, String key) {
  final match = RegExp(
    '<key>$key</key>\\s*<string>([^<]*)</string>',
  ).firstMatch(plistXml);
  return match?.group(1);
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

/// Resolves the entitlements file each target configuration uses, following
/// the project object graph: target -> buildConfigurationList -> each
/// XCBuildConfiguration -> buildSettings.CODE_SIGN_ENTITLEMENTS. Normal path
/// macros ($(SRCROOT), $(PROJECT_DIR)) expand to the ios/ directory. Returns
/// target name -> configuration name -> entitlements path relative to ios/.
Map<String, Map<String, String>> entitlementsByTargetConfig(
  Map<String, PbxObject> objects,
) {
  final result = <String, Map<String, String>>{};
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
      final ent = config.scalar('CODE_SIGN_ENTITLEMENTS');
      if (ent == null) continue;
      final configName = config.scalar('name') ?? configId;
      // xcconfig indirection: a baseConfigurationReference means build
      // settings may come from a file the doctor cannot fully evaluate —
      // still report the direct value, expanding normal path macros.
      final expanded = ent
          .replaceAll('\$(SRCROOT)', '.')
          .replaceAll('\$(PROJECT_DIR)', '.')
          .replaceAll('\$(SOURCE_ROOT)', '.');
      result.putIfAbsent(name, () => {})[configName] = expanded;
    }
  }
  return result;
}

/// Whether the extension target actually compiles [widgetName].swift: the
/// file appears in the target's PBXSourcesBuildPhase, or the target uses a
/// synchronized root group covering the widget folder (Xcode 16 style) whose
/// exceptions do not exclude it. A file that merely exists on disk does not
/// count.
bool widgetSourcesCompiled(Map<String, PbxObject> objects, String widgetName) {
  PbxObject? widgetTarget;
  for (final obj in objects.values.where((o) => o.isa == 'PBXNativeTarget')) {
    if (obj.scalar('name') == widgetName ||
        obj.scalar('productName') == widgetName) {
      widgetTarget = obj;
      break;
    }
  }
  if (widgetTarget == null) return false;

  // Xcode 16 synchronized groups: the target scans the folder itself.
  for (final groupId in widgetTarget.refs('fileSystemSynchronizedGroups')) {
    final group = objects[groupId];
    if (group == null) continue;
    final path = group.scalar('path') ?? group.scalar('name') ?? '';
    if (path == widgetName || path.endsWith('/$widgetName')) {
      // Exceptions can exclude files from an otherwise synchronized folder.
      for (final exId in group.refs('exceptions')) {
        final ex = objects[exId];
        if (ex != null &&
            ex.refs('membershipExceptions').isNotEmpty &&
            ex.body.contains('$widgetName.swift')) {
          return false;
        }
      }
      return true;
    }
  }

  // Classic explicit membership: the swift file in the sources phase.
  for (final phaseId in widgetTarget.refs('buildPhases')) {
    final phase = objects[phaseId];
    if (phase == null || phase.isa != 'PBXSourcesBuildPhase') continue;
    for (final buildFileId in phase.refs('files')) {
      final buildFile = objects[buildFileId];
      if (buildFile == null) continue;
      final fileRefId = RegExp('fileRef\\s*=\\s*([A-F0-9]{24})')
          .firstMatch(buildFile.body)
          ?.group(1);
      final file = fileRefId == null ? null : objects[fileRefId];
      final name = file?.scalar('path') ?? file?.scalar('name');
      if (name == '$widgetName.swift' || (name ?? '').endsWith('/$widgetName.swift')) {
        return true;
      }
    }
  }
  return false;
}

/// Result of linking a widget extension through the project object graph.
final class PbxWidgetLink {
  const PbxWidgetLink({
    required this.hasTarget,
    required this.isAppExtension,
    required this.embeddedInRunner,
  });
  final bool hasTarget;
  final bool isAppExtension;
  final bool embeddedInRunner;

  bool get complete => hasTarget && isAppExtension && embeddedInRunner;
}

/// Verifies through the project object graph — never by stray text — that
/// [widgetName] is a real extension target whose `.appex` product is embedded
/// in the host app target: target → productReference (the appex file), and
/// the host target → its embed copy-files phase → that very same file.
/// Comments alone, or an appex that exists but no phase references, fail.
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

  // The host (non-extension) targets and their embed phases.
  var embedded = false;
  for (final host in objects.values.where(
    (o) => o.isa == 'PBXNativeTarget' && o.id != widgetTarget!.id,
  )) {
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
        if (fileRefId != null &&
            fileRefId == productRefId &&
            productIsAppex) {
          embedded = true;
        }
        // Also count a reference to any file object that IS the appex.
        final referenced = fileRefId == null ? null : objects[fileRefId];
        if ((referenced?.scalar('path') ?? referenced?.scalar('name')) ==
            '$widgetName.appex') {
          embedded = true;
        }
      }
    }
  }
  return PbxWidgetLink(
    hasTarget: true,
    isAppExtension: isAppExtension,
    embeddedInRunner: embedded && productIsAppex,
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
      final pbxText =
          _read(File('$root/ios/Runner.xcodeproj/project.pbxproj')) ?? '';
      final objects = parsePbxprojObjects(pbxText);
      final entitlementsConfigs = entitlementsByTargetConfig(objects);
      final appEntitlementsText =
          _read(File('${genDir.path}/native/ios/App.entitlements')) ?? '';
      final groupMatch = RegExp(
        '<string>(group\\.[^<]+)</string>',
      ).firstMatch(appEntitlementsText);
      final group = groupMatch?.group(1);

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
        final sourcesOnDisk =
            File('$root/ios/$widgetName/$widgetName.swift').existsSync();
        checks.add(
          DoctorCheck(
            sourcesOnDisk && widgetSourcesCompiled(objects, widgetName),
            'extension sources at ios/$widgetName/ belong to the target',
            sourcesOnDisk
                ? '$widgetName.swift exists but is not in the target compile sources (nor a synchronized group) — add it to the $widgetName target'
                : 'copy the generated native/ios/$widgetName folder into ios/ (the wiring script does it)',
          ),
        );
        if (group != null) {
          // Entitlements must be the files the targets are actually configured
          // with — follow CODE_SIGN_ENTITLEMENTS in the project, not
          // conventional paths that may sit on disk unused.
          for (final target in ['Runner', widgetName]) {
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
            // Every configuration must resolve to a real file granting the
            // group — a correct Release does not excuse a broken Debug.
            for (final entry in configs.entries) {
              final rel = entry.value.startsWith('./')
                  ? entry.value.substring(2)
                  : entry.value;
              final entText = _read(File('$root/ios/$rel')) ?? '';
              checks.add(
                DoctorCheck(
                  entText.isNotEmpty && plistGrantsAppGroup(entText, group),
                  '$target (${entry.key}) entitlements ($rel) grant the App Group $group',
                  'configuration ${entry.key} of $target points at $rel — grant exactly $group there or fix CODE_SIGN_ENTITLEMENTS',
                ),
              );
            }
          }
        }
        final infoPlistText =
            _read(File('$root/ios/Runner/Info.plist')) ?? '';
        checks.add(
          DoctorCheck(
            group != null &&
                plistStringValue(infoPlistText, 'FlutterNativeWidgetsAppGroup') ==
                    group,
            'Info.plist declares FlutterNativeWidgetsAppGroup',
            'add the FlutterNativeWidgetsAppGroup key with value $group to ios/Runner/Info.plist',
          ),
        );
        checks.add(
          DoctorCheck(
            plistStringValue(
                  infoPlistText,
                  'FlutterNativeWidgetsWidgetKind',
                ) ==
                widgetName,
            'Info.plist declares FlutterNativeWidgetsWidgetKind',
            'add the FlutterNativeWidgetsWidgetKind key with value $widgetName to ios/Runner/Info.plist',
          ),
        );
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
