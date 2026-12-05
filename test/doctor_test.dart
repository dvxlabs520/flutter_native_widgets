import 'dart:io';

import 'package:flutter_home_widget_native/src/compiler/cli_tools.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds a minimal wired host tree: pubspec, generated output, android and
/// ios integration artifacts. Mutations simulate broken integrations.
Directory buildHost({
  bool wired = true,
  bool iosTargetOnlyInComment = false,
  bool groupUnderWrongKey = false,
  bool missingInfoPlistKeys = false,
  bool dependencyCommented = false,
  bool includeIos = true,
  bool includeAndroid = true,
  bool wrongEntitlementsPath = false,
  bool embedInResources = false,
  bool swiftNotInSources = false,
  bool debugRunnerWrongEntitlements = false,
  bool macroEntitlements = false,
}) {
  final dir = Directory.systemTemp.createTempSync('fnw-doctor-');

  final depLine = dependencyCommented
      ? '  # flutter_home_widget_native:\n  #   path: ../x'
      : '  flutter_home_widget_native:\n    path: ../x';
  File('${dir.path}/pubspec.yaml').writeAsStringSync(
    'name: host\n'
    'environment:\n  sdk: ^3.14.0\n'
    'dependencies:\n  flutter:\n    sdk: flutter\n$depLine\n',
  );

  final gen = Directory('${dir.path}/lib/generated')..createSync(recursive: true);
  File('${gen.path}/steps.ir.json').writeAsStringSync('{"id":"com.acme.steps"}');
  File('${gen.path}/steps_controller.dart').writeAsStringSync('// gen');
  Directory('${gen.path}/native/ios').createSync(recursive: true);
  File('${gen.path}/native/ios/App.entitlements').writeAsStringSync(
    '<plist><dict><key>com.apple.security.application-groups</key>'
    '<array><string>group.com.acme.steps</string></array></dict></plist>',
  );

  if (includeAndroid) {
    File('${dir.path}/android/app/src/main/AndroidManifest.xml')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '<manifest><application>'
        '<receiver android:name=".widgets.StepsWidgetReceiver" android:exported="false"/>'
        '<meta-data android:name="dev.openbot.flutter_native_widgets.GLANCE_RECEIVER" android:value=".widgets.StepsWidgetReceiver"/>'
        '</application></manifest>',
      );
    File('${dir.path}/android/app/src/main/res/xml/steps_widget_info.xml')
      ..createSync(recursive: true)
      ..writeAsStringSync('<appwidget-provider/>');
    File('${dir.path}/android/app/build.gradle.kts')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        'plugins { id("org.jetbrains.kotlin.plugin.compose") }\n'
        'dependencies { implementation("androidx.glance:glance-appwidget:1.1.1") }',
      );
  }

  if (includeIos) {
    // Grafo de objetos realista: targets con buildConfigurationList ->
    // configuraciones Debug/Release con buildSettings, fase de embed en
    // PlugIns (13) y fase Sources con StepsWidget.swift.
    const appexRef = 'AAAA00000000000000000001';
    const buildFile = 'AAAA00000000000000000002';
    const embedPhase = 'AAAA00000000000000000003';
    const widgetTarget = 'AAAA00000000000000000004';
    const runnerTarget = 'AAAA00000000000000000005';
    const widgetConfList = 'AAAA00000000000000000006';
    const runnerConfList = 'AAAA00000000000000000007';
    const widgetConf = 'AAAA00000000000000000008';
    const runnerConf = 'AAAA00000000000000000009';
    const swiftFileRef = 'AAAA00000000000000000010';
    const swiftBuildFile = 'AAAA00000000000000000011';
    const sourcesPhase = 'AAAA00000000000000000012';
    const widgetConfRelease = 'AAAA00000000000000000013';
    const runnerConfRelease = 'AAAA00000000000000000014';
    final widgetEntRel = wrongEntitlementsPath
        ? 'StepsWidget/Missing.entitlements'
        : 'StepsWidget/StepsWidget.entitlements';
    final runnerEntDebug = macroEntitlements
        ? '\$(SRCROOT)/Runner/Runner.entitlements'
        : (debugRunnerWrongEntitlements
              ? 'Runner/Wrong.entitlements'
              : 'Runner/Runner.entitlements');
    final dstSpec = embedInResources ? '7' : '13';
    final embedFiles = wired
        ? '  files = (\n    $buildFile /* StepsWidget.appex in Embed App Extensions */,\n  );\n'
        : '  files = (\n  );\n';
    final sourcesFiles =
        swiftNotInSources ? '' : '    $swiftBuildFile /* StepsWidget.swift in Sources */,\n';
    final pbx = iosTargetOnlyInComment
        ? '// StepsWidget would be nice\n'
        : '''
$appexRef /* StepsWidget.appex */ = {
  isa = PBXFileReference;
  path = StepsWidget.appex;
};
$buildFile /* StepsWidget.appex in Embed App Extensions */ = {
  isa = PBXBuildFile;
  fileRef = $appexRef /* StepsWidget.appex */;
};
$embedPhase /* Embed App Extensions */ = {
  isa = PBXCopyFilesBuildPhase;
  dstSubfolderSpec = $dstSpec;
$embedFiles};
$swiftFileRef /* StepsWidget.swift */ = {
  isa = PBXFileReference;
  path = StepsWidget.swift;
};
$swiftBuildFile /* StepsWidget.swift in Sources */ = {
  isa = PBXBuildFile;
  fileRef = $swiftFileRef /* StepsWidget.swift */;
};
$sourcesPhase /* Sources */ = {
  isa = PBXSourcesBuildPhase;
  files = (
$sourcesFiles  );
};
$widgetTarget /* StepsWidget */ = {
  isa = PBXNativeTarget;
  name = StepsWidget;
  productName = StepsWidget;
  productType = "com.apple.product-type.app-extension";
  productReference = $appexRef /* StepsWidget.appex */;
  buildConfigurationList = $widgetConfList /* config */;
  buildPhases = (
    $sourcesPhase /* Sources */,
  );
};
$runnerTarget /* Runner */ = {
  isa = PBXNativeTarget;
  name = Runner;
  productName = Runner;
  productType = "com.apple.product-type.application";
  buildConfigurationList = $runnerConfList /* config */;
  buildPhases = (
    $embedPhase /* Embed App Extensions */,
  );
};
$widgetConfList /* config */ = {
  isa = XCConfigurationList;
  buildConfigurations = (
    $widgetConf /* Debug */,
    $widgetConfRelease /* Release */,
  );
};
$runnerConfList /* config */ = {
  isa = XCConfigurationList;
  buildConfigurations = (
    $runnerConf /* Debug */,
    $runnerConfRelease /* Release */,
  );
};
$widgetConf /* Debug */ = {
  isa = XCBuildConfiguration;
  name = Debug;
  buildSettings = {
    CODE_SIGN_ENTITLEMENTS = "$widgetEntRel";
    INFOPLIST_FILE = "StepsWidget/Info.plist";
  };
};
$runnerConf /* Debug */ = {
  isa = XCBuildConfiguration;
  name = Debug;
  buildSettings = {
    CODE_SIGN_ENTITLEMENTS = "$runnerEntDebug";
    INFOPLIST_FILE = "Runner/Info.plist";
  };
};
$widgetConfRelease /* Release */ = {
  isa = XCBuildConfiguration;
  name = Release;
  buildSettings = {
    CODE_SIGN_ENTITLEMENTS = "StepsWidget/StepsWidget.entitlements";
    INFOPLIST_FILE = "StepsWidget/Info.plist";
  };
};
$runnerConfRelease /* Release */ = {
  isa = XCBuildConfiguration;
  name = Release;
  buildSettings = {
    CODE_SIGN_ENTITLEMENTS = "Runner/Runner.entitlements";
    INFOPLIST_FILE = "Runner/Info.plist";
  };
};
''';
    File('${dir.path}/ios/Runner.xcodeproj/project.pbxproj')
      ..createSync(recursive: true)
      ..writeAsStringSync(pbx);

    File('${dir.path}/ios/StepsWidget/StepsWidget.swift')
      ..createSync(recursive: true)
      ..writeAsStringSync('// swift');

    final groupsXml = groupUnderWrongKey
        ? '<key>com.example.other</key><array><string>group.com.acme.steps</string></array>'
        : '<key>com.apple.security.application-groups</key>'
              '<array><string>group.com.acme.steps</string></array>';
    for (final path in [
      '${dir.path}/ios/Runner/Runner.entitlements',
      '${dir.path}/ios/StepsWidget/StepsWidget.entitlements',
    ]) {
      File(path)
        ..createSync(recursive: true)
        ..writeAsStringSync('<plist><dict>$groupsXml</dict></plist>');
    }

    final infoKeys = missingInfoPlistKeys
        ? ''
        : '<key>FlutterNativeWidgetsAppGroup</key><string>group.com.acme.steps</string>'
              '<key>FlutterNativeWidgetsWidgetKind</key><string>StepsWidget</string>';
    File('${dir.path}/ios/Runner/Info.plist')
      ..createSync(recursive: true)
      ..writeAsStringSync('<plist><dict>$infoKeys</dict></plist>');
  }
  return dir;
}

List<DoctorCheck> run(
  Directory dir, {
  String platform = 'all',
  bool wired = true,
  bool iosTargetOnlyInComment = false,
  bool groupUnderWrongKey = false,
  bool missingInfoPlistKeys = false,
  bool dependencyCommented = false,
  bool includeIos = true,
  bool includeAndroid = true,
  bool wrongEntitlementsPath = false,
  bool embedInResources = false,
  bool swiftNotInSources = false,
  bool debugRunnerWrongEntitlements = false,
  bool macroEntitlements = false,
}) {
  final host = buildHost(
    wired: wired,
    iosTargetOnlyInComment: iosTargetOnlyInComment,
    groupUnderWrongKey: groupUnderWrongKey,
    missingInfoPlistKeys: missingInfoPlistKeys,
    dependencyCommented: dependencyCommented,
    includeIos: includeIos,
    includeAndroid: includeAndroid,
    wrongEntitlementsPath: wrongEntitlementsPath,
    embedInResources: embedInResources,
    swiftNotInSources: swiftNotInSources,
    debugRunnerWrongEntitlements: debugRunnerWrongEntitlements,
    macroEntitlements: macroEntitlements,
  );
  addTearDown(() => host.deleteSync(recursive: true));
  return doctorChecks(
    root: host.path,
    generatedDir: 'lib/generated',
    platform: platform,
  );
}

void main() {
  test('fully wired host passes every check', () {
    final checks = run(Directory.systemTemp);
    expect(checks.where((c) => !c.ok), isEmpty, reason: [
      for (final c in checks.where((c) => !c.ok)) c.label,
    ].join('\n'));
  });

  test('widget named only in a pbxproj comment fails the target check', () {
    final checks = run(Directory.systemTemp, iosTargetOnlyInComment: true);
    final target = checks.singleWhere((c) => c.label.contains('extension target'));
    expect(target.ok, isFalse);
  });

  test('similar group under a foreign key fails both entitlement checks', () {
    final checks = run(Directory.systemTemp, groupUnderWrongKey: true);
    final ents = checks.where((c) => c.label.contains('grant the App Group'));
    expect(ents, hasLength(4));
    expect(ents.every((c) => !c.ok), isTrue);
  });

  test('missing Info.plist keys fail with actionable fixes', () {
    final checks = run(Directory.systemTemp, missingInfoPlistKeys: true);
    final plist = checks.where((c) => c.label.contains('Info.plist'));
    expect(plist, hasLength(2));
    expect(plist.every((c) => !c.ok && c.fix != null), isTrue);
  });

  test('commented-out dependency fails the pubspec check', () {
    final checks = run(Directory.systemTemp, dependencyCommented: true);
    expect(checks.first.ok, isFalse);
  });

  test('--platform ios without an ios directory fails, never silent zero', () {
    final checks = run(
      Directory.systemTemp,
      platform: 'ios',
      includeIos: false,
    );
    final ios = checks.singleWhere((c) => c.label == 'ios/ host directory exists');
    expect(ios.ok, isFalse);
  });

  test('unembedded extension fails the target check', () {
    final checks = run(Directory.systemTemp, wired: false);
    final target = checks.singleWhere((c) => c.label.contains('extension target'));
    expect(target.ok, isFalse);
  });

  test('CODE_SIGN_ENTITLEMENTS pointing elsewhere fails despite files on disk', () {
    final checks = run(Directory.systemTemp, wrongEntitlementsPath: true);
    final debug = checks.singleWhere(
      (c) => c.label.contains('StepsWidget (Debug)') && c.label.contains('grant the App Group'),
    );
    expect(debug.ok, isFalse);
    expect(debug.fix, contains('Debug'));
  });

  group('generationCollision', () {
    test('different id sharing the base name is refused without force', () {
      final dir = Directory.systemTemp.createTempSync('fnw-coll-');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/steps.ir.json').writeAsStringSync('{"id":"com.example.steps"}');
      final collision = generationCollision(
        outDir: dir.path,
        base: 'steps',
        widgetId: 'another.steps',
        force: false,
      );
      expect(collision, isNotNull);
      expect(collision, contains('com.example.steps'));
      expect(collision, contains('another.steps'));
    });

    test('same id regenerates freely and force overrides the protection', () {
      final dir = Directory.systemTemp.createTempSync('fnw-coll-');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/steps.ir.json').writeAsStringSync('{"id":"com.example.steps"}');
      expect(
        generationCollision(
          outDir: dir.path, base: 'steps', widgetId: 'com.example.steps', force: false),
        isNull,
      );
      expect(
        generationCollision(
          outDir: dir.path, base: 'steps', widgetId: 'another.steps', force: true),
        isNull,
      );
    });

    test('corrupt or foreign ir.json is protected too', () {
      final dir = Directory.systemTemp.createTempSync('fnw-coll-');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/steps.ir.json').writeAsStringSync('not json');
      expect(
        generationCollision(
          outDir: dir.path, base: 'steps', widgetId: 'com.example.steps', force: false),
        isNotNull,
      );
    });
  });

  test('SOL: appex embedded into Resources instead of PlugIns fails', () {
    final checks = run(Directory.systemTemp, embedInResources: true);
    final target = checks.singleWhere((c) => c.label.contains('extension target'));
    expect(target.ok, isFalse);
  });

  test('SOL: swift file on disk but outside compile sources fails', () {
    final checks = run(Directory.systemTemp, swiftNotInSources: true);
    final src = checks.singleWhere((c) => c.label.contains('belong to the target'));
    expect(src.ok, isFalse);
    expect(src.fix, contains('compile sources'));
  });

  test('SOL: Debug-only wrong Runner entitlements fails with config in fix', () {
    final checks = run(Directory.systemTemp, debugRunnerWrongEntitlements: true);
    final debug = checks.singleWhere(
      (c) => c.label.contains('Runner (Debug)') && c.label.contains('grant the App Group'),
    );
    expect(debug.ok, isFalse);
    expect(debug.fix, contains('Debug'));
    final release = checks.singleWhere(
      (c) => c.label.contains('Runner (Release)') && c.label.contains('grant the App Group'),
    );
    expect(release.ok, isTrue);
  });

  test('SOL: SRCROOT macro entitlements resolve and pass', () {
    final checks = run(Directory.systemTemp, macroEntitlements: true);
    final debug = checks.singleWhere(
      (c) => c.label.contains('Runner (Debug)') && c.label.contains('grant the App Group'),
    );
    expect(debug.ok, isTrue);
  });
}
