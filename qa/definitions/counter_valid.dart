import '../definition_api/native_widget_definition.dart';

/// Definición válida del contador del ejemplo 0.1.0 (hito 1).
///
/// Resultado esperado: `dart analyze` sin errores y, cuando el generador del
/// hito 2 esté disponible, producción de las fuentes de WidgetKit y Glance
/// sin diagnósticos.
const counterDefinition = CounterDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 99,
);