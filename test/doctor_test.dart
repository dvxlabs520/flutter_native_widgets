import 'dart:io';

import 'package:flutter_home_widget_native/src/compiler/cli_tools.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds a minimal wired host tree: pubspec, generated output, android and
/// ios integration artifacts. The iOS project graph is realistic: groups
/// with real paths, a file hierarchy the disk resolution can walk, per-
/// configuration build settings and the embed phase in the application
/// target. Mutations simulate broken integrations.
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
  bool embedOnlyInOtherApp = false,
  bool brokenSourceRefPath = false,
  bool entitlementsAbsentInDebug = false,
  bool xcconfigEntitlements = false,
  bool xcconfigUnexpanded = false,
  bool wiredGroupMismatch = false,
  String? debugInfoPlistGroup,
  bool customCompiledSwift = false,
  String? customSwiftGroup,
  bool infoPlistAbsentInDebug = false,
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
    '<?xml version="1.0"?>\n<plist version="1.0"><dict>'
    '<key>com.apple.security.application-groups</key>'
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
    // Realistic object graph: groups with real paths (root -> StepsWidget ->
    // swift), targets with buildConfigurationList -> Debug/Release configs,
    // the embed copy-files phase in the Runner application target and the
    // swift file in the widget target Sources phase.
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
    const rootGroup = 'AAAA00000000000000000015';
    const widgetGroup = 'AAAA00000000000000000016';
    const runnerGroup = 'AAAA00000000000000000017';
    const otherAppTarget = 'AAAA00000000000000000018';
    const otherAppConfList = 'AAAA00000000000000000019';
    const xcconfigRef = 'AAAA00000000000000000020';
    final widgetEntRel = wrongEntitlementsPath
        ? 'StepsWidget/Missing.entitlements'
        : 'StepsWidget/StepsWidget.entitlements';
    final runnerEntDebug = macroEntitlements
        ? '\$(SRCROOT)/Runner/Runner.entitlements'
        : (debugRunnerWrongEntitlements
              ? 'Runner/Wrong.entitlements'
              : 'Runner/Runner.entitlements');
    final dstSpec = embedInResources ? '7' : '13';
    // The embed phase sits in Runner normally; the mutation moves it to a
    // second application target.
    final runnerPhases = embedOnlyInOtherApp
        ? '  buildPhases = (\n  );\n'
        : '  buildPhases = (\n    $embedPhase /* Embed App Extensions */,\n  );\n';
    final otherAppObject = embedOnlyInOtherApp
        ? '''
$otherAppTarget /* OtherApp */ = {
  isa = PBXNativeTarget;
  name = OtherApp;
  productName = OtherApp;
  productType = "com.apple.product-type.application";
  buildConfigurationList = $otherAppConfList /* config */;
  buildPhases = (
    $embedPhase /* Embed App Extensions */,
  );
};
$otherAppConfList /* config */ = {
  isa = XCConfigurationList;
  buildConfigurations = (
  );
};
'''
        : '';
    final embedFiles = wired
        ? '  files = (\n    $buildFile /* StepsWidget.appex in Embed App Extensions */,\n  );\n'
        : '  files = (\n  );\n';
    final sourcesFiles =
        swiftNotInSources ? '' : '    $swiftBuildFile /* StepsWidget.swift in Sources */,\n';
    final swiftRefPath = brokenSourceRefPath
        ? 'missing/StepsWidget.swift'
        : customCompiledSwift
            ? 'custom/StepsWidget.swift'
            : 'StepsWidget.swift';
    final runnerEntLineDebug = entitlementsAbsentInDebug
        ? ''
        : '    CODE_SIGN_ENTITLEMENTS = "$runnerEntDebug";\n';
    final runnerPlistLineDebug = infoPlistAbsentInDebug
        ? ''
        : debugInfoPlistGroup != null
            ? '    INFOPLIST_FILE = "Runner/DebugInfo.plist";\n'
            : '    INFOPLIST_FILE = "Runner/Info.plist";\n';
    final xcconfigBaseRef = xcconfigEntitlements || xcconfigUnexpanded
        ? '  baseConfigurationReference = $xcconfigRef /* base.xcconfig */;\n'
        : '';
    final widgetEntLine = xcconfigEntitlements || xcconfigUnexpanded
        ? ''
        : '    CODE_SIGN_ENTITLEMENTS = "$widgetEntRel";\n';
    final xcconfigObject = xcconfigEntitlements || xcconfigUnexpanded
        ? '''
$xcconfigRef /* base.xcconfig */ = {
  isa = PBXFileReference;
  path = base.xcconfig;
  sourceTree = "<group>";
};
'''
        : '';
    final pbx = iosTargetOnlyInComment
        ? '// StepsWidget would be nice\n'
        : '''
$rootGroup /* root */ = {
  isa = PBXGroup;
  children = (
    $runnerGroup /* Runner */,
    $widgetGroup /* StepsWidget */,
    $xcconfigRef /* base.xcconfig */,
  );
  sourceTree = "<group>";
};
$runnerGroup /* Runner */ = {
  isa = PBXGroup;
  children = (
  );
  path = Runner;
  sourceTree = "<group>";
};
$widgetGroup /* StepsWidget */ = {
  isa = PBXGroup;
  children = (
    $swiftFileRef /* StepsWidget.swift */,
  );
  path = StepsWidget;
  sourceTree = "<group>";
};
$appexRef /* StepsWidget.appex */ = {
  isa = PBXFileReference;
  path = StepsWidget.appex;
  sourceTree = BUILT_PRODUCTS_DIR;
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
  path = $swiftRefPath;
  sourceTree = "<group>";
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
$xcconfigObject$widgetTarget /* StepsWidget */ = {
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
$runnerPhases};
$otherAppObject$widgetConfList /* config */ = {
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
$xcconfigBaseRef  buildSettings = {
$widgetEntLine    INFOPLIST_FILE = "StepsWidget/Info.plist";
  };
};
$runnerConf /* Debug */ = {
  isa = XCBuildConfiguration;
  name = Debug;
  buildSettings = {
$runnerEntLineDebug$runnerPlistLineDebug  };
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

    final wiredGroup =
        wiredGroupMismatch ? 'group.com.acme.other' : 'group.com.acme.steps';
    File('${dir.path}/ios/StepsWidget/StepsWidget.swift')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        'private let appGroup = "$wiredGroup"\n// widget swift',
      );

    if (xcconfigEntitlements || xcconfigUnexpanded) {
      final value = xcconfigUnexpanded
          ? '\$(SOME_CUSTOM_VAR)/StepsWidget.entitlements'
          : 'StepsWidget/StepsWidget.entitlements';
      File('${dir.path}/ios/base.xcconfig').writeAsStringSync(
        '// base config\nCODE_SIGN_ENTITLEMENTS = $value\n',
      );
    }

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
        ..writeAsStringSync(
          '<?xml version="1.0"?>\n<plist version="1.0"><dict>$groupsXml</dict></plist>',
        );
    }

    if (debugInfoPlistGroup != null) {
      File('${dir.path}/ios/Runner/DebugInfo.plist')
        ..createSync(recursive: true)
        ..writeAsStringSync(
          '<?xml version="1.0"?>\n<plist version="1.0"><dict>'
          '<key>FlutterNativeWidgetsAppGroup</key><string>$debugInfoPlistGroup</string>'
          '<key>FlutterNativeWidgetsWidgetKind</key><string>StepsWidget</string>'
          '</dict></plist>',
        );
    }
    if (customCompiledSwift) {
      File('${dir.path}/ios/StepsWidget/custom/StepsWidget.swift')
        ..createSync(recursive: true)
        ..writeAsStringSync(
          'private let appGroup = "${customSwiftGroup ?? 'group.com.acme.steps'}"\n// custom copy',
        );
    }

    final infoKeys = missingInfoPlistKeys
        ? ''
        : '<key>FlutterNativeWidgetsAppGroup</key><string>group.com.acme.steps</string>'
              '<key>FlutterNativeWidgetsWidgetKind</key><string>StepsWidget</string>';
    File('${dir.path}/ios/Runner/Info.plist')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '<?xml version="1.0"?>\n<plist version="1.0"><dict>$infoKeys</dict></plist>',
      );
  }
  return dir;
}

/// Builds a host whose widget target compiles through a synchronized root
/// group (Xcode 16 style) instead of explicit Sources membership.
Directory buildSynchronizedHost({required bool excludeSwift}) {
  final dir = buildHost();
  final pbxFile = File('${dir.path}/ios/Runner.xcodeproj/project.pbxproj');
  final classic = pbxFile.readAsStringSync();
  const syncGroup = 'BBBB00000000000000000001';
  const exceptionSet = 'BBBB00000000000000000002';
  const widgetTarget = 'AAAA00000000000000000004';
  const swiftBuildFile = 'AAAA00000000000000000011';
  // Drop the explicit sources membership, attach the synchronized group.
  var mutated = classic.replaceAll(
    '    $swiftBuildFile /* StepsWidget.swift in Sources */,\n',
    '',
  );
  final exceptionObject = excludeSwift
      ? '''
$exceptionSet /* Exceptions for "StepsWidget" folder in "StepsWidget" target */ = {
  isa = PBXFileSystemSynchronizedBuildFileExceptionSet;
  membershipExceptions = (
    StepsWidget.swift,
  );
  target = $widgetTarget /* StepsWidget */;
};
'''
      : '';
  final exceptionsList = excludeSwift
      ? '  exceptions = (\n    $exceptionSet /* exception */,\n  );\n'
      : '';
  mutated = '''
$syncGroup /* StepsWidget */ = {
  isa = PBXFileSystemSynchronizedRootGroup;
  path = StepsWidget;
  sourceTree = "<group>";
$exceptionsList};
$exceptionObject$mutated'''.replaceAll(
    '  buildPhases = (\n    AAAA00000000000000000012 /* Sources */,\n  );\n',
    '  buildPhases = (\n    AAAA00000000000000000012 /* Sources */,\n  );\n'
    '  fileSystemSynchronizedGroups = (\n    $syncGroup /* StepsWidget */,\n  );\n',
  );
  pbxFile.writeAsStringSync(mutated);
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
  bool embedOnlyInOtherApp = false,
  bool brokenSourceRefPath = false,
  bool entitlementsAbsentInDebug = false,
  bool xcconfigEntitlements = false,
  bool xcconfigUnexpanded = false,
  bool wiredGroupMismatch = false,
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
    embedOnlyInOtherApp: embedOnlyInOtherApp,
    brokenSourceRefPath: brokenSourceRefPath,
    entitlementsAbsentInDebug: entitlementsAbsentInDebug,
    xcconfigEntitlements: xcconfigEntitlements,
    xcconfigUnexpanded: xcconfigUnexpanded,
    wiredGroupMismatch: wiredGroupMismatch,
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

  // --- second SOL review: mutations that passed falsely ---

  test('SOL2: embed phase only in a second app target fails', () {
    final checks = run(Directory.systemTemp, embedOnlyInOtherApp: true);
    final target = checks.singleWhere((c) => c.label.contains('extension target'));
    expect(target.ok, isFalse, reason: 'embedded into OtherApp must not count');
  });

  test('SOL2: source ref repointed to missing/ fails although file exists', () {
    final checks = run(Directory.systemTemp, brokenSourceRefPath: true);
    final src = checks.singleWhere((c) => c.label.contains('belong to the target'));
    expect(src.ok, isFalse, reason: 'the reference resolves to no real file');
  });

  test('SOL2: entitlements absent in one config fails naming that config', () {
    final checks = run(Directory.systemTemp, entitlementsAbsentInDebug: true);
    final missing = checks.singleWhere(
      (c) => c.label.contains('Runner (Debug)') && c.label.contains('has CODE_SIGN_ENTITLEMENTS'),
    );
    expect(missing.ok, isFalse);
    expect(missing.fix, contains('Debug'));
    // Release still passes — the failure is precise.
    final release = checks.singleWhere(
      (c) => c.label.contains('Runner (Release)') && c.label.contains('grant the App Group'),
    );
    expect(release.ok, isTrue);
  });

  test('SOL2: xcconfig-indirected entitlements resolve and pass', () {
    final checks = run(Directory.systemTemp, xcconfigEntitlements: true);
    final debug = checks.singleWhere(
      (c) => c.label.contains('StepsWidget (Debug)') && c.label.contains('grant the App Group'),
    );
    expect(debug.ok, isTrue);
  });

  test('SOL2: xcconfig with unexpanded variables is indeterminate, never a pass', () {
    final checks = run(Directory.systemTemp, xcconfigUnexpanded: true);
    final det = checks.singleWhere(
      (c) => c.label.contains('StepsWidget (Debug)') && c.label.contains('determinable'),
    );
    expect(det.ok, isFalse);
    expect(det.fix, contains('unexpanded'));
  });

  test('SOL2: synchronized group compiles the swift and passes', () {
    final host = buildSynchronizedHost(excludeSwift: false);
    addTearDown(() => host.deleteSync(recursive: true));
    final checks = doctorChecks(
      root: host.path, generatedDir: 'lib/generated', platform: 'ios');
    final src = checks.singleWhere((c) => c.label.contains('belong to the target'));
    expect(src.ok, isTrue);
  });

  test('SOL2: swift excluded from the synchronized group fails', () {
    final host = buildSynchronizedHost(excludeSwift: true);
    addTearDown(() => host.deleteSync(recursive: true));
    final checks = doctorChecks(
      root: host.path, generatedDir: 'lib/generated', platform: 'ios');
    final src = checks.singleWhere((c) => c.label.contains('belong to the target'));
    expect(src.ok, isFalse, reason: 'membership exception linked to the target excludes it');
  });

  test('SOL2: wired appGroup disagreeing with Info.plist fails', () {
    final checks = run(Directory.systemTemp, wiredGroupMismatch: true);
    final grp = checks.singleWhere(
        (c) => c.label.contains('appGroup matches the effective Info.plist'));
    expect(grp.ok, isFalse);
    expect(grp.fix, contains('group.com.acme.other'));
  });

  // --- third SOL review: effective paths per configuration ---

  test('SOL3: Debug Info.plist override with a different group fails', () {
    final host = buildHost(debugInfoPlistGroup: 'group.com.acme.other');
    addTearDown(() => host.deleteSync(recursive: true));
    final checks = doctorChecks(
      root: host.path, generatedDir: 'lib/generated', platform: 'ios');
    final inconsistent = checks.singleWhere(
        (c) => c.label.contains('consistent FlutterNativeWidgetsAppGroup'));
    expect(inconsistent.ok, isFalse);
    expect(inconsistent.fix, contains('Debug'));
    expect(inconsistent.fix, contains('Runner/DebugInfo.plist'));
    final debug = checks.singleWhere((c) =>
        c.label.contains('Runner (Debug) Info.plist (Runner/DebugInfo.plist)'));
    expect(debug.ok, isTrue, reason: 'the override file itself is well-formed');
  });

  test('SOL3: Debug Info.plist override with the SAME group passes', () {
    final host = buildHost(debugInfoPlistGroup: 'group.com.acme.steps');
    addTearDown(() => host.deleteSync(recursive: true));
    final checks = doctorChecks(
      root: host.path, generatedDir: 'lib/generated', platform: 'ios');
    expect(checks.where((c) => !c.ok), isEmpty, reason: [
      for (final c in checks.where((c) => !c.ok)) c.label,
    ].join('\n'));
  });

  test('SOL3: compiled custom swift path with matching group passes', () {
    final host = buildHost(customCompiledSwift: true);
    addTearDown(() => host.deleteSync(recursive: true));
    final checks = doctorChecks(
      root: host.path, generatedDir: 'lib/generated', platform: 'ios');
    expect(checks.where((c) => !c.ok), isEmpty, reason: [
      for (final c in checks.where((c) => !c.ok)) c.label,
    ].join('\n'));
    final consistency = checks.singleWhere((c) =>
        c.label.contains('appGroup matches the effective Info.plist'));
    expect(consistency.label,
        contains('StepsWidget/custom/StepsWidget.swift'));
  });

  test('SOL3: compiled custom swift with a different group with the compiled copy fails', () {
    final host = buildHost(
        customCompiledSwift: true, customSwiftGroup: 'group.com.acme.other');
    addTearDown(() => host.deleteSync(recursive: true));
    final checks = doctorChecks(
      root: host.path, generatedDir: 'lib/generated', platform: 'ios');
    final grp = checks.singleWhere(
        (c) => c.label.contains('appGroup matches the effective Info.plist'));
    expect(grp.ok, isFalse);
    expect(grp.fix, contains('group.com.acme.other'),
        reason: 'the COMPILED copy is the one diagnosed, not the original');
  });

  test('SOL3: INFOPLIST_FILE missing in one config fails naming it', () {
    final host = buildHost(infoPlistAbsentInDebug: true);
    addTearDown(() => host.deleteSync(recursive: true));
    final checks = doctorChecks(
      root: host.path, generatedDir: 'lib/generated', platform: 'ios');
    final missing = checks.singleWhere(
        (c) => c.label.contains('Runner (Debug) has INFOPLIST_FILE'));
    expect(missing.ok, isFalse);
    expect(missing.fix, contains('Debug'));
  });

  test('plist parser: nested dict keys do not leak into the top level', () {
    const nested = '<?xml version="1.0"?><plist version="1.0"><dict>'
        '<key>outer</key><dict>'
        '<key>com.apple.security.application-groups</key>'
        '<array><string>group.evil</string></array>'
        '</dict>'
        '</dict></plist>';
    expect(plistGrantsAppGroup(nested, 'group.evil'), isFalse);
    expect(plistStringValue(nested, 'com.apple.security.application-groups'), isNull);
  });
}
