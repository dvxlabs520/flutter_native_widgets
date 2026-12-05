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
}
