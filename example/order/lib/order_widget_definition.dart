/// Widget definition for the fictional book order example.
///
/// Generate from the repository root with:
/// dart run bin/fnw.dart generate example/order/lib/order_widget_definition.dart
library;

import 'package:flutter_home_widget_native/flutter_home_widget_native.dart';

const orderWidget = CounterWidgetDefinition(
  id: 'flutter_native_widgets.order',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 6,
  title: 'Pedido librería (ejemplo)',
  displayTemplate: '{value}/6 · {status}',
  initialStatus: 'en preparación',
);
