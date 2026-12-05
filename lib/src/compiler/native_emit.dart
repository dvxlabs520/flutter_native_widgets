/// Generates WidgetKit (Swift) and Glance (Kotlin) sources from [WidgetIr] using
/// pure Dart.
///
/// The iOS output includes the extension source, Info.plist, App Group entitlements
/// for both targets, a privacy manifest, and an integration guide. Android output
/// includes Kotlin widget and receiver classes, provider XML, manifest and Gradle
/// snippets, and an integration guide. Paths in each output tree are relative to the
/// platform host.
library;

import '../ir/widget_ir.dart';
import 'emit.dart' show irBaseName;

/// Generated native source file with a path relative to the output directory.
final class NativeSourceFile {
  const NativeSourceFile(this.relativePath, this.content);

  /// Relative path, for example `ios/CounterWidget/CounterWidget.swift`.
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

/// Storage key for a field. The first field always uses the bare storage key so
/// values written by 0.1.0 clients keep working when a definition gains fields.
/// The 0.2.0 status field uses the `<key>__status` sibling written by
/// CounterHostApi.updateState. Other additional fields use a field suffix.
String _storageKey(WidgetIr ir, IrField field) {
  final key = ir.storage['key']! as String;
  if (field == ir.fields.first) return key;
  if (field.name == 'status' && field.type == IrFieldType.text) return 'fnw:status:$key';
  return '$key.${field.name}';
}

/// Escapes a Dart string for use inside a Swift string literal. Control
/// characters become valid Swift escapes (`\\r`, `\\n`, `\\t` or `\\u{XX}`),
/// backslashes and quotes are doubled/escaped, and printable Unicode passes
/// through unchanged. Without this, a raw carriage return in user content
/// breaks compilation of the generated widget.
String _escapeSwiftLiteral(String value) {
  final buffer = StringBuffer();
  for (final codeUnit in value.codeUnits) {
    switch (codeUnit) {
      case 0x5C: // backslash
        buffer.write('\\\\');
      case 0x22: // double quote
        buffer.write('\\"');
      case 0x0A:
        buffer.write('\\n');
      case 0x0D:
        buffer.write('\\r');
      case 0x09:
        buffer.write('\\t');
      case < 0x20 || == 0x7F:
        buffer.write('\\u{${codeUnit.toRadixString(16)}}');
      default:
        buffer.writeCharCode(codeUnit);
    }
  }
  return buffer.toString();
}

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

// Layout interpretation shared by both platforms.

/// Splits a text node into literal text and field references from bindings or
/// template placeholders.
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

/// Splits a text node into one node per template line. A `\\n` in the template
/// gives each line its own adaptive space: the first keeps the node style and
/// the rest render as caption lines, so a long status never squeezes the value.
List<IrNode> _splitLines(IrNode node) {
  if (node.type != 'text') return [node];
  final template = node.props['template'];
  if (template is! String || !template.contains('\n')) return [node];
  final lines = template.split('\n');
  final pattern = RegExp(r'\{([A-Za-z_]\w*)\}');
  return [
    for (var i = 0; i < lines.length; i++)
      IrNode(
        type: 'text',
        props: {
          'template': lines[i],
          'style': i == 0 ? node.props['style'] : 'caption',
        },
        refs: pattern.allMatches(lines[i]).map((m) => m.group(1)!).toList(),
      ),
  ];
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

/// True when the node renders a single string field with no literal text, so the
/// line can collapse entirely while the field is empty.
String? _pureStringField(IrNode node, WidgetIr ir) {
  final parts = _textParts(node);
  if (parts.length != 1 || parts.first.field == null) return null;
  final name = parts.first.field!;
  final field = ir.fields.where((f) => f.name == name).firstOrNull;
  if (field == null || field.type != IrFieldType.text) return null;
  return name;
}

String _swiftNode(IrNode node, WidgetIr ir, String indent) {
  final style = node.props['style'] as String?;
  switch (node.type) {
    case 'text':
      final lines = 'Text("${_swiftTextExpression(node, ir)}")\n'
          '$indent  ${_swiftFont(style)}\n'
          '$indent  .minimumScaleFactor(0.6)\n'
          "$indent  .lineLimit(${style == 'display' ? 1 : 3})";
      final pure = _pureStringField(node, ir);
      if (pure != null) {
        return '${indent}if !entry.$pure.isEmpty {\n'
            '$indent  $lines\n'
            '$indent}';
      }
      return indent + lines;
    case 'spacer':
      return '${indent}Spacer()';
    case 'column':
    case 'row':
      final container = node.type == 'column' ? 'VStack' : 'HStack';
      final children = node.children
          .expand(_splitLines)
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

/// Generates WidgetKit sources for [ir] using the host’s [appGroup].
List<NativeSourceFile> emitSwiftSources(WidgetIr ir, {required String appGroup}) {
  _checkSupported(ir.layout);
  final base = irBaseName(ir.id);
  final widget = '${_pascal(base)}Widget';
  final fields = ir.fields;

  final entryProps = fields
      .map((f) => '  let ${f.name}: ${_swiftType(f)}')
      .join('\n');
  final rootKey = ir.storage['key']! as String;
  final snapAwareNames = fields
      .where((f) => f == fields.first || (f.name == 'status' && f.type == IrFieldType.text))
      .map((f) => f.name)
      .toSet();
  // FNW-COHERENCE-READER: every field derives from ONE capture of the App Group
  // domain taken per entry. Coherence rules: with a snapshot present in that
  // capture, a missing field means its initial value; without any snapshot, the
  // numeric field resolves through the 0.1.0 legacy key of the same capture and
  // every other field uses its initial. Since the writer publishes the complete
  // snapshot before the legacy mirrors, no captured generation can produce a
  // value/status pair that never existed.
  final readers = fields.map((f) {
    final key = _storageKey(ir, f);
    if (snapAwareNames.contains(f.name)) {
      final snapExtract = f.type == IrFieldType.integer
          ? '((snap["${f.name}"] as? NSNumber)?.int64Value).map(Int.init)'
          : 'snap["${f.name}"] as? String';
      final legacyLine = f.type == IrFieldType.integer
          ? 'return ((domain["${_escapeSwiftLiteral(key)}"] as? NSNumber)?.int64Value).map(Int.init) ?? initial${_pascal(f.name)}'
          : 'return initial${_pascal(f.name)}';
      return '''
  private func read${_pascal(f.name)}(domain: [String: Any], snap: [String: Any]?) -> ${_swiftType(f)} {
    if let snap {
      return $snapExtract ?? initial${_pascal(f.name)}
    }
    $legacyLine
  }''';
    }
    final genericExtract = f.type == IrFieldType.integer
        ? '((domain["${_escapeSwiftLiteral(key)}"] as? NSNumber)?.int64Value).map(Int.init)'
        : 'domain["${_escapeSwiftLiteral(key)}"] as? ${_swiftType(f)}';
    return '''
  private func read${_pascal(f.name)}(domain: [String: Any], snap: [String: Any]?) -> ${_swiftType(f)} {
    $genericExtract ?? initial${_pascal(f.name)}
  }''';
  }).join('\n\n');
  final initialConsts = fields
      .map((f) =>
          'private let initial${_pascal(f.name)}: ${_swiftType(f)} = ${_swiftLiteral(f)}')
      .join('\n');
  final body = _swiftNode(ir.layout, ir, '      ');
  final currentEntryFunc = '''
  private func currentEntry() -> ${_pascal(base)}Entry {
    // One capture of the whole domain: every field below comes from the same
    // persisted generation, so no mid-read write can mix versions.
    let domain = UserDefaults(suiteName: appGroup)?.dictionaryRepresentation() ?? [:]
    let snap = domain["fnw:snapshot:${_escapeSwiftLiteral(rootKey)}"] as? [String: Any]
    return ${_pascal(base)}Entry(date: .now, ${fields.map((f) => '${f.name}: read${_pascal(f.name)}(domain: domain, snap: snap)').join(', ')})
  }
''';

  final swift = '''
import WidgetKit
import SwiftUI

// GENERATED by flutter_home_widget_native fnw. Do not edit.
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
    completion(currentEntry())
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<${_pascal(base)}Entry>) -> Void) {
    completion(Timeline(entries: [currentEntry()], policy: .never))
  }


// FNW-COHERENCE-READER-BEGIN
$readers
// FNW-COHERENCE-READER-END

// FNW-COHERENCE-ENTRY-BEGIN
$currentEntryFunc
// FNW-COHERENCE-ENTRY-END
}

struct ${_pascal(base)}WidgetEntryView: View {
  var entry: ${_pascal(base)}Entry

  var body: some View {
$body
      .accessibilityElement(children: .combine)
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
    .description("Widget generado por flutter_home_widget_native.")
    .supportedFamilies([.systemSmall, .systemMedium])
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
# iOS integration for $widget

Generated by fnw for widget `${ir.id}`.

1. Copy the `$widget/` directory into your Flutter app’s `ios/` directory beside `Runner/`.
2. From the root of a standard Flutter app, run the setup script using the path to your package checkout.

   ```bash
   ruby /path/to/flutter_native_widgets/tool/ios_wire_widget_extension.rb ios $widget $appGroup
   ```

   The script requires the `xcodeproj` and `plist` Ruby gems. For a custom extension or per-configuration signing settings, merge the generated files in Xcode and keep your existing resources and entitlements. To create a target manually, choose **File > New > Target > Widget Extension**.
3. Enable **App Groups** for both the app and the extension. Select `$appGroup` on both targets. The generated `$widget.entitlements` and `App.entitlements` declare this group.
4. In the app’s `Info.plist`, set `FlutterNativeWidgetsAppGroup` to `$appGroup` and `FlutterNativeWidgetsWidgetKind` to `$widget`.
5. Add `PrivacyInfo.xcprivacy` to the extension target’s resources. The extension reads shared App Group UserDefaults and declares `NSPrivacyAccessedAPICategoryUserDefaults` with reason `1C8F.1`. If the extension already has a manifest, merge this entry and retain its other reasons. Keep the app and plugin manifests in their respective targets.
6. In the app target’s build phases, place **Embed App Extensions** before Flutter’s **Thin Binary** phase.
7. Update the value through the controller. The plugin’s `CounterHostApi.update` writes to the App Group before requesting a refresh. The extension can read the stored value while the app is closed.
''';

  // The extension reads shared App Group UserDefaults as an independent binary. Its
  // own privacy manifest declares reason 1C8F.1.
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
      // SharedPreferences has no double type. The bridge would store its raw bits in
      // a long.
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

// Select compact typography for small launcher cells. A 48.sp value with 16.dp
// padding can clip the caption in a 2-by-1 cell around 64–83 dp high. LocalSize also
// allows larger widgets to retain the full-size layout.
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
      final pure = _pureStringField(node, ir);
      final lines = 'Text(\n'
          '$indent    text = "${_kotlinTextExpression(node, ir, vars)}",\n'
          '$indent    style = ${_kotlinTextStyle(style)}.copy(color = GlanceTheme.colors.onSurface),\n'
          '$indent    maxLines = ${style == 'display' ? 1 : 3},\n'
          '$indent)';
      if (pure != null) {
        return '${indent}if (${vars[pure]}.isNotEmpty()) {\n'
            '$indent    $lines\n'
            '$indent}';
      }
      return indent + lines;
    case 'spacer':
      return '${indent}Spacer(GlanceModifier.height(if (compact) 4.dp else 8.dp))';
    case 'column':
    case 'row':
      final container = node.type == 'column' ? 'Column' : 'Row';
      final children = node.children
          .expand(_splitLines)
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

/// Generates Glance sources for [ir] using the host application's [packageName].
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

  final rootKey = ir.storage['key']! as String;
  // Read each field at the start of composition. Glance serializes writes per
  // instance — its state is one coherent snapshot by construction. The legacy
  // SharedPreferences fallback reads value and status from the single snapshot
  // key written by updateState, so a mid-read write cannot mix versions; data
  // written by 0.1.0 clients still resolves through the individual keys.
  final snapAware = fields
      .where((f) => f == fields.first || (f.name == 'status' && f.type == IrFieldType.text))
      .map((f) => f.name)
      .toSet();
  final reads = fields.map((f) {
    final key = _storageKey(ir, f);
    final snapCall = f.type == IrFieldType.integer
        ? 'snapLong("${f.name}")'
        : 'snapString("${f.name}")';
    final fallback = snapAware.contains(f.name)
        ? '$snapCall\n            ?: ${_kotlinReader(f, key)}'
        : _kotlinReader(f, key);
    if (f.type == IrFieldType.integer) {
      final escaped = _escapeKotlinLiteral(key);
      return '        val ${_camel(f.name)} = glanceState[longPreferencesKey("$escaped")]\n'
          '            ?: $fallback';
    }
    if (f.type == IrFieldType.text) {
      final escaped = _escapeKotlinLiteral(key);
      return '        val ${_camel(f.name)} = glanceState[stringPreferencesKey("$escaped")]\n'
          '            ?: $fallback';
    }
    return '        val ${_camel(f.name)} = ${_kotlinReader(f, key)}';
  }).join('\n');
  final stateRead = snapAware.isEmpty
      ? '        val glanceState = currentState<Preferences>()'
      : '        val glanceState = currentState<Preferences>()\n'
          '        val snapshotJson = context.getSharedPreferences(PREFS_FILE, Context.MODE_PRIVATE)\n'
          '            .getString("fnw:snapshot:${_escapeKotlinLiteral(rootKey)}", null)\n'
          '        val snapshot = snapshotJson?.let { runCatching { org.json.JSONObject(it) }.getOrNull() }\n'
          '        fun snapLong(name: String): Long? =\n'
          '            snapshot?.takeIf { it.has(name) }?.getLong(name)\n'
          '        fun snapString(name: String): String? =\n'
          '            snapshot?.takeIf { it.has(name) }?.getString(name)';
  final vars = {for (final f in fields) f.name: _camel(f.name)};

  // Use the local field values in Kotlin string templates for numeric interpolation.
  final layoutBody = _kotlinNode(ir.layout, ir, '        ', vars);
  // Give the root column the same background and padding as the example.
  final content = layoutBody.replaceFirst(
    'modifier = GlanceModifier.fillMaxSize()',
    'modifier = GlanceModifier\n'
        '                .fillMaxSize()\n'
        '                .background(GlanceTheme.colors.background)\n'
        '                .padding(if (compact) 6.dp else 16.dp)',
  );

  final widgetKt = '''
package $packageName.widgets

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceTheme
import androidx.glance.LocalSize
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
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

// GENERATED by flutter_home_widget_native fnw. Do not edit.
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
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.state.updateAppWidgetState
import kotlinx.coroutines.runBlocking

// GENERATED by flutter_home_widget_native fnw. Do not edit.
// The plugin uses this receiver to refresh ${ir.id}.
class $receiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = $widget()

    companion object {
        // The plugin calls this method by reflection. Glance serializes writes per
        // instance so each recomposition reads the latest value.
        @JvmStatic
        fun applyUpdate(context: Context, key: String, value: Long) {
            applyStateUpdate(context, key, value, "fnw:status:\${key}", null)
        }

        // Glance state is the coherent pair the composition reads first. Missing
        // components are completed from SharedPreferences so a value-only update
        // cannot leave a stale status beside the newer value, and vice versa.
        @JvmStatic
        fun applyStateUpdate(
            context: Context,
            key: String,
            value: Long?,
            statusKey: String?,
            status: String?,
        ) {
            val prefs = context.getSharedPreferences($widget.PREFS_FILE, Context.MODE_PRIVATE)
            val effStatusKey = statusKey ?: "fnw:status:\${key}"
            val finalValue = value ?: if (prefs.contains(key)) prefs.getLong(key, 0) else null
            val finalStatus = status ?: prefs.getString(effStatusKey, null)
            runBlocking {
                GlanceAppWidgetManager(context)
                    .getGlanceIds($widget::class.java)
                    .forEach { glanceId ->
                        updateAppWidgetState(context, glanceId) { state ->
                            if (finalValue != null) state[longPreferencesKey(key)] = finalValue
                            if (finalStatus != null) {
                                state[stringPreferencesKey(effStatusKey)] = finalStatus
                            }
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
<!-- GENERATED by flutter_home_widget_native fnw. Do not edit.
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
<!-- GENERATED by flutter_home_widget_native fnw. Do not edit.
     Copy into the host AndroidManifest.xml inside <application>. -->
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
<!-- Metadata used by the plugin to request a refresh. -->
<meta-data
    android:name="dev.openbot.flutter_native_widgets.GLANCE_RECEIVER"
    android:value=".widgets.$receiver" />
''';

  final gradleSnippet = '''
// GENERATED by flutter_home_widget_native fnw. Do not edit.
// In android/app/build.gradle.kts, add the Kotlin Compose compiler to plugins {}.
// Glance needs it to call provideContent at runtime.
id("org.jetbrains.kotlin.plugin.compose")
// In dependencies {}, add Glance.
implementation("androidx.glance:glance-appwidget:1.1.1")
''';

  final settingsSnippet = '''
// GENERATED by flutter_home_widget_native fnw. Do not edit.
// Declare the Compose compiler in the plugins {} block of
// android/settings.gradle.kts.
// Replace the example version with the host's org.jetbrains.kotlin.android version.
id("org.jetbrains.kotlin.plugin.compose") version "2.4.20" apply false
''';

  final integration = '''
# Android integration for $widget

Generated by fnw for widget `${ir.id}`.

1. Merge the generated `app/src/main/kotlin/` and `app/src/main/res/` directories into the host app module.
2. Copy the contents of `AndroidManifest.snippet.xml` into the `<application>` element of the host app’s `AndroidManifest.xml`.
3. Follow `settings.gradle.snippet.kts` to declare `org.jetbrains.kotlin.plugin.compose` with the same version as the host’s `org.jetbrains.kotlin.android`. In the app module, follow `build.gradle.snippet.kts` to apply the Compose plugin and add the Glance dependency. Without the Compose compiler, the widget can build but fail to render with a `NoSuchMethodError` for `provideContent`.
4. Include `google()` and `mavenCentral()` in `dependencyResolutionManagement` in `settings.gradle.kts`.
5. Update the value through the controller. The plugin’s `CounterHostApi.update` writes to `SharedPreferences` before requesting a refresh from the receiver. The widget can read the value while the app is closed.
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
