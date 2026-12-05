import 'dart:io';

import 'package:flutter_home_widget_native/src/compiler/cli_tools.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('fnw_create_files');
    addTearDown(() => tmp.deleteSync(recursive: true));
  });

  group('canonicalDestination', () {
    test('collapses ./ and .. segments to the same identity', () {
      final base = '${tmp.path}/a/b.txt';
      final dotted = '${tmp.path}/./a/b.txt';
      final dotdot = '${tmp.path}/x/../a/b.txt';
      expect(canonicalDestination(dotted), canonicalDestination(base));
      expect(canonicalDestination(dotdot), canonicalDestination(base));
    });

    test('folds case on case-insensitive volumes like Mac APFS', () {
      Directory('${tmp.path}/sub').createSync();
      final lower = canonicalDestination('${tmp.path}/sub/File.txt');
      final upper = canonicalDestination('${tmp.path}/SUB/FILE.TXT');
      final marker = File('${tmp.path}/.fnw_case_probe')..writeAsStringSync('consumer');
      final ignoresCase = File('${tmp.path}/.FNW_CASE_PROBE').existsSync();
      expect(volumeIgnoresCase(tmp.path), ignoresCase);
      expect(marker.readAsStringSync(), 'consumer');
      if (ignoresCase) {
        expect(upper, lower);
      } else {
        expect(upper, isNot(lower));
      }
    });
  });

  group('writePlanWithRollback', () {
    test('identical existing content is never touched', () {
      final file = File('${tmp.path}/f.txt')..writeAsStringSync('same');
      final stamp = file.lastModifiedSync();
      final result = writePlanWithRollback({file.path: 'same'});
      expect(result.ok, isTrue);
      expect(file.lastModifiedSync(), stamp);
    });


    test('preserves a protected file on both identical and conflicting writes', () {
      final file = File('${tmp.path}/protected.txt')..writeAsStringSync('original');
      expect(Process.runSync('chmod', ['444', file.path]).exitCode, 0);
      final mode = file.statSync().mode;
      expect(writePlanWithRollback({file.path: 'original'}).ok, isTrue);
      expect(writePlanWithRollback({file.path: 'different'}).ok, isFalse);
      expect(file.readAsStringSync(), 'original');
      expect(file.statSync().mode, mode);
    }, skip: Platform.isWindows);

    test('failed write rolls back created files, replacements and empty dirs', () {
      final target = File('${tmp.path}/new/deep/out.txt');
      final replacedFile = File('${tmp.path}/keep.txt')..writeAsStringSync('original');
      // plan with a blocked tail: a file where a directory must be created
      final blocker = File('${tmp.path}/blocker')..writeAsStringSync('x');
      final result = writePlanWithRollback({
        target.path: 'fresh',
        replacedFile.path: 'changed',
        '${blocker.path}/impossible.txt': 'never',
      });
      expect(result.ok, isFalse);
      expect(target.existsSync(), isFalse, reason: 'created file removed');
      expect(replacedFile.readAsStringSync(), 'original',
          reason: 'replaced file restored byte-exactly');
      expect(Directory('${tmp.path}/new').existsSync(), isFalse,
          reason: 'empty created directories cleaned up');
    });

    test('rollback errors are collected, never thrown', () {
      final blocker = File('${tmp.path}/blocker')..writeAsStringSync('x');
      final result = writePlanWithRollback({
        '${blocker.path}/impossible.txt': 'never',
      });
      expect(result.ok, isFalse);
      expect(result.error, isNotNull);
    });
  });

  group('canonicalDestination symlink ordering', () {
    test('.. after a symlink resolves inside the link target parent', () {
      // fixtures/parent/link -> fixtures/out/inside; link/../x must resolve to
      // fixtures/out/x (FS order), never fixtures/parent/x (lexical).
      Directory('${tmp.path}/fixtures/parent').createSync(recursive: true);
      Directory('${tmp.path}/fixtures/out/inside').createSync(recursive: true);
      Link('${tmp.path}/fixtures/parent/link')
          .createSync('../out/inside');
      final aliased = canonicalDestination(
        '${tmp.path}/fixtures/parent/link/../alias.ir.json',
      );
      final real = canonicalDestination('${tmp.path}/fixtures/out/alias.ir.json');
      expect(aliased, real);
      expect(
        aliased,
        isNot(canonicalDestination('${tmp.path}/fixtures/parent/alias.ir.json')),
      );
    });

    test('legitimate paths through symlinks still resolve', () {
      Directory('${tmp.path}/real/deep').createSync(recursive: true);
      Link('${tmp.path}/shortcut').createSync('real/deep');
      expect(
        canonicalDestination('${tmp.path}/shortcut/file.txt'),
        canonicalDestination('${tmp.path}/real/deep/file.txt'),
      );
    });

    test('.. in plain directories keeps working', () {
      Directory('${tmp.path}/a/b').createSync(recursive: true);
      expect(
        canonicalDestination('${tmp.path}/a/b/../c.txt'),
        canonicalDestination('${tmp.path}/a/c.txt'),
      );
    });
  });

  group('CLI regression: symlink alias rejection', () {
    test('create rejects link/../ alias leaving tree untouched, positive control writes', () {
      // Real CLI end-to-end: the exact SOL reproduction.
      final repo = Directory.current.path;
      final fixtures = Directory('${tmp.path}/fixtures')..createSync();
      Directory('${fixtures.path}/parent').createSync();
      Directory('${fixtures.path}/out/inside').createSync(recursive: true);
      Link('${fixtures.path}/parent/link').createSync('../out/inside');
      final treeBefore = _treeSnapshot(fixtures);

      final reject = Process.runSync(
        'dart',
        [
          '$repo/bin/fnw.dart',
          'create',
          'alias',
          '--path',
          'fixtures/parent/link/../alias.ir.json',
          '--out',
          'fixtures/out',
        ],
        workingDirectory: tmp.path,
      );
      expect(reject.exitCode, isNot(0));
      expect(
        '${reject.stderr}',
        contains('are the same file'),
        reason: 'link/../ alias must be detected as the IR destination',
      );
      expect(
        _treeSnapshot(fixtures),
        treeBefore,
        reason: 'rejection leaves tree and bytes identical',
      );

      // Case-fold alias with the parent still absent (SOL regression): the
      // volume probe must ascend to the nearest existing ancestor, never to
      // the root volume.
      Directory('${fixtures.path}2').createSync();
      final treeBeforeCase = _treeSnapshot(Directory('${fixtures.path}2'));
      final caseAlias = Process.runSync(
        'dart',
        [
          '$repo/bin/fnw.dart',
          'create',
          'alias',
          '--path',
          'fixtures2/fresh/ALIAS.ir.json',
          '--out',
          'fixtures2/fresh',
        ],
        workingDirectory: tmp.path,
      );
      if (volumeIgnoresCase(tmp.path)) {
        expect(caseAlias.exitCode, isNot(0));
        expect(
          '${caseAlias.stderr}',
          contains('are the same file'),
          reason: 'uppercase alias with absent parent must be detected',
        );
        expect(
          _treeSnapshot(Directory('${fixtures.path}2')),
          treeBeforeCase,
          reason: 'rejection leaves tree and bytes identical',
        );
      }

      // Positive control: an honest create writes definition and artifacts.
      final ok = Process.runSync(
        'dart',
        [
          '$repo/bin/fnw.dart',
          'create',
          'demo',
          '--path',
          'fixtures/demo_widget_definition.dart',
          '--out',
          'fixtures/gen',
        ],
        workingDirectory: tmp.path,
      );
      expect(ok.exitCode, 0, reason: '${ok.stderr}');
      expect(File('${fixtures.path}/demo_widget_definition.dart').existsSync(), isTrue);
      expect(File('${fixtures.path}/gen/demo.ir.json').existsSync(), isTrue);
    });
  });
}

/// Paths and bytes of everything under [dir], for before/after comparison.
Map<String, String> _treeSnapshot(Directory dir) {
  final snapshot = <String, String>{};
  for (final entity in dir.listSync(recursive: true, followLinks: false)) {
    final rel = entity.path.substring(dir.path.length);
    if (entity is File) {
      snapshot[rel] = entity.readAsBytesSync().join(',');
    } else {
      snapshot[rel] = entity is Link ? 'link' : 'dir';
    }
  }
  return snapshot;
}
