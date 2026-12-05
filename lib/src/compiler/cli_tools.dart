/// Implementation of the `fnw create` scaffold command and the `fnw doctor`
/// integration checker. Pure Dart + dart:io, no Flutter imports.
library;

import 'dart:io';

/// The widget definition template written by `fnw create`. Documented so the
/// file itself teaches the DSL; the consumer edits values in place.
String createTemplate({
  required String id,
  required String title,
}) =>
    '''
import 'package:flutter_home_widget_native/flutter_home_widget_native_definition.dart';

/// Home-screen widget declaration. `fnw analyze` reads this file statically
/// and `fnw generate` emits the native sources and typed controller from it.
/// Edit the values below; keep every argument a compile-time literal.
const widget = CounterWidgetDefinition(
  // Unique dotted identifier. iOS uses it as the UserDefaults key inside the
  // App Group; Android, inside the widget SharedPreferences.
  id: '$id',
  // Value shown before the first update lands in the native store.
  initialValue: 0,
  type: CounterValueType.integer,
  // Inclusive range enforced by the typed controller.
  min: 0,
  max: 99,
  // Human-readable caption under the value; also the widget display name.
  title: '$title',
  // Main text template. `{value}` interpolates the counter and `{status}`
  // the independent status text — e.g. '{value} · {status}'. Remove it to
  // render the bare value.
  displayTemplate: '{value}',
  // Independent status text, persisted next to the value. Updating only the
  // value keeps the stored status, and `updateStatus` keeps the value.
  initialStatus: 'ready',
);
''';

/// Result of one doctor check.
final class DoctorCheck {
  const DoctorCheck(this.ok, this.label, [this.fix]);
  final bool ok;
  final String label;
  final String? fix;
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
  final pubspec = File('$root/pubspec.yaml');
  final pubspecText = pubspec.existsSync() ? pubspec.readAsStringSync() : '';
  checks.add(
    DoctorCheck(
      pubspecText.contains('flutter_home_widget_native'),
      'pubspec.yaml depends on flutter_home_widget_native',
      "add the dependency: `dart pub add flutter_home_widget_native` "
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
      .map((b) => b.split('_').map((p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1)).join())
      .toList();

  // --- android ---
  if ((platform == 'all' || platform == 'android') &&
      Directory('$root/android').existsSync()) {
    final manifest = File('$root/android/app/src/main/AndroidManifest.xml');
    final manifestText = manifest.existsSync() ? manifest.readAsStringSync() : '';
    checks.add(
      DoctorCheck(
        manifestText.contains('dev.openbot.flutter_native_widgets.GLANCE_RECEIVER'),
        'AndroidManifest.xml declares the GLANCE_RECEIVER meta-data',
        'copy the <meta-data> block from $generatedDir/native/android/AndroidManifest.snippet.xml into <application>',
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
          File('$root/android/app/src/main/res/xml/${bases[i]}_widget_info.xml').existsSync(),
          'widget provider xml ${bases[i]}_widget_info.xml in res/xml',
          'copy $generatedDir/native/android/app/src/main/res/xml/${bases[i]}_widget_info.xml',
        ),
      );
    }
    final gradle = File('$root/android/app/build.gradle.kts');
    final gradleLegacy = File('$root/android/app/build.gradle');
    final gradleText = (gradle.existsSync() ? gradle.readAsStringSync() : '') +
        (gradleLegacy.existsSync() ? gradleLegacy.readAsStringSync() : '');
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

  // --- ios ---
  if ((platform == 'all' || platform == 'ios') &&
      Directory('$root/ios').existsSync()) {
    final pbx = File('$root/ios/Runner.xcodeproj/project.pbxproj');
    final pbxText = pbx.existsSync() ? pbx.readAsStringSync() : '';
    for (final name in pascal) {
      checks.add(
        DoctorCheck(
          pbxText.contains('${name}Widget'),
          'Xcode project wires the ${name}Widget extension target',
          'run `ruby <package>/tool/ios_wire_widget_extension.rb ios ${name}Widget <app-group>` as the generated ios/INTEGRATION.md describes',
        ),
      );
    }
    final appEntitlements = File('${genDir.path}/native/ios/App.entitlements');
    if (appEntitlements.existsSync()) {
      final match = RegExp(r'<string>(group\.[^<]+)</string>')
          .firstMatch(appEntitlements.readAsStringSync());
      final group = match?.group(1);
      if (group != null) {
        final hostEntitlements = [
          File('$root/ios/Runner/Runner.entitlements'),
          File('$root/ios/Runner.entitlements'),
        ].where((f) => f.existsSync()).map((f) => f.readAsStringSync()).join();
        checks.add(
          DoctorCheck(
            hostEntitlements.contains(group),
            'host entitlements include the App Group $group',
            'add the App Group capability with $group to the Runner target (see generated App.entitlements)',
          ),
        );
      }
    }
  }

  return checks;
}
