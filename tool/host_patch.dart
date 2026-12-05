// Patches the temporary Flutter host using dart:io.
//
// Run dart tool/host_patch.dart <command> <host> with one of these commands:
// android       Merge Android manifest and Gradle snippets.
// nsc-manifest  Register the network security configuration.
// internet      Add the INTERNET permission for release builds.
import 'dart:io';

void main(List<String> args) {
  if (args.length < 2) {
    stderr.writeln('usage: host_patch.dart <android|nsc-manifest|internet> <host>');
    exitCode = 2;
    return;
  }
  switch (args[0]) {
    case 'android':
      patchAndroid(args[1]);
    case 'nsc-manifest':
      patchNscManifest(args[1]);
    case 'internet':
      patchInternet(args[1]);
    default:
      stderr.writeln('unknown subcommand: ${args[0]}');
      exitCode = 2;
  }
}

String _stripComments(String xml) =>
    xml.replaceAll(RegExp('<!--.*?-->', dotAll: true), '').trim();

void patchAndroid(String host) {
  final manifest = File('$host/android/app/src/main/AndroidManifest.xml');
  final snippet = File('$host/lib/generated/native/android/AndroidManifest.snippet.xml').readAsStringSync();
  final body = _stripComments(snippet);
  var text = manifest.readAsStringSync();
  if (!text.contains('APPWIDGET_UPDATE')) {
    final indented = body.split('\n').map((l) => '    $l').join('\n');
    text = text.replaceFirst('</application>', '$indented\n    </application>');
    manifest.writeAsStringSync(text);
  }

  final gradle = File('$host/android/app/build.gradle.kts');
  final dep = File('$host/lib/generated/native/android/build.gradle.snippet.kts').readAsStringSync();
  final line = dep
      .split('\n')
      .map((l) => l.trim())
      .firstWhere((l) => l.startsWith('implementation'));
  text = gradle.readAsStringSync();
  if (!text.contains('glance-appwidget')) {
    if (text.contains('dependencies')) {
      text = text.replaceFirstMapped(
        RegExp(r'dependencies\s*\{'),
        (m) => '${m[0]}\n    $line',
      );
    } else {
      text += '\ndependencies {\n    $line\n}\n';
    }
  }
  // Declare the Compose compiler in settings using the host Kotlin version and apply
  // it in the app module. Glance needs the compiler to call provideContent at
  // runtime.
  final settings = File('$host/android/settings.gradle.kts');
  var stext = settings.readAsStringSync();
  final m = RegExp(r'id\("org\.jetbrains\.kotlin\.android"\) version "([^"]+)"( apply false)?')
      .firstMatch(stext);
  if (m != null && !stext.contains('kotlin.plugin.compose')) {
    stext = stext.replaceFirst(
      m[0]!,
      '${m[0]}\n    id("org.jetbrains.kotlin.plugin.compose") version "${m[1]}" apply false',
    );
    settings.writeAsStringSync(stext);
  }
  if (!text.contains('kotlin.plugin.compose')) {
    text = text.replaceFirstMapped(
      RegExp(r'plugins\s*\{'),
      (mm) => '${mm[0]}\n    id("org.jetbrains.kotlin.plugin.compose")',
    );
  }
  gradle.writeAsStringSync(text);
  stdout.writeln('snippets Android aplicados');
}

void patchNscManifest(String host) {
  final f = File('$host/android/app/src/main/AndroidManifest.xml');
  var t = f.readAsStringSync();
  if (!t.contains('networkSecurityConfig')) {
    t = t.replaceFirst(
      '<application',
      '<application android:networkSecurityConfig="@xml/network_security_config"',
    );
    f.writeAsStringSync(t);
  }
}

void patchInternet(String host) {
  final f = File('$host/android/app/src/main/AndroidManifest.xml');
  var t = f.readAsStringSync();
  if (!t.contains('android.permission.INTERNET')) {
    t = t.replaceFirst(
      '<application',
      '<uses-permission android:name="android.permission.INTERNET"/>\n'
      '    <application',
    );
    f.writeAsStringSync(t);
    stdout.writeln('permiso INTERNET declarado en el manifest principal');
  }
}
