import 'package:flutter_home_widget_native/src/compiler/emit.dart';
import 'package:flutter_home_widget_native/src/compiler/extract.dart';
import 'package:flutter_home_widget_native/src/compiler/validate.dart';
import 'package:flutter_test/flutter_test.dart';

const validDeclaration = '''
const counterWidget = CounterWidgetDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 99,
  title: 'Contador',
);
''';

void main() {
  group('extractWidgets', () {
    test('extracts a valid counter declaration into IR', () {
      final result = extractWidgets(validDeclaration);
      expect(result.diagnostics, isEmpty);
      expect(result.widgets, hasLength(1));
      final ir = result.widgets.single.ir;
      expect(ir.id, 'flutter_native_widgets.counter');
      expect(ir.kind, 'counter');
      expect(ir.displayName, 'Contador');
      final value = ir.fields.singleWhere((f) => f.name == 'value');
      expect(value.type, 'int');
      expect(value.initial, 0);
      expect(value.min, 0);
      expect(value.max, 99);
      final status = ir.fields.singleWhere((f) => f.name == 'status');
      expect(status.type, 'string');
      expect(status.initial, '');
    });

    test('reports an unknown field reference (getter) with name and cause', () {
      final result = extractWidgets('''
const base = CounterWidgetDefinition(
  id: 'app.counter', initialValue: 0, type: CounterValueType.integer);
final bad = base.valorActual;
''');
      expect(result.widgets, hasLength(1));
      final fnw001 = result.diagnostics.where((d) => d.code == 'FNW001');
      expect(fnw001, hasLength(1));
      expect(fnw001.single.message, contains('valorActual'));
      expect(fnw001.single.message, contains('no such getter'));
      expect(fnw001.single.line, 3);
    });

    test('accepts reads of declared fields', () {
      final result = extractWidgets('''
const base = CounterWidgetDefinition(
  id: 'app.counter', initialValue: 0, type: CounterValueType.integer);
final good = base.initialValue + 1;
''');
      expect(result.diagnostics, isEmpty);
    });

    test('reports an unknown constructor parameter', () {
      final result = extractWidgets('''
const w = CounterWidgetDefinition(
  id: 'app.counter', initialValue: 0, type: CounterValueType.integer, valor: 1);
''');
      expect(
        result.diagnostics.any(
          (d) => d.code == 'FNW002' && d.message.contains("'valor'"),
        ),
        isTrue,
      );
    });

    test('reports a literal of the wrong type', () {
      final result = extractWidgets('''
const w = CounterWidgetDefinition(
  id: 'app.counter', initialValue: '0', type: CounterValueType.integer);
''');
      expect(result.diagnostics.any((d) => d.code == 'FNW003'), isTrue);
    });

    test('reports an unknown enum member', () {
      final result = extractWidgets('''
const w = CounterWidgetDefinition(
  id: 'app.counter', initialValue: 0, type: CounterValueType.decimal);
''');
      expect(
        result.diagnostics.any(
          (d) => d.code == 'FNW004' && d.message.contains('decimal'),
        ),
        isTrue,
      );
    });

    test('reports a missing required parameter', () {
      final result = extractWidgets('''
const w = CounterWidgetDefinition(id: 'app.counter', type: CounterValueType.integer);
''');
      expect(
        result.diagnostics.any(
          (d) => d.code == 'FNW007' && d.message.contains('initialValue'),
        ),
        isTrue,
      );
    });

    test('reports an out-of-range initial value', () {
      final result = extractWidgets('''
const w = CounterWidgetDefinition(
  id: 'app.counter', initialValue: 200, type: CounterValueType.integer, max: 99);
''');
      expect(result.diagnostics.any((d) => d.code == 'FNW005'), isTrue);
    });

    test('reports a malformed id', () {
      final result = extractWidgets('''
const w = CounterWidgetDefinition(id: 'counter', initialValue: 0, type: CounterValueType.integer);
''');
      expect(result.diagnostics.any((d) => d.code == 'FNW006'), isTrue);
    });
  });

  group('validateIr', () {
    test('passes the extracted counter', () {
      final ir = extractWidgets(validDeclaration).widgets.single.ir;
      expect(validateIr(ir), isEmpty);
    });
  });

    test('storage keys are fnw-prefixed and belong to the widget id', () {
      final ir = extractWidgets(validDeclaration).widgets.single.ir;
      final storage = ir.storage;
      expect(storage['statusKey'], 'fnw:status:flutter_native_widgets.counter');
      expect(storage['snapshotKey'], 'fnw:snapshot:flutter_native_widgets.counter');
      expect(validateIr(ir), isEmpty);
    });

    test('an id ending in __status stays valid and its keys do not collide', () {
      final result = extractWidgets('''
const w = CounterWidgetDefinition(
  id: 'app.steps__status', initialValue: 0, type: CounterValueType.integer);
''');
      expect(result.diagnostics, isEmpty);
      final ir = result.widgets.single.ir;
      expect(ir.storage['key'], 'app.steps__status');
      expect(ir.storage['statusKey'], 'fnw:status:app.steps__status');
      // The status key of a sibling id can never alias this widget's own key.
      expect(ir.storage['statusKey'], isNot(ir.storage['key']));
    });

    test('hostile initialStatus literals emit valid escaped Dart', () {
      final result = extractWidgets(
        "const w = CounterWidgetDefinition(\n"
        "  id: 'app.counter', initialValue: 0, type: CounterValueType.integer,\n"
        "  initialStatus: 'Cuesta \\\$5\\ny \\\\o\\' m\\u00e1s');\n",
      );
      expect(result.diagnostics, isEmpty);
      final controller = emitCounterController(result.widgets.single.ir);
      expect(controller, contains(r"initialStatus = 'Cuesta \$5\ny \\o\' más';"));
    });

    test('extracts initialStatus into the IR status field', () {
      final result = extractWidgets('''
const w = CounterWidgetDefinition(
  id: 'app.counter', initialValue: 0, type: CounterValueType.integer,
  displayTemplate: '{value} · {status}', initialStatus: 'en marcha');
''');
      expect(result.diagnostics, isEmpty);
      final ir = result.widgets.single.ir;
      final status = ir.fields.singleWhere((f) => f.name == 'status');
      expect(status.initial, 'en marcha');
      expect(ir.toJson()['update'], containsPair('channel', 'CounterHostApi.updateState'));
      expect(ir.toJson()['storage'], containsPair('statusKey', 'fnw:status:app.counter'));
    });

    test('accepts {status} references in display templates', () {
      final result = extractWidgets('''
const w = CounterWidgetDefinition(
  id: 'app.counter', initialValue: 0, type: CounterValueType.integer,
  displayTemplate: '{value}/6 · {status}');
''');
      expect(result.diagnostics, isEmpty);
    });

  group('emit', () {
    test('emits deterministic IR json and a typed controller', () {
      final ir = extractWidgets(validDeclaration).widgets.single.ir;
      final json1 = emitIrJson(ir);
      final json2 = emitIrJson(ir);
      expect(json1, json2);
      expect(json1, contains('"irVersion": 2'));
      expect(json1, contains('"kind": "counter"'));
      expect(json1, contains('"key": "flutter_native_widgets.counter"'));
      expect(json1, contains('"statusKey": "fnw:status:flutter_native_widgets.counter"'));

      final controller = emitCounterController(ir);
      expect(controller, contains('final class CounterWidgetController'));
      expect(
        controller,
        contains(
          "static const String widgetId = 'flutter_native_widgets.counter';",
        ),
      );
      expect(
        controller,
        contains(
          'CounterWidgets.update(widgetId, value, min: minValue, max: maxValue, status: status)',
        ),
      );
      expect(controller, contains('Future<int> increment('));
    });

    test('base name comes from the last id segment', () {
      expect(irBaseName('flutter_native_widgets.counter'), 'counter');
    });
  });

  test('displayTemplate produce nodo text con template y refs validados', () {
    final result = extractWidgets('''
const orderWidget = CounterWidgetDefinition(
  id: 'flutter_native_widgets.order',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 6,
  title: 'Pedido librería (ejemplo)',
  displayTemplate: '{value}/6',
);
''');
    expect(result.diagnostics, isEmpty);
    expect(result.widgets, hasLength(1));
    final textNode = result.widgets.single.ir.layout.children.first;
    expect(textNode.props['template'], '{value}/6');
    expect(textNode.props, isNot(contains('bind')));
    expect(textNode.refs, ['value']);
    expect(validateIr(result.widgets.single.ir), isEmpty);
  });

  test('sin displayTemplate el contador conserva el nodo bind de 0.1.0', () {
    final result = extractWidgets(validDeclaration);
    final textNode = result.widgets.single.ir.layout.children.first;
    expect(textNode.props['bind'], 'value');
    expect(textNode.props, isNot(contains('template')));
  });

  test('refs de plantilla desconocidas reportan posición exacta y una sola vez', () {
    const source = """
import 'package:flutter_home_widget_native/flutter_home_widget_native_definition.dart';

const w = CounterWidgetDefinition(
  id: 'app.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  displayTemplate: '{unknown} pasos',
);
""";
    final result = extractWidgets(source, path: 'w.dart');
    final fnw001 = result.diagnostics.where((d) => d.code == 'FNW001').toList();
    expect(fnw001, hasLength(1));
    expect(fnw001.single.line, isNotNull);
    expect(fnw001.single.column, isNotNull);
    expect(fnw001.single.message, contains('unknown'));
  });
}
