import 'package:flutter_home_widget_native/flutter_home_widget_native_definition.dart';

/// Same valid base declaration as `counter_valid.dart`.
const baseDefinition = CounterWidgetDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 99,
  title: 'Contador',
);

/// Invalid milestone 1 fixture. [CounterWidgetDefinition] has no `valorActual`
/// getter. Expect `undefined_getter` from Dart and FNW001 from fnw, both naming the
/// unknown field.
final int invalidFieldReference = baseDefinition.valorActual;
