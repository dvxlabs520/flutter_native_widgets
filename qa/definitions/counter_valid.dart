import 'package:flutter_native_widgets/flutter_native_widgets_definition.dart';

/// Definición válida del contador del ejemplo 0.1.0, con la API oficial
/// `CounterWidgetDefinition` (migrada desde la referencia del hito 1).
///
/// Resultado esperado: `dart analyze` sin errores y `fnw generate` produce
/// IR, controlador tipado y fuentes de WidgetKit/Glance sin diagnósticos.
const counterDefinition = CounterWidgetDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 99,
  title: 'Contador',
);
