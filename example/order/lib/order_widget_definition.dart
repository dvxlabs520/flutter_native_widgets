/// Declaración del segundo ejemplo 0.1.0: progreso de preparación de un
/// pedido de librería (DATOS DE EJEMPLO, ficticios).
///
/// Compilar con:
///   dart run bin/fnw.dart generate example/order/order_widget_definition.dart
library;

import 'package:flutter_native_widgets/flutter_native_widgets.dart';

const orderWidget = CounterWidgetDefinition(
  id: 'flutter_native_widgets.order',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 6,
  title: 'Pedido librería (ejemplo)',
  displayTemplate: '{value}/6',
);
