/// `fnw` — the flutter_native_widgets compiler CLI.
///
/// `dart run flutter_native_widgets:fnw analyze <definition.dart>`
/// `dart run flutter_native_widgets:fnw generate <definition.dart> [--out <dir>]`
///
/// `analyze` statically reads a declaration file and prints diagnostics for
/// unknown field references, bad parameters and range problems.
/// `generate` writes, per declared widget, `<base>.ir.json` (the contract for
/// the native generators), `<base>_controller.dart` (typed Dart API) and the
/// native WidgetKit/Glance sources under `native/`.
library;

import 'dart:io';

import 'package:args/args.dart';
import 'package:flutter_native_widgets/src/compiler/emit.dart';
import 'package:flutter_native_widgets/src/compiler/extract.dart';
import 'package:flutter_native_widgets/src/compiler/native_emit.dart';
import 'package:flutter_native_widgets/src/compiler/validate.dart';

void main(List<String> args) {
  final parser = ArgParser()
    ..addCommand('analyze')
    ..addCommand(
      'generate',
      ArgParser()
        ..addOption(
          'out',
          abbr: 'o',
          help: 'Output directory (default: [file dir]/generated).',
        )
        ..addOption(
          'app-group',
          help:
              'iOS App Group shared by the host app and the widget extension.',
          defaultsTo: 'group.flutter_native_widgets',
        )
        ..addOption(
          'android-package',
          help: 'applicationId package of the host app, used for the Kotlin sources.',
          defaultsTo: 'com.example.widgets',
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
  if (results['help'] as bool || command == null || command.rest.length != 1) {
    stdout.writeln('Usage: fnw analyze|generate [definition.dart] [--out dir]');
    exit(command == null || results['help'] as bool ? 0 : 2);
  }

  final path = command.rest.single;
  final file = File(path);
  if (!file.existsSync()) {
    stderr.writeln('fnw: file not found: $path');
    exit(2);
  }

  final result = extractWidgets(file.readAsStringSync(), path: path);
  for (final d in result.diagnostics) {
    stderr.writeln(d.format(path));
  }

  // el extractor ya reporta las refs de plantilla con posición exacta; el
  // validador del IR es respaldo — no duplicar el mismo campo desconocido.
  final reportedRefs = {
    for (final d in result.diagnostics)
      if (d.code == 'FNW001')
        RegExp(
          r"unknown field '(\w+)'",
        ).firstMatch(d.message)?.group(1),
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

  if (result.hasErrors || semantic.isNotEmpty) exit(1);
  if (result.widgets.isEmpty) {
    stderr.writeln('fnw: no CounterWidgetDefinition found in $path');
    exit(1);
  }
  if (command.name == 'analyze') {
    stdout.writeln('fnw: ${result.widgets.length} definition(s) OK in $path');
    return;
  }

  final outDir = Directory(
    command['out'] as String? ?? '${file.parent.path}/generated',
  );
  outDir.createSync(recursive: true);
  final appGroup = command['app-group'] as String;
  final androidPackage = command['android-package'] as String;
  // la configuración efectiva queda visible: con los valores por defecto el
  // wiring nativo no corresponde a la app del consumidor y el widget falla
  // en runtime silenciosamente.
  stdout.writeln(
    'fnw: app-group=$appGroup android-package=$androidPackage'
    '${command.wasParsed('app-group') && command.wasParsed('android-package') ? '' : '  (valores por defecto: ajusta --app-group y --android-package a tu app)'}',
  );
  for (final w in result.widgets) {
    final base = irBaseName(w.ir.id);
    File('${outDir.path}/$base.ir.json').writeAsStringSync(emitIrJson(w.ir));
    File('${outDir.path}/${base}_controller.dart')
        .writeAsStringSync(emitCounterController(w.ir));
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
}
