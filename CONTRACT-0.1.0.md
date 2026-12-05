# Flutter Native Widgets 0.1.0 contract

This contract specifies the Dart definition, the `fnw` output, and the inputs consumed by the WidgetKit (Swift) and Glance (Kotlin) generators. See [milestone 1](PLAN-0.1.0.md) and the [QA reference API](qa/definition_api/native_widget_definition.dart).

## Dart definition

A single `const` declaration describes the widget. Import `flutter_home_widget_native_definition.dart` to use the pure Dart API.

```dart
const counterWidget = CounterWidgetDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 99,
  title: 'Counter',
);
```

| Field | Contract |
|---|---|
| `id` | Required unique identifier and native storage key. Dot-separated segments must match `^[A-Za-z_]\w*(\.[A-Za-z_]\w*)+$`. |
| `initialValue` | Required value to display when storage is empty. |
| `type` | Required. Version 0.1.0 supports `CounterValueType.integer`. |
| `min` and `max` | Inclusive range. Defaults to 0 through 99. |
| `title` | Caption below the value and native configuration display name. |
| `displayTemplate` | Optional text template such as `{value}/6`. |

## Validation

Dart’s type checker reports an unknown getter such as `definition.valorActual` by name. The invalid QA fixture checks this behavior. The CLI also analyzes the file statically and reports diagnostics with the source path, line, and column.

| Code | Cause |
|---|---|
| FNW000 | Syntax error or unsupported expression |
| FNW001 | Unknown field in a getter, layout binding, or template |
| FNW002 | Unknown or duplicate argument |
| FNW003 | Literal of the wrong type |
| FNW004 | Unknown enum member |
| FNW005 | Minimum exceeds maximum, or the initial value is out of range |
| FNW006 | Missing or malformed ID |
| FNW007 | Missing required argument |
| FNW008 | Unknown layout node or missing property |

## Intermediate representation

For each definition, `fnw generate <file>` writes these files under `generated/` beside the input file. The base name is the last segment of the ID.

- `<base>.ir.json` conforms to the [0.1.0 JSON schema](contract/widget-ir-0.1.schema.json).
- `<base>_controller.dart` provides the typed Dart controller.
- `native/` contains the Swift and Kotlin sources emitted by `lib/src/compiler/native_emit.dart` using the host’s `--app-group` and `--android-package` settings.

Identical input and configuration produce identical bytes. For the counter above, the representation includes the following data.

```json
{
  "irVersion": 1,
  "kind": "counter",
  "id": "flutter_native_widgets.counter",
  "displayName": "Counter",
  "fields": [{"name": "value", "type": "int", "initial": 0, "min": 0, "max": 99}],
  "layout": {"type": "column", "children": [
    {"type": "text", "props": {"bind": "value", "style": "display"}, "refs": ["value"]},
    {"type": "text", "props": {"text": "Counter", "style": "caption"}}
  ]},
  "update": {"channel": "CounterHostApi.update", "codec": "pigeon", "arguments": ["id", "value"]},
  "storage": {
    "key": "flutter_native_widgets.counter",
    "ios": {"container": "appGroupUserDefaults"},
    "android": {"container": "sharedPreferences"}
  }
}
```

- `fields` describes widget state. Version 0.1.0 has one integer field, `value`, with `initial`, `min`, and `max`. Field names are valid identifiers.
- A layout node references fields through `props.bind` or placeholders in `props.template`. The `refs` array lists resolved fields. Validation checks that each exists.
- `storage.key` equals `id`. iOS uses `UserDefaults(suiteName: appGroup)` with the host’s configured App Group. Android uses the app’s `SharedPreferences`. Both platforms persist the value before requesting a refresh.
- `update` identifies the Pigeon `CounterHostApi` operation implemented by the plugin.

## Typed updates from Flutter

The generated controller wraps `CounterWidgets` with the widget’s ID and range.

```dart
const counterController = CounterWidgetController();
await counterController.update(2);
final next = await counterController.increment();
final stored = await counterController.read();
```

`update` raises a `RangeError` for values outside the declared range. `read` returns the stored value, or `null` when the store is empty.

## Native layout support

The native generators support `column`, `row`, `text`, `spacer`, and `padding`. The intermediate representation validates `button` for future use, but native generation raises an explicit `ArgumentError` for it in 0.1.0. Interactive widget actions, non-integer types, multiple state fields, and arbitrary layouts are outside this version’s scope.
