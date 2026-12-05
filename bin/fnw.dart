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
          'force',
          negatable: false,
          help: 'Overwrite an existing definition file.',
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
    final target = File(path);
    if (target.existsSync() && !(command['force'] as bool)) {
      stderr.writeln(
        'fnw create: $path already exists — not overwriting your edits. '
        'Pass --force to replace it.',
      );
      exit(1);
    }
    target.parent.createSync(recursive: true);
    target.writeAsStringSync(createTemplate(id: id, title: title));
    stdout.writeln('fnw: wrote $path');
    if (!(command['generate'] as bool)) return;
    exit(
      _analyzeAndGenerate(
        path: path,
        analyzeOnly: false,
        out: command['out'] as String?,
        appGroup: command['app-group'] as String,
        androidPackage: command['android-package'] as String,
        customIds:
            command.wasParsed('app-group') && command.wasParsed('android-package'),
      ),
    );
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

  final outDir = Directory(out ?? '${file.parent.path}/generated');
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
