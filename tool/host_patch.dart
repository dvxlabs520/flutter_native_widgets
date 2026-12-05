// host_patch.dart — parches de integración del host temporal de
// flutter_native_widgets. Sustituye a los scripts python3 embebidos que
// había en tool/reproduce_host.sh: solo usa dart:io, sin dependencias.
//
// Uso:
//   dart tool/host_patch.dart android <host>   snippets Android (manifest+gradle)
//   dart tool/host_patch.dart nsc-manifest <host>
//   dart tool/host_patch.dart internet <host>  permiso INTERNET release
import 'dart:io';

void main(List<String> args) {
  if (args.length < 2) {
    stderr.writeln('uso: host_patch.dart <android|nsc-manifest|internet> <host>');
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
      stderr.writeln('subcomando desconocido: ${args[0]}');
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
  // Sin el Compose Compiler las lambdas @Composable de Glance se compilan
  // como Function0 y el widget falla en runtime (NoSuchMethodError
  // provideContent). Se declara en settings.gradle.kts con la versión del
  // plugin Kotlin del host y se aplica en el módulo app.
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
