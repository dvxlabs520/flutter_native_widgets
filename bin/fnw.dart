/// `fnw` — the flutter_home_widget_native compiler CLI.
///
/// `dart run flutter_home_widget_native:fnw analyze <definition.dart>`
/// `dart run flutter_home_widget_native:fnw generate <definition.dart> [--out <dir>]`
/// `dart run flutter_home_widget_native:fnw create <name> [--id app.counter]`
/// `dart run flutter_home_widget_native:fnw doctor [--platform ios|android|all]`
///
/// `analyze` statically reads a declaration file and prints diagnostics for
/// unknown field references, bad parameters and range problems.
/// `generate` writes, per declared widget, `<base>.ir.json` (the contract for
/// the native generators), `<base>_controller.dart` (typed Dart API) and the
/// native WidgetKit/Glance sources under `native/`.
/// `create` scaffolds a documented definition and generates from it without
/// overwriting existing files unless `--force` is given.
/// `doctor` checks the effective host integration and exits non-zero when
/// any check fails.
library;

import 'dart:io';

import 'package:args/args.dart';
import 'package:flutter_home_widget_native/src/compiler/cli_tools.dart';
import 'package:flutter_home_widget_native/src/compiler/emit.dart';
import 'package:flutter_home_widget_native/src/compiler/extract.dart';
import 'package:flutter_home_widget_native/src/compiler/native_emit.dart';
import 'package:flutter_home_widget_native/src/compiler/validate.dart';

void main(List<String> args) {
  ArgParser generateOptions() => ArgParser()
    ..addOption(
      'out',
      abbr: 'o',
      help: 'Output directory (default: [file dir]/generated).',
    )
    ..addOption(
      'app-group',
      help: 'iOS App Group shared by the host app and the widget extension.',
      defaultsTo: 'group.flutter_native_widgets',
    )
    ..addOption(
      'android-package',
      help:
          'applicationId package of the host app, used for the Kotlin sources.',
      defaultsTo: 'com.example.widgets',
    )
    ..addFlag(
      'force',
      negatable: false,
      help: 'Overwrite artifacts that belong to a different widget id sharing '
          'the same output base name. Without it, generation protects them.',
    );

  final parser = ArgParser()
    ..addCommand('analyze')
    ..addCommand('generate', generateOptions())
    ..addCommand(
      'create',
      generateOptions()
        ..addOption('id', help: 'Dotted widget id (default: app.<name>).')
        ..addOption('title', help: 'Widget caption (default: capitalized name).')
        ..addOption(
          'path',
          help: 'Definition file (default: lib/<name>_widget_definition.dart).',
        )
        ..addFlag(
          'generate',
          defaultsTo: true,
          help: 'Run analyze+generate after writing the definition.',
        ),
    )
    ..addCommand(
      'doctor',
      ArgParser()
        ..addOption(
          'platform',
          defaultsTo: 'all',
          allowed: ['ios', 'android', 'all'],
          help: 'Platform to check.',
        )
        ..addOption(
          'generated-dir',
          defaultsTo: 'lib/generated',
          help: 'Generation output directory, relative to the app root.',
        ),
    )
    ..addFlag('help', abbr: 'h', negatable: false);

  late ArgResults results;
  try {
    results = parser.parse(args);
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    exit(2);
  }

  final command = results.command;
  if (results['help'] as bool || command == null) {
    stdout.writeln(
      'Usage: fnw analyze|generate <definition.dart> [--out dir]\n'
      '       fnw create <name> [--id app.counter] [--title T] [--force] [--no-generate]\n'
      '       fnw doctor [--platform ios|android|all] [--generated-dir lib/generated]',
    );
    exit(command == null || results['help'] as bool ? 0 : 2);
  }

  if (command.name == 'doctor') {
    final checks = doctorChecks(
      root: Directory.current.path,
      generatedDir: command['generated-dir'] as String,
      platform: command['platform'] as String,
    );
    var failures = 0;
    for (final c in checks) {
      if (c.ok) {
        stdout.writeln('[ok]   ${c.label}');
      } else {
        failures++;
        stdout.writeln('[fail] ${c.label}');
        if (c.fix != null) stdout.writeln('       fix: ${c.fix}');
      }
    }
    stdout.writeln(
      failures == 0
          ? 'fnw doctor: ${checks.length} checks passed'
          : 'fnw doctor: $failures of ${checks.length} checks failed',
    );
    exit(failures == 0 ? 0 : 1);
  }

  if (command.name == 'create') {
    if (command.rest.length != 1) {
      stderr.writeln('fnw create: exactly one widget name is required');
      exit(2);
    }
    final name = command.rest.single;
    if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name)) {
      stderr.writeln('fnw create: name must be snake_case, e.g. steps');
      exit(2);
    }
    final id = command['id'] as String? ?? 'app.$name';
    final title =
        command['title'] as String? ?? name[0].toUpperCase() + name.substring(1);
    final path =
        command['path'] as String? ?? 'lib/${name}_widget_definition.dart';
    // Validate every input and plan every destination before writing a single
    // byte: a failed create leaves no files behind.
    if (!widgetIdPattern.hasMatch(id)) {
      stderr.writeln(
        "fnw create: malformed id '$id'; expected dotted identifier segments "
        'like com.example.$name',
      );
      exit(2);
    }
    final target = File(path);
    final definitionContent = createTemplate(id: id, title: title);
    // Full plan as an ordered list of (path, content) pairs — validated for
    // duplicate destinations BEFORE collapsing into a map, because a map
    // would silently drop the first of two different contents sharing a path.
    final planEntries = <MapEntry<String, String>>[
      MapEntry(path, definitionContent),
    ];
    if (command['generate'] as bool) {
      final extraction = extractWidgets(definitionContent, path: path);
      if (extraction.widgets.isEmpty || extraction.hasErrors) {
        stderr.writeln('fnw create: internal error — the template itself does not analyze');
        exit(1);
      }
      final outDir =
          command['out'] as String? ?? '${target.parent.path}/generated';
      final appGroup = command['app-group'] as String;
      final androidPackage = command['android-package'] as String;
      for (final w in extraction.widgets) {
        final base = irBaseName(w.ir.id);
        planEntries.addAll(
          planWidgetArtifacts(
            outDir: outDir,
            base: base,
            irJson: emitIrJson(w.ir),
            controller: emitCounterController(w.ir),
            nativeSources: {
              for (final source in [
                ...emitSwiftSources(w.ir, appGroup: appGroup),
                ...emitKotlinSources(w.ir, packageName: androidPackage),
              ])
                source.relativePath: source.content,
            },
          ).entries,
        );
      }
    }
    // Duplicate destinations on normalized paths are usage errors — an
    // aliasing --path/--out combination must never write two different
    // contents to the same file.
    final seen = <String, String>{};
    for (final entry in planEntries) {
      final norm = canonicalDestination(entry.key);
      final first = seen[norm];
      if (first != null) {
        stderr.writeln(
          'fnw create: destinations "$first" and "${entry.key}" are the same '
          'file — choose a different --path or --out.',
        );
        exit(2);
      }
      seen[norm] = entry.key;
      if (FileSystemEntity.typeSync(entry.key) ==
          FileSystemEntityType.directory) {
        stderr.writeln(
          'fnw create: ${entry.key} is a directory — nothing written.',
        );
        exit(1);
      }
      // A file anywhere in the parent chain blocks the write — fail before
      // touching the tree.
      var parentCursor = File(entry.key).parent;
      while (parentCursor.path != '/' && parentCursor.path != '.') {
        final type = FileSystemEntity.typeSync(parentCursor.path);
        if (type == FileSystemEntityType.file) {
          stderr.writeln(
            'fnw create: ${parentCursor.path} is a file where a directory is '
            'needed — nothing written.',
          );
          exit(1);
        }
        if (type == FileSystemEntityType.directory) break;
        parentCursor = parentCursor.parent;
      }
    }
    // Plan and write the same resolved destinations that were validated —
    // symlinks followed in filesystem order, case preserved for new files.
    final plan = {
      for (final entry in planEntries)
        canonicalDestination(entry.key, foldCase: false): entry.value,
    };
    final conflicts = preflightConflicts(
      plan,
      force: command['force'] as bool,
    );
    if (conflicts.isNotEmpty) {
      stderr.writeln(
        'fnw create: refusing to overwrite existing files — nothing written:',
      );
      for (final c in conflicts) {
        stderr.writeln('  $c');
      }
      exit(1);
    }
    // Everything planned and clear: write it all now with full rollback —
    // identical contents are never touched, replaced files keep their exact
    // bytes and permissions, and a failure restores the tree as it was.
    final write = writePlanWithRollback(plan);
    if (!write.ok) {
      stderr.writeln(
        'fnw create: write failed (${write.error}) — rolled back, nothing changed.',
      );
      for (final rb in write.rollbackErrors) {
        stderr.writeln('  rollback warning: $rb');
      }
      exit(1);
    }
    stdout.writeln('fnw: wrote $path');
    if (command['generate'] as bool) {
      final outDir =
          command['out'] as String? ?? '${target.parent.path}/generated';
      stdout.writeln(
        'fnw: generated ${plan.length - 1} artifacts in $outDir '
        '(app-group=${command['app-group']} android-package=${command['android-package']}'
        '${command.wasParsed('app-group') && command.wasParsed('android-package') ? '' : '  — defaults in use: set --app-group and --android-package for your app'})',
      );
    }
    return;
  }

  if (command.rest.length != 1) {
    stderr.writeln('fnw: exactly one definition file is required');
    exit(2);
  }
  exit(
    _analyzeAndGenerate(
      path: command.rest.single,
      analyzeOnly: command.name == 'analyze',
      out: command['out'] as String?,
      appGroup: command['app-group'] as String,
      androidPackage: command['android-package'] as String,
      customIds:
          command.wasParsed('app-group') && command.wasParsed('android-package'),
      force: command['force'] as bool,
    ),
  );
}

/// The analyze/generate pipeline shared by `analyze`, `generate` and
/// `create`. Returns the process exit code.
int _analyzeAndGenerate({
  required String path,
  required bool analyzeOnly,
  required String? out,
  required String appGroup,
  required String androidPackage,
  required bool customIds,
  required bool force,
}) {
  final file = File(path);
  if (!file.existsSync()) {
    stderr.writeln('fnw: file not found: $path');
    return 2;
  }

  final result = extractWidgets(file.readAsStringSync(), path: path);
  for (final d in result.diagnostics) {
    stderr.writeln(d.format(path));
  }

  // The extractor reports template errors at their source position. Keep the IR
  // validator from reporting the same field again.
  final reportedRefs = {
    for (final d in result.diagnostics)
      if (d.code == 'FNW001')
        RegExp(r"unknown field '(\w+)'").firstMatch(d.message)?.group(1),
  };
  final semantic = [
    for (final w in result.widgets)
      ...validateIr(w.ir)
          .where(
            (d) =>
                d.code != 'FNW001' ||
                !reportedRefs.contains(
                  RegExp(r"unknown field '(\w+)'")
                      .firstMatch(d.message)
                      ?.group(1),
                ),
          )
          .map((d) => '${w.variableName}: ${d.format(path)}'),
  ];
  for (final line in semantic) {
    stderr.writeln(line);
  }

  if (result.hasErrors || semantic.isNotEmpty) return 1;
  if (result.widgets.isEmpty) {
    stderr.writeln('fnw: no CounterWidgetDefinition found in $path');
    return 1;
  }
  if (analyzeOnly) {
    stdout.writeln('fnw: ${result.widgets.length} definition(s) OK in $path');
    return 0;
  }

  final outDirPath = out ?? '${file.parent.path}/generated';
  // Widgets inside one generation must not collide with each other: two ids
  // sharing the output base name would overwrite each other's artifacts.
  final seenBases = <String, String>{};
  for (final w in result.widgets) {
    final base = irBaseName(w.ir.id);
    final previous = seenBases[base];
    if (previous != null && previous != w.ir.id) {
      stderr.writeln(
        'fnw: widgets "$previous" and "${w.ir.id}" share the output base name '
        '"$base" — rename one widget so generation does not overwrite artifacts.',
      );
      return 1;
    }
    seenBases[base] = w.ir.id;
  }
  // Plan every destination before writing: refuse the whole run when any
  // widget would overwrite artifacts of a different id sharing its base name.
  for (final w in result.widgets) {
    final collision = generationCollision(
      outDir: outDirPath,
      base: irBaseName(w.ir.id),
      widgetId: w.ir.id,
      force: force,
    );
    if (collision != null) {
      stderr.writeln(collision);
      return 1;
    }
  }
  final outDir = Directory(outDirPath);
  outDir.createSync(recursive: true);
  // Print the effective configuration so consumers can spot identifiers that refer
  // to a different host.
  stdout.writeln(
    'fnw: app-group=$appGroup android-package=$androidPackage'
    '${customIds ? '' : '  (defaults in use: set --app-group and --android-package for your app)'}',
  );
  for (final w in result.widgets) {
    final base = irBaseName(w.ir.id);
    File('${outDir.path}/$base.ir.json').writeAsStringSync(emitIrJson(w.ir));
    File(
      '${outDir.path}/${base}_controller.dart',
    ).writeAsStringSync(emitCounterController(w.ir));
    var count = 2;
    for (final source in [
      ...emitSwiftSources(w.ir, appGroup: appGroup),
      ...emitKotlinSources(w.ir, packageName: androidPackage),
    ]) {
      final target = File('${outDir.path}/native/${source.relativePath}');
      target.parent.createSync(recursive: true);
      target.writeAsStringSync(source.content);
      count++;
    }
    stdout.writeln(
      'fnw: generated $count files in ${outDir.path} ($base.ir.json, ${base}_controller.dart, native/)',
    );
  }
  return 0;
}
