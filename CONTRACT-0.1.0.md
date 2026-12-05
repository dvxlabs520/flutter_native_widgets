# Contrato Flutter Native Widgets 0.1.0

Fija lo que la definición Dart declara, lo que la CLI `fnw` emite y lo que
los generadores nativos (WidgetKit/Swift, Glance/Kotlin) reciben. Deriva del
hito 1 de `PLAN-0.1.0.md` y de `qa/definition_api/`.

## Definición Dart

Una sola declaración `const` describe el widget
(`lib/flutter_native_widgets_definition.dart`, Dart puro, sin Flutter):

```dart
const counterWidget = CounterWidgetDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer, // único miembro en 0.1.0
  min: 0,
  max: 99,
  title: 'Contador',
);
```

- `id` (requerido): identificador único, segmentos tipo identificador
  separados por puntos (`^[A-Za-z_]\w*(\.[A-Za-z_]\w*)+$`). Es a la vez la
  clave de almacenamiento nativo.
- `initialValue` (requerido): lo que muestra el widget con el almacén vacío.
- `type` (requerido): `CounterValueType.integer`.
- `min`/`max`: rango del contador (0..99 por defecto).
- `title`: nombre visible bajo el valor y `configurationDisplayName` nativo.

## Validación

Dos niveles, misma clase de diagnóstico (campo + causa):

1. Sistema de tipos Dart: leer un getter inexistente
   (`definition.valorActual`) falla en `dart analyze` nombrando el campo.
   Es el caso inválido acordado con QA.
2. `fnw analyze <file>` lee el archivo estáticamente (sin ejecutarlo) y
   emite, con `path:línea:columna`:
   - `FNW000` error de sintaxis o expresión no soportada
   - `FNW001` referencia a campo que la definición no declara (getter o
     `bind`/`{template}` del layout)
   - `FNW002` parámetro desconocido o duplicado
   - `FNW003` literal de tipo incorrecto
   - `FNW004` miembro de enum inexistente
   - `FNW005` rango incoherente (min > max o initial fuera de rango)
   - `FNW006` id ausente o mal formado
   - `FNW007` parámetro requerido ausente
   - `FNW008` nodo de layout desconocido o prop faltante

## IR — entrada de los generadores nativos

`fnw generate <file>` escribe, por cada definición y junto al archivo de
declaración bajo `generated/`:

- `<base>.ir.json` (base = último segmento del id): el IR de abajo. Schema:
  `contract/widget-ir.schema.json`.
- `<base>_controller.dart`: el controlador Dart tipado.
- `native/`: las fuentes Swift/Kotlin para WidgetKit y Glance, emitidas por
  `lib/src/compiler/native_emit.dart` (módulo de Integración nativa) con la
  configuración del host (`--app-group`, `--android-package`).

Repetir la generación con la misma entrada produce los mismos bytes
(determinista).

```json
{
  "irVersion": 1,
  "kind": "counter",
  "id": "flutter_native_widgets.counter",
  "displayName": "Contador",
  "fields": [{"name": "value", "type": "int", "initial": 0, "min": 0, "max": 99}],
  "layout": {"type": "column", "children": [
    {"type": "text", "props": {"bind": "value", "style": "display"}, "refs": ["value"]},
    {"type": "text", "props": {"text": "Contador", "style": "caption"}}
  ]},
  "update": {"channel": "CounterHostApi.update", "codec": "pigeon", "arguments": ["id", "value"]},
  "storage": {
    "key": "flutter_native_widgets.counter",
    "ios": {"container": "appGroupUserDefaults"},
    "android": {"container": "sharedPreferences"}
  }
}
```

Reglas para los generadores:

- `fields[]` es el estado del widget. En 0.1.0 siempre `value` (int) con
  `initial`, `min`, `max`. Nombres de campo = identificadores válidos.
- En `layout`, un nodo referencia campos por `props.bind` o `{campo}` en
  `props.template`; `refs[]` ya los lista resueltos (la validación garantiza
  que existen).
- `storage.key` = `id`. iOS: `UserDefaults(suiteName: appGroup)` con el App
  Group del host (configuración del proyecto anfitrión, no del IR).
  Android: `SharedPreferences` persistidos por la app. El valor se guarda
  ANTES de solicitar el refresco del widget.
- `update` fija la operación del puente runtime (pigeon `CounterHostApi`),
  ya implementada por el plugin; los generadores no la reimplementan.

## API de actualización tipada (host Flutter)

El controlador generado (`<base>_controller.dart`) envuelve
`CounterWidgets` con id y rango fijados:

```dart
const counterController = CounterWidgetController();
await counterController.update(2);   // RangeError fuera de 0..99
final v = await counterController.increment();
final stored = await counterController.read(); // null si el almacén está vacío
```

`CounterWidgets.update` persiste y solicita el refresco;
`CounterWidgets.read` lee el persistido (null si vacío).

Subconjunto nativo 0.1.0: los generadores emiten los nodos `column`, `row`,
`text`, `spacer` y `padding`; `button` (validado en el IR para futuras
versiones) hace fallar la generación con `ArgumentError` explícito.

## Qué NO cubre 0.1.0

Acciones desde el widget (botones táctiles), tipos no enteros, más de un
campo de estado, layouts libres. El formato IR (`irVersion`) los admite
después sin romper este contrato.
