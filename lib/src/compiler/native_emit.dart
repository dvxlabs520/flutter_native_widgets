/// Generadores nativos: fuentes WidgetKit/Swift y Glance/Kotlin a partir del
/// IR (`WidgetIr`). Puro Dart, sin Flutter ni imports del runtime.
///
/// El árbol generado por plataforma es copiable tal cual al proyecto host:
///
/// iOS (`emitSwiftSources`):
/// - `ios/<Base>Widget/<Base>Widget.swift` — extensión WidgetKit completa.
/// - `ios/<Base>Widget/Info.plist` — plist de la extensión.
/// - `ios/<Base>Widget/<Base>Widget.entitlements` — App Group del host.
/// - `ios/App.entitlements` — entitlements que la app host debe tener.
/// - `ios/INTEGRATION.md` — pasos de integración en el proyecto Xcode.
///
/// Android (`emitKotlinSources`):
/// - `android/app/src/main/kotlin/<pkg>/widgets/<Base>Widget.kt`
/// - `android/app/src/main/kotlin/<pkg>/widgets/<Base>WidgetReceiver.kt`
/// - `android/app/src/main/res/xml/<base>_widget_info.xml`
/// - `android/AndroidManifest.snippet.xml` — receiver + meta-data del plugin.
/// - `android/build.gradle.snippet.kts` — dependencia de Glance.
/// - `android/INTEGRATION.md` — pasos de integración en el módulo app.
library;

import '../ir/widget_ir.dart';
import 'emit.dart' show irBaseName;

/// Un archivo fuente nativo generado, con ruta relativa al directorio de
/// salida.
final class NativeSourceFile {
  const NativeSourceFile(this.relativePath, this.content);

  /// Ruta relativa, p. ej. `ios/CounterWidget/CounterWidget.swift`.
  final String relativePath;
  final String content;
}

String _pascal(String name) => name
    .split('_')
    .where((p) => p.isNotEmpty)
    .map((p) => p[0].toUpperCase() + p.substring(1))
    .join();

String _camel(String name) {
  final pascal = _pascal(name);
  return pascal[0].toLowerCase() + pascal.substring(1);
}

/// Clave de almacenamiento de un campo. En 0.1.0 el único campo `value` se
/// guarda directamente bajo `storage.key` (= id del widget), que es lo que
/// persiste el puente pigeon `CounterHostApi.update`. Con más campos, cada
/// uno usaría `<key>.<campo>`.
String _storageKey(WidgetIr ir, IrField field) =>
    ir.fields.length == 1 ? ir.storage['key']! as String : '${ir.storage['key']}.${field.name}';

String _escapeSwiftLiteral(String value) =>
    value.replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('\n', '\\n');

String _escapeKotlinLiteral(String value) => value
    .replaceAll('\\', '\\\\')
    .replaceAll('"', '\\"')
    .replaceAll('\$', '\\\$')
    .replaceAll('\n', '\\n');

String _escapeXml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

// ---------------------------------------------------------------------------
// Interpretación del layout IR, compartida por ambas plataformas.
// ---------------------------------------------------------------------------

/// Texto que muestra un nodo `text`: literal estático, `{campo}` de un
/// template o el binding de un campo. Devuelve (partes) donde cada parte es
/// texto literal o referencia a campo.
List<({String? literal, String? field})> _textParts(IrNode node) {
  final props = node.props;
  if (props['bind'] is String) {
    return [(literal: null, field: props['bind']! as String)];
  }
  if (props['template'] is String) {
    final template = props['template']! as String;
    final parts = <({String? literal, String? field})>[];
    final pattern = RegExp(r'\{([A-Za-z_]\w*)\}');
    var index = 0;
    for (final match in pattern.allMatches(template)) {
      if (match.start > index) {
        parts.add((literal: template.substring(index, match.start), field: null));
      }
      parts.add((literal: null, field: match.group(1)));
      index = match.end;
    }
    if (index < template.length) {
      parts.add((literal: template.substring(index), field: null));
    }
    return parts;
  }
  return [(literal: (props['text'] as String?) ?? '', field: null)];
}

void _checkSupported(IrNode node) {
  const supported = {'column', 'row', 'text', 'spacer', 'padding'};
  if (!supported.contains(node.type)) {
    throw ArgumentError(
      'native_emit 0.1.0 no genera el nodo de layout "${node.type}". '
      'Soportados: ${supported.join(', ')}.',
    );
  }
  for (final child in node.children) {
    _checkSupported(child);
  }
}

// ---------------------------------------------------------------------------
// Swift / WidgetKit
// ---------------------------------------------------------------------------

String _swiftType(IrField field) => switch (field.type) {
      IrFieldType.integer => 'Int',
      IrFieldType.decimal => 'Double',
      IrFieldType.text => 'String',
      IrFieldType.flag => 'Bool',
      _ => throw ArgumentError('Tipo de campo desconocido: ${field.type}'),
    };

String _swiftLiteral(IrField field) => switch (field.type) {
      IrFieldType.integer => '${field.initial}',
      IrFieldType.decimal => '${field.initial}',
      IrFieldType.text => '"${_escapeSwiftLiteral(field.initial as String)}"',
      IrFieldType.flag => '${field.initial}',
      _ => throw ArgumentError('Tipo de campo desconocido: ${field.type}'),
    };

String _swiftTextExpression(IrNode node, WidgetIr ir) {
  final parts = _textParts(node);
  final buffer = StringBuffer();
  for (final part in parts) {
    if (part.literal != null) {
      buffer.write(_escapeSwiftLiteral(part.literal!));
    } else {
      buffer.write('\\(entry.${part.field})');
    }
  }
  return buffer.toString();
}

String _swiftFont(String? style) => switch (style) {
      'display' => '.font(.system(size: 48, weight: .bold))',
      'caption' => '.font(.caption)',
      _ => '.font(.body)',
    };

String _swiftNode(IrNode node, WidgetIr ir, String indent) {
  final style = node.props['style'] as String?;
  switch (node.type) {
    case 'text':
      return '${indent}Text("${_swiftTextExpression(node, ir)}")\n'
          '$indent  ${_swiftFont(style)}';
    case 'spacer':
      return '${indent}Spacer()';
    case 'column':
    case 'row':
      final container = node.type == 'column' ? 'VStack' : 'HStack';
      final children = node.children
          .map((c) => _swiftNode(c, ir, '$indent  '))
          .join('\n');
      return '$indent$container {\n$children\n$indent}';
    case 'padding':
      final amount = node.props['all'] ?? 16;
      final children = node.children
          .map((c) => _swiftNode(c, ir, '$indent  '))
          .join('\n');
      return '$indent Group {\n$children\n$indent}\n'
          '$indent.padding(${amount == 16 ? '' : '$amount'})';
    default:
      throw ArgumentError('Nodo no soportado: ${node.type}');
  }
}

/// Fuentes WidgetKit/Swift para [ir]. [appGroup] es el App Group del host.
List<NativeSourceFile> emitSwiftSources(WidgetIr ir, {required String appGroup}) {
  _checkSupported(ir.layout);
  final base = irBaseName(ir.id);
  final widget = '${_pascal(base)}Widget';
  final fields = ir.fields;

  final entryProps = fields
      .map((f) => '  let ${f.name}: ${_swiftType(f)}')
      .join('\n');
  final entryArgs = fields
      .map((f) => '${f.name}: read${_pascal(f.name)}()')
      .join(', ');
  final readers = fields.map((f) {
    final key = _storageKey(ir, f);
    return '''
  private func read${_pascal(f.name)}() -> ${_swiftType(f)} {
    UserDefaults(suiteName: appGroup)?.object(forKey: "${_escapeSwiftLiteral(key)}") as? ${_swiftType(f)} ?? initial${_pascal(f.name)}
  }''';
  }).join('\n\n');
  final initialConsts = fields
      .map((f) =>
          'private let initial${_pascal(f.name)}: ${_swiftType(f)} = ${_swiftLiteral(f)}')
      .join('\n');
  final body = _swiftNode(ir.layout, ir, '      ');

  final swift = '''
import WidgetKit
import SwiftUI

// GENERATED by flutter_native_widgets fnw. Do not edit.
// Widget: ${ir.id} (kind: ${ir.kind}, irVersion ${WidgetIr.version}).

private let appGroup = "${_escapeSwiftLiteral(appGroup)}"
$initialConsts

struct ${_pascal(base)}Entry: TimelineEntry {
  let date: Date
$entryProps
}

struct ${_pascal(base)}Provider: TimelineProvider {
  func placeholder(in context: Context) -> ${_pascal(base)}Entry {
    ${_pascal(base)}Entry(date: .now, ${fields.map((f) => '${f.name}: initial${_pascal(f.name)}').join(', ')})
  }

  func getSnapshot(in context: Context, completion: @escaping (${_pascal(base)}Entry) -> Void) {
    completion(${_pascal(base)}Entry(date: .now, $entryArgs))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<${_pascal(base)}Entry>) -> Void) {
    completion(Timeline(entries: [${_pascal(base)}Entry(date: .now, $entryArgs)], policy: .never))
  }

$readers
}

struct ${_pascal(base)}WidgetEntryView: View {
  var entry: ${_pascal(base)}Entry

  var body: some View {
$body
  }
}

@main
struct $widget: Widget {
  let kind = "$widget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: ${_pascal(base)}Provider()) { entry in
      ${_pascal(base)}WidgetEntryView(entry: entry)
        .containerBackground(.fill.tertiary, for: .widget)
    }
    .configurationDisplayName("${_escapeSwiftLiteral(ir.displayName)}")
    .description("Widget generado por flutter_native_widgets.")
    .supportedFamilies([.systemSmall])
  }
}
''';

  final infoPlist = '''
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>CFBundleDevelopmentRegion</key>
\t<string>\$(DEVELOPMENT_LANGUAGE)</string>
\t<key>CFBundleDisplayName</key>
\t<string>${_escapeXml(ir.displayName)}</string>
\t<key>CFBundleExecutable</key>
\t<string>\$(EXECUTABLE_NAME)</string>
\t<key>CFBundleIdentifier</key>
\t<string>\$(PRODUCT_BUNDLE_IDENTIFIER)</string>
\t<key>CFBundleInfoDictionaryVersion</key>
\t<string>6.0</string>
\t<key>CFBundleName</key>
\t<string>\$(PRODUCT_NAME)</string>
\t<key>CFBundlePackageType</key>
\t<string>\$(PRODUCT_BUNDLE_PACKAGE_TYPE)</string>
\t<key>CFBundleShortVersionString</key>
\t<string>\$(MARKETING_VERSION)</string>
\t<key>CFBundleVersion</key>
\t<string>\$(CURRENT_PROJECT_VERSION)</string>
\t<key>NSExtension</key>
\t<dict>
\t\t<key>NSExtensionPointIdentifier</key>
\t\t<string>com.apple.widgetkit-extension</string>
\t</dict>
</dict>
</plist>
''';

  final entitlements = '''
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>com.apple.security.application-groups</key>
\t<array>
\t\t<string>${_escapeXml(appGroup)}</string>
\t</array>
</dict>
</plist>
''';

  final integration = '''
# Integración iOS — $widget

Generado por flutter_native_widgets fnw. Widget: `${ir.id}`.

1. Copia la carpeta `$widget/` dentro de `ios/` de tu proyecto Flutter
   (junto a `Runner/`).
2. En un proyecto con la configuración estándar de Flutter, ejecuta desde
   la raíz de la app (ajusta la ruta al paquete):

   ```bash
   ruby /ruta/a/flutter_native_widgets/tool/ios_wire_widget_extension.rb ios $widget $appGroup
   ```

   El script requiere las gemas `xcodeproj` y `plist`. Si ya tienes una
   extensión propia o ajustes de firma por configuración, integra los archivos
   en Xcode conservando tus recursos, permisos y ajustes de firma. Para crear
   un target, usa File > New > Target > Widget Extension.
3. Activa la capability App Groups con el identificador `$appGroup` en el
   target de la app y en el de la extensión. Los entitlements generados
   (`$widget.entitlements` y `App.entitlements`) ya lo declaran.
4. En el `Info.plist` de la app (Runner) añade:
   - `FlutterNativeWidgetsAppGroup` = `$appGroup`
   - `FlutterNativeWidgetsWidgetKind` = `$widget`
5. Incluye `PrivacyInfo.xcprivacy` como recurso del target de la extensión:
   la extensión lee UserDefaults del App Group —API de motivo requerido— y
   debe declararlo ella misma (motivo 1C8F.1). Los manifiestos de privacidad
   son por destino y Apple los fusiona en el informe: NO sustituyas el de la
   app ni el del plugin. Si tu extensión ya tenía uno propio, conserva sus
   motivos y añade `NSPrivacyAccessedAPICategoryUserDefaults` con 1C8F.1.
6. En Build Phases del target de la app, la fase "Embed App Extensions"
   debe ir ANTES de "Thin Binary" (script de Flutter).
7. El valor se persiste con `CounterHostApi.update` (plugin
   flutter_native_widgets) antes de solicitar el refresco; la extensión lo
   lee del App Group aunque la app esté cerrada.
''';

  // La extensión lee UserDefaults(suiteName:) del App Group —API de motivo
  // requerido de Apple— y como binario independiente necesita su propio
  // manifiesto de privacidad (1C8F.1: acceso a defaults compartidos del
  // grupo; CA92.1 aplicaría solo a datos privados de una misma app).
  final privacy = '''
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>NSPrivacyTrackingDomains</key>
\t<array/>
\t<key>NSPrivacyAccessedAPITypes</key>
\t<array>
\t\t<dict>
\t\t\t<key>NSPrivacyAccessedAPIType</key>
\t\t\t<string>NSPrivacyAccessedAPICategoryUserDefaults</string>
\t\t\t<key>NSPrivacyAccessedAPITypeReasons</key>
\t\t\t<array>
\t\t\t\t<string>1C8F.1</string>
\t\t\t</array>
\t\t</dict>
\t</array>
\t<key>NSPrivacyCollectedDataTypes</key>
\t<array/>
\t<key>NSPrivacyTracking</key>
\t<false/>
</dict>
</plist>
''';

  return [
    NativeSourceFile('ios/$widget/$widget.swift', swift),
    NativeSourceFile('ios/$widget/Info.plist', infoPlist),
    NativeSourceFile('ios/$widget/$widget.entitlements', entitlements),
    NativeSourceFile('ios/$widget/PrivacyInfo.xcprivacy', privacy),
    NativeSourceFile('ios/App.entitlements', entitlements),
    NativeSourceFile('ios/INTEGRATION.md', integration),
  ];
}

// ---------------------------------------------------------------------------
// Kotlin / Glance
// ---------------------------------------------------------------------------

String _kotlinType(IrField field) => switch (field.type) {
      IrFieldType.integer => 'Long',
      IrFieldType.decimal => 'Double',
      IrFieldType.text => 'String',
      IrFieldType.flag => 'Boolean',
      _ => throw ArgumentError('Tipo de campo desconocido: ${field.type}'),
    };

String _kotlinLiteral(IrField field) => switch (field.type) {
      IrFieldType.integer => '${field.initial}L',
      IrFieldType.decimal => '${field.initial}',
      IrFieldType.text => '"${_escapeKotlinLiteral(field.initial as String)}"',
      IrFieldType.flag => '${field.initial}',
      _ => throw ArgumentError('Tipo de campo desconocido: ${field.type}'),
    };

String _kotlinReader(IrField field, String key) {
  final prefs = 'context.getSharedPreferences(PREFS_FILE, Context.MODE_PRIVATE)';
  switch (field.type) {
    case IrFieldType.integer:
      return '$prefs.getLong("${_escapeKotlinLiteral(key)}", INITIAL_${_constantName(field.name)})';
    case IrFieldType.text:
      return '$prefs.getString("${_escapeKotlinLiteral(key)}", INITIAL_${_constantName(field.name)}) ?: INITIAL_${_constantName(field.name)}';
    case IrFieldType.flag:
      return '$prefs.getBoolean("${_escapeKotlinLiteral(key)}", INITIAL_${_constantName(field.name)})';
    case IrFieldType.decimal:
      // SharedPreferences no tiene double: el puente lo persistiría como
      // bits en un long (Double.doubleToRawLongBits).
      return 'Double.fromBits($prefs.getLong("${_escapeKotlinLiteral(key)}", INITIAL_${_constantName(field.name)}.toRawBits()))';
    default:
      throw ArgumentError('Tipo de campo desconocido: ${field.type}');
  }
}

String _constantName(String fieldName) => fieldName
    .replaceAllMapped(RegExp('([A-Z])'), (m) => '_${m[0]}')
    .toUpperCase();

String _kotlinTextExpression(IrNode node, WidgetIr ir, Map<String, String> vars) {
  final parts = _textParts(node);
  final buffer = StringBuffer();
  for (final part in parts) {
    if (part.literal != null) {
      buffer.write(_escapeKotlinLiteral(part.literal!));
    } else {
      buffer.write('\$${_camel(part.field!)}');
    }
  }
  return buffer.toString();
}

// Tipografías adaptativas: el launcher suele fijar el tamaño inicial en
// ~64-83dp de alto (celda 2x1), donde el display de 48.sp con padding de
// 16.dp no cabe y la etiqueta sale recortada. Con `LocalSize` el contenido
// usa el escalón compacto en celdas pequeñas y el completo en grandes.
String _kotlinTextStyle(String? style) => switch (style) {
      'display' =>
        'TextStyle(fontSize = if (compact) 24.sp else 48.sp, fontWeight = FontWeight.Bold)',
      'caption' => 'TextStyle(fontSize = if (compact) 11.sp else 14.sp)',
      _ => 'TextStyle(fontSize = if (compact) 12.sp else 16.sp)',
    };

String _kotlinNode(IrNode node, WidgetIr ir, String indent, Map<String, String> vars) {
  final style = node.props['style'] as String?;
  switch (node.type) {
    case 'text':
      return '${indent}Text(\n'
          '$indent    text = "${_kotlinTextExpression(node, ir, vars)}",\n'
          '$indent    style = ${_kotlinTextStyle(style)},\n'
          '$indent)';
    case 'spacer':
      return '${indent}Spacer(GlanceModifier.height(if (compact) 4.dp else 8.dp))';
    case 'column':
    case 'row':
      final container = node.type == 'column' ? 'Column' : 'Row';
      final children = node.children
          .map((c) => _kotlinNode(c, ir, '$indent    ', vars))
          .join('\n');
      final alignment = node.type == 'column'
          ? ',\n$indent    horizontalAlignment = Alignment.CenterHorizontally,\n$indent    verticalAlignment = Alignment.CenterVertically'
          : '';
      return '$indent$container(\n'
          '$indent    modifier = GlanceModifier.fillMaxSize()$alignment\n'
          '$indent) {\n$children\n$indent}';
    case 'padding':
      final amount = node.props['all'] ?? 16;
      final children = node.children
          .map((c) => _kotlinNode(c, ir, '$indent    ', vars))
          .join('\n');
      return '${indent}Column(\n'
          '$indent    modifier = GlanceModifier.padding(if (compact) ${(amount is int ? amount ~/ 2 : 8)}.dp else $amount.dp)\n'
          '$indent) {\n$children\n$indent}';
    default:
      throw ArgumentError('Nodo no soportado: ${node.type}');
  }
}

/// Fuentes Glance/Kotlin para [ir]. [packageName] es el paquete de la app
/// host (applicationId).
List<NativeSourceFile> emitKotlinSources(WidgetIr ir, {required String packageName}) {
  _checkSupported(ir.layout);
  final base = irBaseName(ir.id);
  final pascal = _pascal(base);
  final widget = '${pascal}Widget';
  final receiver = '${pascal}WidgetReceiver';
  final fields = ir.fields;

  final consts = fields
      .map((f) =>
          '        const val INITIAL_${_constantName(f.name)}: ${_kotlinType(f)} = ${_kotlinLiteral(f)}')
      .join('\n');
  final keys = fields
      .map((f) =>
          '        const val KEY_${_constantName(f.name)} = "${_escapeKotlinLiteral(_storageKey(ir, f))}"')
      .join('\n');

  // Variables locales por campo, leídas del almacén al inicio del contenido.
  // El estado Glance se serializa por instancia y recompone de forma
  // atómica: si el plugin escribió por esa vía, el último valor siempre gana.
  // SharedPreferences queda como respaldo y para escrituras antiguas.
  final reads = fields.map((f) {
    final key = _storageKey(ir, f);
    if (f.type == IrFieldType.integer) {
      final escaped = _escapeKotlinLiteral(key);
      return '        val ${_camel(f.name)} = glanceState[longPreferencesKey("$escaped")]\n'
          '            ?: ${_kotlinReader(f, key)}';
    }
    return '        val ${_camel(f.name)} = ${_kotlinReader(f, key)}';
  }).join('\n');
  final stateRead = '        val glanceState = currentState<Preferences>()';
  final vars = {for (final f in fields) f.name: _camel(f.name)};

  // El contenido del layout usa esas variables; para interpolar números
  // formateamos con toString implícito de las plantillas Kotlin.
  final layoutBody = _kotlinNode(ir.layout, ir, '        ', vars);
  // Column raíz: añade fondo y padding como el ejemplo verificado.
  final content = layoutBody.replaceFirst(
    'modifier = GlanceModifier.fillMaxSize()',
    'modifier = GlanceModifier\n'
        '                .fillMaxSize()\n'
        '                .background(Color(0xFFF5F5F5))\n'
        '                .padding(if (compact) 6.dp else 16.dp)',
  );

  final widgetKt = '''
package $packageName.widgets

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalSize
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.provideContent
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.state.GlanceStateDefinition
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle

// GENERATED by flutter_native_widgets fnw. Do not edit.
// Widget: ${ir.id} (kind: ${ir.kind}, irVersion ${WidgetIr.version}).
class $widget : GlanceAppWidget() {

    override val stateDefinition: GlanceStateDefinition<*> = PreferencesGlanceStateDefinition

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            Content(context)
        }
    }

    @Composable
    private fun Content(context: Context) {
$stateRead
$reads
        val size = LocalSize.current
        val compact = size.height < 110.dp || size.width < 150.dp
$content
    }

    companion object {
        const val PREFS_FILE = "flutter_native_widgets"
$keys
$consts
    }
}
''';

  final receiverKt = '''
package $packageName.widgets

import android.content.Context
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.state.updateAppWidgetState
import kotlinx.coroutines.runBlocking

// GENERATED by flutter_native_widgets fnw. Do not edit.
// Receiver del widget ${ir.id}: el plugin lo usa para solicitar el refresco.
class $receiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = $widget()

    companion object {
        // Refresco convergente invocado por el plugin por reflexión: el estado
        // Glance se serializa por instancia, así la última escritura siempre
        // gana y cada recomposición lee el valor más reciente, sin carreras
        // de frames obsoletos cuando llegan varias actualizaciones seguidas.
        @JvmStatic
        fun applyUpdate(context: Context, key: String, value: Long) {
            runBlocking {
                GlanceAppWidgetManager(context)
                    .getGlanceIds($widget::class.java)
                    .forEach { glanceId ->
                        updateAppWidgetState(context, glanceId) { state ->
                            state[longPreferencesKey(key)] = value
                        }
                        $widget().update(context, glanceId)
                    }
            }
        }
    }
}
''';

  final xmlInfo = '''
<?xml version="1.0" encoding="utf-8"?>
<!-- GENERATED by flutter_native_widgets fnw. Do not edit.
     Widget: ${ir.id} -->
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:minWidth="40dp"
    android:minHeight="40dp"
    android:targetCellWidth="2"
    android:targetCellHeight="1"
    android:updatePeriodMillis="0"
    android:initialLayout="@layout/glance_default_loading_layout"
    android:resizeMode="horizontal|vertical"
    android:widgetCategory="home_screen" />
''';

  final manifestSnippet = '''
<!-- GENERATED by flutter_native_widgets fnw. Do not edit.
     Copiar dentro de <application> en AndroidManifest.xml del host. -->
<receiver
    android:name=".widgets.$receiver"
    android:exported="false">
    <intent-filter>
        <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
    </intent-filter>
    <meta-data
        android:name="android.appwidget.provider"
        android:resource="@xml/${base}_widget_info" />
</receiver>
<!-- meta-data que el plugin flutter_native_widgets usa para refrescar. -->
<meta-data
    android:name="dev.openbot.flutter_native_widgets.GLANCE_RECEIVER"
    android:value=".widgets.$receiver" />
''';

  final gradleSnippet = '''
// GENERATED by flutter_native_widgets fnw. Do not edit.
// Cambios en android/app/build.gradle.kts:
//
// 1. En plugins {} añade el Compose Compiler de Kotlin (sin él las lambdas
//    @Composable del widget se compilan como Function0 y Glance falla en
//    runtime con NoSuchMethodError: provideContent):
id("org.jetbrains.kotlin.plugin.compose")
//
// 2. En dependencies {} añade Glance:
implementation("androidx.glance:glance-appwidget:1.1.1")
''';

  final settingsSnippet = '''
// GENERATED by flutter_native_widgets fnw. Do not edit.
// En el bloque plugins {} de android/settings.gradle.kts declara el Compose
// Compiler con la MISMA versión que org.jetbrains.kotlin.android del host
// (sustituye la versión del ejemplo por la del host si difiere):
id("org.jetbrains.kotlin.plugin.compose") version "2.4.20" apply false
''';

  final integration = '''
# Integración Android — $widget

Generado por flutter_native_widgets fnw. Widget: `${ir.id}`.

1. Copia `app/src/main/kotlin/` y `app/src/main/res/` dentro del módulo
   `app` del host (fusionando con lo existente).
2. Copia el contenido de `AndroidManifest.snippet.xml` dentro del elemento
   `<application>` del `AndroidManifest.xml` del host.
3. Aplica `settings.gradle.snippet.kts`: el plugin
   `org.jetbrains.kotlin.plugin.compose` declarado en settings.gradle.kts
   con la MISMA versión que `org.jetbrains.kotlin.android` del host.
   Después aplica `build.gradle.snippet.kts`: ese plugin en plugins {} del
   módulo app y la dependencia de Glance en dependencies {}. Sin el Compose
   Compiler el widget compila pero NO renderiza ("Can't show content",
   NoSuchMethodError provideContent en runtime).
4. Asegúrate de que `google()` y `mavenCentral()` están en
   `dependencyResolutionManagement` de `settings.gradle.kts`.
5. El valor se persiste con `CounterHostApi.update` (plugin
   flutter_native_widgets) en `SharedPreferences` ANTES de solicitar el
   refresco por broadcast al receiver; el widget lo lee aunque la app esté
   cerrada.
''';

  final pkgPath = packageName.replaceAll('.', '/');
  return [
    NativeSourceFile('android/app/src/main/kotlin/$pkgPath/widgets/$widget.kt', widgetKt),
    NativeSourceFile('android/app/src/main/kotlin/$pkgPath/widgets/$receiver.kt', receiverKt),
    NativeSourceFile('android/app/src/main/res/xml/${base}_widget_info.xml', xmlInfo),
    NativeSourceFile('android/AndroidManifest.snippet.xml', manifestSnippet),
    NativeSourceFile('android/build.gradle.snippet.kts', gradleSnippet),
    NativeSourceFile('android/settings.gradle.snippet.kts', settingsSnippet),
    NativeSourceFile('android/INTEGRATION.md', integration),
  ];
}
